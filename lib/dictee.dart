// Dictée vocale avec la reconnaissance vocale du système (Android).
// Elle se relance d'elle-même après chaque pause, jusqu'à ce qu'on l'arrête.
import 'dart:io';

import 'package:speech_to_text/speech_to_text.dart';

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

  static bool get disponibleSurCettePlateforme => Platform.isAndroid || Platform.isIOS;

  bool get active => _active;

  Future<void> basculer() => _active ? arreter() : demarrer();

  Future<void> demarrer() async {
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

  Future<void> arreter() async {
    _active = false;
    await _stt.stop();
    onProvisoire('');
    onEtat(false, null);
  }

  String _messageErreur(String code) => switch (code) {
        'error_permission' || 'error_insufficient_permissions' => "Autorisez l'accès au micro dans les réglages d'Android.",
        'error_network' => 'Réseau indisponible : installez le pack de reconnaissance vocale française hors ligne.',
        'error_language_not_supported' || 'error_language_unavailable' =>
          'Le français n\'est pas installé pour la reconnaissance vocale (Réglages > Système > Langues > Reconnaissance vocale).',
        _ => 'Dictée interrompue ($code).',
      };
}

/// Remplace la ponctuation dictée (« virgule », « point d'interrogation »…) par les signes.
String ponctuationParlee(String texte) {
  const remplacements = <String, String>{
    r"\s*point d'interrogation": ' ?',
    r"\s*point d'exclamation": ' !',
    r'\s*points de suspension': '…',
    r'\s*point[- ]virgule': ' ;',
    r'\s*deux[- ]points': ' :',
    r'\s*virgule': ',',
    r'\s*(?:à la ligne|nouveau paragraphe)\s*': '\n',
    r'\s*ouvrez les guillemets\s*': ' « ',
    r'\s*fermez les guillemets': ' »',
    r'\s*point$': '.',
  };
  var t = texte.trim();
  remplacements.forEach((motif, signe) {
    t = t.replaceAll(RegExp(motif, caseSensitive: false), signe);
  });
  // Typographie française : espace insécable avant ; : ! ?
  t = t.replaceAllMapped(RegExp(r' ([;:!?»])'), (m) => ' ${m[1]}');
  t = t.replaceAll('« ', '« ');
  return t.trim();
}
