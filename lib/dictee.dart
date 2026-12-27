// Dictée vocale. Deux moteurs au choix (Réglages > Écriture > Dictée) :
// - la reconnaissance vocale du système (Android), qui se relance d'elle-même
//   après chaque pause jusqu'à ce qu'on l'arrête ;
// - Whisper, entièrement hors ligne (Android, Linux, Windows), voir dictee_whisper.dart.
import 'dart:io';

import 'package:speech_to_text/speech_to_text.dart';

import 'dictee_whisper.dart';
import 'reglages.dart';

class Dictee {
  Dictee({required this.onTexte, required this.onProvisoire, required this.onEtat});

  /// Texte définitif d'une phrase dictée.
  final void Function(String texte) onTexte;

  /// Texte en cours de reconnaissance (affiché, pas encore inséré).
  final void Function(String texte) onProvisoire;

  /// Vrai quand la dictée est en cours.
  final void Function(bool active, String? erreur) onEtat;

  final _stt = SpeechToText();
  bool _active = false;
  bool _pret = false;

  static bool get disponibleSurCettePlateforme =>
      Platform.isAndroid || Platform.isIOS || Platform.isLinux || Platform.isWindows;

  /// Le moteur du système n'existe que sur Android et iOS : ailleurs, toujours Whisper.
  static bool get horsLigne => Reglages.instance.moteurDictee == 'whisper' || !(Platform.isAndroid || Platform.isIOS);

  DicteeWhisper? _whisper;

  bool get active => _active;

  Future<void> basculer() => _active ? arreter() : demarrer();

  Future<void> demarrer() async {
    if (horsLigne) return _demarrerWhisper();
    if (!_pret) {
      _pret = await _stt.initialize(
        onStatus: (statut) {
          // « done » : la phrase est terminée ; on reprend l'écoute si la dictée est toujours active.
          if (statut == SpeechToText.doneStatus && _active) _ecouter();
        },
        onError: (e) {
          if (e.permanent) {
            _active = false;
            onEtat(false, _messageErreur(e.errorMsg));
          }
        },
      );
      if (!_pret) {
        onEtat(false, "La reconnaissance vocale n'est pas disponible (micro refusé ou service absent).");
        return;
      }
    }
    _active = true;
    onEtat(true, null);
    await _ecouter();
  }

  Future<void> _ecouter() async {
    if (_stt.isListening) return;
    await _stt.listen(
      onResult: (r) {
        if (r.finalResult) {
          onProvisoire('');
          final t = ponctuationParlee(r.recognizedWords);
          if (t.isNotEmpty) onTexte(t);
        } else {
          onProvisoire(r.recognizedWords);
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: 'fr_FR',
        listenMode: ListenMode.dictation,
        partialResults: true,
        autoPunctuation: true,
        pauseFor: const Duration(seconds: 4),
        listenFor: const Duration(minutes: 5),
      ),
    );
  }

  Future<void> _demarrerWhisper() async {
    _active = true;
    onEtat(true, null);
    _whisper ??= DicteeWhisper(
      onTexte: (t) {
        final texte = ponctuationParlee(t);
        if (texte.isNotEmpty) onTexte(texte);
      },
      onEcoute: onProvisoire,
      onErreur: (m) => onEtat(_active, m),
    );
    final erreur = await _whisper!.demarrer(modeleWhisper(Reglages.instance.modeleWhisper));
    if (erreur != null) {
      _active = false;
      onProvisoire('');
      onEtat(false, erreur);
    }
  }

  Future<void> arreter() async {
    _active = false;
    if (_whisper != null) {
      onProvisoire('Fin de la transcription…');
      await _whisper!.arreter();
      onProvisoire('');
      onEtat(false, null);
      return;
    }
    await _stt.stop();
    onProvisoire('');
    onEtat(false, null);
  }

  String _messageErreur(String code) => switch (code) {
        'error_permission' || 'error_insufficient_permissions' => "Autorisez l'accès au micro dans les réglages ${Platform.isIOS ? "de l'iPad (Graphiarium)" : "d'Android"}.",
        'error_network' => 'Réseau indisponible : installez le pack de reconnaissance vocale française hors ligne.',
        'error_language_not_supported' || 'error_language_unavailable' =>
          'Le français n\'est pas installé pour la reconnaissance vocale (Réglages > Système > Langues > Reconnaissance vocale).',
        _ => 'Dictée interrompue ($code).',
      };
}

/// Remplace la ponctuation dictée (« virgule », « point d'interrogation »…) par les signes.
/// Whisper ajoute parfois sa propre ponctuation autour des mots dictés (« virgule, ») :
/// les signes en double sont ensuite nettoyés.
String ponctuationParlee(String texte) {
  const remplacements = <String, String>{
    r"\s*\bpoints? d'interrogation\b[.,]?": ' ?',
    r"\s*\bpoints? d'exclamation\b[.,]?": ' !',
    r'\s*\bpoints de suspension\b[.,]?': '…',
    r'\s*\bpoint[- ]virgule\b[.,]?': ' ;',
    r'\s*\bdeux[- ]points\b[.,]?': ' :',
    r'\s*\bvirgule\b[.,]?': ',',
    r'[.,]?\s*\b(?:point à la ligne)\b[.,]?\s*': '.\n',
    r'\s*(?:(?<!\w)à la ligne|\bnouveau paragraphe)\b[.,]?\s*': '\n',
    r'\s*\bouvrez les guillemets\b[.,]?\s*': ' « ',
    r'[.,]?\s*\bfermez les guillemets\b': ' »',
    r'\s*\bpoint\b\.?$': '.',
  };
  var t = texte.trim();
  remplacements.forEach((motif, signe) {
    t = t.replaceAll(RegExp(motif, caseSensitive: false, unicode: true), signe);
  });
  // Signes en double (« , . » → « , ») et ponctuation orpheline en début de ligne.
  t = t.replaceAllMapped(RegExp(r'([,;:!?…])\s*[.,]'), (m) => m[1]!);
  t = t.replaceAll(RegExp(r'\n\s*[.,]\s*'), '\n');
  t = t.replaceAllMapped(RegExp(r',\s*([?!;:])'), (m) => ' ${m[1]}');
  t = t.replaceAllMapped(RegExp(r',\s*([.…])'), (m) => m[1]!);
  t = t.replaceAll(RegExp(r',(?=\S)'), ', ');
  // Typographie française : espace insécable avant ; : ! ? »
  t = t.replaceAllMapped(RegExp(r' ([;:!?»])'), (m) => ' ${m[1]}');
  t = t.replaceAll('« ', '« ');
  return t.trim();
}
