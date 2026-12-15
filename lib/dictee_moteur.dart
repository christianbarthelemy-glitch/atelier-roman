// Cœur de la dictée hors ligne, sans Flutter (testable en ligne de commande) :
// le son passe par le détecteur de voix (Silero VAD) puis chaque phrase par Whisper.
import 'dart:math';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

/// Phrases que Whisper « invente » parfois sur un silence ou un bruit (héritées des sous-titres
/// qui ont servi à l'entraîner). On les ignore.
final _hallucinations = RegExp(
  r"sous-titr|amara\.org|merci d'avoir regardé|abonnez-vous|^\W*(merci\.?|\.+|…)\W*$",
  caseSensitive: false,
);

bool estHallucination(String texte) => texte.trim().isEmpty || _hallucinations.hasMatch(texte.trim());

/// Convertit du son 16 bits (petit-boutiste) en nombres entre -1 et 1.
Float32List pcm16VersFlottants(Uint8List octets) {
  final vue = ByteData.sublistView(octets);
  final n = octets.length ~/ 2;
  final sortie = Float32List(n);
  for (var i = 0; i < n; i++) {
    sortie[i] = vue.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return sortie;
}

class Transcripteur {
  Transcripteur({required String dossier, required String modele, int fils = 2, required this.onEtat}) {
    String chemin(String f) => '$dossier/$f';
    _vad = so.VoiceActivityDetector(
      config: so.VadModelConfig(
        sileroVad: so.SileroVadModelConfig(
          model: chemin('silero_vad.onnx'),
          minSilenceDuration: 0.7,
          minSpeechDuration: 0.3,
          maxSpeechDuration: 20,
          windowSize: _fenetre,
        ),
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: 60,
    );
    _whisper = so.OfflineRecognizer(
      so.OfflineRecognizerConfig(
        model: so.OfflineModelConfig(
          whisper: so.OfflineWhisperModelConfig(
            encoder: chemin('$modele-encoder.int8.onnx'),
            decoder: chemin('$modele-decoder.int8.onnx'),
            language: 'fr',
            task: 'transcribe',
          ),
          tokens: chemin('$modele-tokens.txt'),
          numThreads: fils,
          debug: false,
        ),
      ),
    );
  }

  static const _fenetre = 512;
  static const _frequence = 16000;

  /// Son gardé avant le début détecté d'une phrase : le détecteur coupe souvent la première syllabe.
  static const _avant = _frequence * 4 ~/ 10;

  /// « Écoute… », « Transcription… » ou '' (silence).
  final void Function(String etat) onEtat;

  late final so.VoiceActivityDetector _vad;
  late final so.OfflineRecognizer _whisper;

  var _attente = Float32List(0);
  var _parlait = false;

  // Historique du son (pour reprendre un peu avant chaque phrase).
  final _historique = Float32List(_frequence * 45);
  var _rempli = 0;
  var _origine = 0; // position absolue de _historique[0]

  void _memoriser(Float32List bloc) {
    if (_rempli + bloc.length > _historique.length) {
      final garde = _frequence * 25;
      final decalage = _rempli - garde;
      _historique.setRange(0, garde, _historique, decalage);
      _origine += decalage;
      _rempli = garde;
    }
    _historique.setRange(_rempli, _rempli + bloc.length, bloc);
    _rempli += bloc.length;
  }

  /// Ajoute du son ; renvoie les phrases terminées.
  List<String> ajouter(Float32List echantillons) {
    final tout = Float32List(_attente.length + echantillons.length)
      ..setAll(0, _attente)
      ..setAll(_attente.length, echantillons);
    final phrases = <String>[];
    var debut = 0;
    while (tout.length - debut >= _fenetre) {
      final bloc = Float32List.sublistView(tout, debut, debut + _fenetre);
      _memoriser(bloc);
      _vad.acceptWaveform(bloc);
      debut += _fenetre;
      final parle = _vad.isDetected();
      if (parle != _parlait) {
        _parlait = parle;
        onEtat(parle ? 'Écoute…' : '');
      }
      phrases.addAll(_transcrire());
    }
    _attente = Float32List.fromList(Float32List.sublistView(tout, debut));
    return phrases;
  }

  /// Fin de la dictée : transcrit ce qui reste.
  List<String> terminer() {
    _vad.flush();
    return _transcrire();
  }

  List<String> _transcrire() {
    final phrases = <String>[];
    while (!_vad.isEmpty()) {
      final segment = _vad.front();
      _vad.pop();
      onEtat('Transcription…');
      var son = segment.samples;
      final debutAvecMarge = max(segment.start - _avant, _origine);
      final fin = segment.start + son.length;
      if (debutAvecMarge < segment.start && fin <= _origine + _rempli) {
        son = Float32List.fromList(Float32List.sublistView(_historique, debutAvecMarge - _origine, fin - _origine));
      }
      final flux = _whisper.createStream();
      // Par défaut, Whisper s'arrête à 6 jetons par seconde : trop peu pour un débit rapide.
      if (flux.hasOption(key: 'max_tokens_per_second')) flux.setOption(key: 'max_tokens_per_second', value: '20');
      flux.acceptWaveform(samples: son, sampleRate: _frequence);
      _whisper.decode(flux);
      final texte = _whisper.getResult(flux).text.trim();
      flux.free();
      if (!estHallucination(texte)) phrases.add(texte);
      onEtat(_parlait ? 'Écoute…' : '');
    }
    return phrases;
  }

  void liberer() {
    _vad.free();
    _whisper.free();
  }
}
