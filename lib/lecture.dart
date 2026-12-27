// Lecture à voix haute d'une scène, paragraphe par paragraphe.
//
// - Android et iPad : la voix de synthèse du système (canal « graphiarium/voix »).
// - Windows : la voix française du système (System.Speech, par PowerShell).
// - Linux : une voix hors ligne (sherpa-onnx), Piper « Siwis » ou Kokoro, téléchargée une fois. Le texte
//   est d'abord converti en phonèmes par espeak-ng (paquet espeak-ng), puis chaque
//   paragraphe est synthétisé dans un isolat (pendant la lecture du précédent) et
//   joué par paplay ou aplay.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

import 'reglages.dart';
import 'src/rust/api/dictee.dart' as rust;

/// Voix françaises proposées sur ordinateur (archives publiées par le projet sherpa-onnx).
class VoixOrdinateur {
  const VoixOrdinateur(this.id, this.nom, this.archive, this.taille, this.description, {this.locuteur = 0});
  final String id;
  final String nom;
  final String archive;
  final String taille;
  final String description;

  /// Numéro de la voix dans le modèle (Kokoro contient plusieurs voix).
  final int locuteur;
  bool get kokoro => id == 'kokoro';
}

const voixOrdinateur = [
  VoixOrdinateur('piper', 'Piper « Siwis »', 'vits-piper-fr_FR-siwis-medium', '67 Mo',
      "Légère et rapide. Données SIWIS de l'université d'Édimbourg, licence CC-BY 4.0."),
  VoixOrdinateur('kokoro', 'Kokoro-82M « Siwis »', 'kokoro-int8-multi-lang-v1_0', '132 Mo',
      'Plus naturelle, un peu plus lente à préparer chaque paragraphe. Modèle Kokoro-82M (licence Apache 2.0).',
      locuteur: 30),
];

VoixOrdinateur get voixChoisie =>
    voixOrdinateur.firstWhere((v) => v.id == Reglages.instance.voixLecture, orElse: () => voixOrdinateur.first);
String get tailleVoix => voixChoisie.taille;
final _depotVoix =
    Platform.environment['ATELIER_VOIX_URL'] ?? 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';

bool get voixDuSysteme => Platform.isAndroid || Platform.isIOS || Platform.isWindows;

Future<Directory> dossierVoix([VoixOrdinateur? v]) async {
  final base = await getApplicationSupportDirectory();
  return Directory('${base.path}${Platform.pathSeparator}voix${Platform.pathSeparator}${(v ?? voixChoisie).archive}');
}

Future<File?> _modeleVoix([VoixOrdinateur? v]) async {
  final d = await dossierVoix(v);
  if (!await d.exists()) return null;
  await for (final e in d.list()) {
    if (e is File && e.path.endsWith('.onnx')) return e;
  }
  return null;
}

Future<bool> voixInstallee([VoixOrdinateur? v]) async => voixDuSysteme || await _modeleVoix(v) != null;

/// Linux : espeak-ng (conversion du texte en phonèmes) est-il présent ?
Future<bool> espeakPresent() async {
  if (voixDuSysteme) return true;
  try {
    return (await Process.run('espeak-ng', ['--version'])).exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// Télécharge la voix ; le flux donne l'avancement de 0 à 1.
Stream<double> installerVoix([VoixOrdinateur? v]) async* {
  final voix = v ?? voixChoisie;
  final d = await dossierVoix(voix);
  await d.parent.create(recursive: true);
  await for (final a in rust.installerVoix(url: '$_depotVoix/${voix.archive}.tar.bz2', dossier: d.path)) {
    if (a.erreur != null) throw Exception(a.erreur);
    if (a.total > BigInt.zero) yield 0.99 * a.recus.toDouble() / a.total.toDouble();
  }
  yield 1;
}

Future<void> supprimerVoix([VoixOrdinateur? v]) async {
  final d = await dossierVoix(v);
  if (await d.exists()) await d.delete(recursive: true);
}

class LectureVoix extends ChangeNotifier {
  LectureVoix._();
  static final LectureVoix instance = LectureVoix._();
  static const _canal = MethodChannel('graphiarium/voix');

  bool _active = false;
  bool get active => _active;
  int _jeton = 0;
  Process? _lecteur;

  // Synthèse (ordinateur).
  Isolate? _isolat;
  SendPort? _versIsolat;
  String? _voixIsolat;
  final _reponses = StreamController<Object>.broadcast();
  Directory? _temp;

  void arreter() {
    _jeton++;
    _lecteur?.kill();
    _lecteur = null;
    if (voixDuSysteme) unawaited(_canal.invokeMethod('arreter').catchError((_) => null));
    if (_active) {
      _active = false;
      notifyListeners();
    }
  }

  /// Lit les morceaux dans l'ordre. `onMorceau` est appelé au début de chacun.
  /// L'erreur éventuelle est levée.
  Future<void> lire(List<String> morceaux, {double vitesse = 1.0, void Function(int i)? onMorceau}) async {
    arreter();
    final jeton = ++_jeton;
    _active = true;
    notifyListeners();
    try {
      if (Platform.isWindows) {
        for (var i = 0; i < morceaux.length && jeton == _jeton; i++) {
          onMorceau?.call(i);
          await _direWindows(morceaux[i], vitesse, jeton);
        }
      } else if (voixDuSysteme) {
        for (var i = 0; i < morceaux.length && jeton == _jeton; i++) {
          onMorceau?.call(i);
          await _canal.invokeMethod('lire', {'texte': morceaux[i], 'vitesse': vitesse});
        }
      } else {
        await _demarrerIsolat();
        Future<String>? suivant = _synthetiser(morceaux.first, vitesse, 0);
        for (var i = 0; i < morceaux.length && jeton == _jeton; i++) {
          final fichier = await suivant!;
          if (jeton != _jeton) break;
          suivant = i + 1 < morceaux.length ? _synthetiser(morceaux[i + 1], vitesse, (i + 1) % 2) : null;
          onMorceau?.call(i);
          await _jouer(fichier, jeton);
        }
      }
    } finally {
      if (jeton == _jeton) {
        _active = false;
        notifyListeners();
      }
    }
  }

  /// Windows : voix du système (française si elle est installée).
  Future<void> _direWindows(String texte, double vitesse, int jeton) async {
    final t = texte.replaceAll("'", "''");
    final rate = ((vitesse - 1) * 10).round().clamp(-10, 10);
    final script = '''
Add-Type -AssemblyName System.Speech
\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
\$v = \$s.GetInstalledVoices() | Where-Object { \$_.VoiceInfo.Culture.Name -like 'fr*' } | Select-Object -First 1
if (\$v) { \$s.SelectVoice(\$v.VoiceInfo.Name) }
\$s.Rate = $rate
\$s.Speak('$t')
''';
    final octets = <int>[];
    for (final u in script.codeUnits) {
      octets
        ..add(u & 0xff)
        ..add(u >> 8);
    }
    _lecteur = await Process.start('powershell', ['-NoProfile', '-EncodedCommand', base64Encode(octets)]);
    if (jeton != _jeton) {
      _lecteur?.kill();
      return;
    }
    await _lecteur?.exitCode;
  }

  Future<void> _demarrerIsolat() async {
    final voix = voixChoisie;
    if (_versIsolat != null && _voixIsolat == voix.id) return;
    if (_isolat != null) liberer();
    final modele = await _modeleVoix(voix);
    if (modele == null) throw Exception("La voix n'est pas installée.");
    final d = modele.parent.path;
    _temp ??= await Directory.systemTemp.createTemp('graphiarium-voix');
    final retour = ReceivePort();
    final pret = Completer<SendPort>();
    retour.listen((m) {
      if (m is SendPort) {
        pret.complete(m);
      } else {
        _reponses.add(m);
      }
    });
    _isolat = await Isolate.spawn(_travail, [
      retour.sendPort,
      modele.path,
      '$d${Platform.pathSeparator}tokens.txt',
      d,
      min(4, Platform.numberOfProcessors),
      voix.kokoro,
      voix.locuteur,
    ]);
    _versIsolat = await pret.future.timeout(const Duration(seconds: 60));
    _voixIsolat = voix.id;
  }

  Future<String> _synthetiser(String texte, double vitesse, int n) async {
    final fichier = '${_temp!.path}${Platform.pathSeparator}morceau-$n.wav';
    final reponse = _reponses.stream.firstWhere((m) => m is (String, String?) && m.$1 == fichier);
    _versIsolat!.send((texte, vitesse, fichier));
    final r = await reponse as (String, String?);
    if (r.$2 != null) throw Exception(r.$2);
    return fichier;
  }

  Future<void> _jouer(String fichier, int jeton) async {
    try {
      _lecteur = await Process.start('paplay', [fichier]);
    } on ProcessException {
      _lecteur = await Process.start('aplay', ['-q', fichier]);
    }
    if (jeton != _jeton) {
      _lecteur?.kill();
      return;
    }
    await _lecteur?.exitCode;
  }

  /// Libère la voix (mémoire) : appelé quand on quitte le roman.
  void liberer() {
    arreter();
    _isolat?.kill(priority: Isolate.immediate);
    _isolat = null;
    _versIsolat = null;
  }
}

void _travail(List<Object> args) {
  final retour = args[0] as SendPort;
  final dossier = args[3] as String;
  final kokoro = args[5] as bool;
  final locuteur = args[6] as int;
  so.initBindings();
  final sep = Platform.pathSeparator;
  final tts = so.OfflineTts(so.OfflineTtsConfig(
    model: so.OfflineTtsModelConfig(
      vits: kokoro ? const so.OfflineTtsVitsModelConfig() : so.OfflineTtsVitsModelConfig(model: args[1] as String, tokens: args[2] as String),
      kokoro: kokoro
          ? so.OfflineTtsKokoroModelConfig(
              model: args[1] as String,
              voices: '$dossier${sep}voices.bin',
              tokens: args[2] as String,
              dictDir: '$dossier${sep}dict',
              lexicon: '$dossier${sep}lexicon-us-en.txt,$dossier${sep}lexicon-zh.txt',
            )
          : const so.OfflineTtsKokoroModelConfig(),
      numThreads: args[4] as int,
    ),
  ));
  final symboles = {
    for (final l in File(args[2] as String).readAsLinesSync())
      if (l.isNotEmpty) l.runes.first,
  };
  final entree = ReceivePort();
  retour.send(entree.sendPort);
  entree.listen((m) {
    final (texte, vitesse, fichier) = m as (String, double, String);
    try {
      final phrases = phonemesPiper(texte, (clause) {
        final r = Process.runSync('espeak-ng', ['--path=$dossier', '-q', '-v', 'fr', '--ipa', clause], stdoutEncoding: utf8);
        if (r.exitCode != 0) throw Exception('espeak-ng : ${r.stderr}');
        return '${r.stdout}';
      });
      final codes = [
        for (final p in phrases)
          if (p.runes.where(symboles.contains).isNotEmpty) p.runes.where(symboles.contains).toList(),
      ];
      if (codes.isEmpty) throw Exception('rien à lire');
      final audio = tts.generateWithConfig(text: '', config: so.OfflineTtsGenerationConfig(sid: locuteur, speed: vitesse, phonemeCodepoints: codes));
      so.writeWave(filename: fichier, samples: audio.samples, sampleRate: audio.sampleRate);
      retour.send((fichier, null));
    } catch (e) {
      retour.send((fichier, '$e'));
    }
  });
}

/// Phonèmes d'un paragraphe, phrase par phrase, au format des voix Piper : la
/// transcription API d'espeak-ng de chaque proposition, suivie de sa ponctuation.
List<String> phonemesPiper(String texte, String Function(String clause) ipa) {
  final phrases = <String>[];
  var courante = StringBuffer();
  final propositions = RegExp(r'([^,.;:!?…]+)([,.;:!?…]*)').allMatches(texte.replaceAll(RegExp(r'[«»“”"]'), ' '));
  for (final m in propositions) {
    final mots = m[1]!.trim();
    final ponct = m[2]!;
    if (mots.isNotEmpty && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(mots)) {
      final p = ipa(mots).replaceAll('-', '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (p.isNotEmpty) {
        if (courante.isNotEmpty) courante.write(' ');
        courante.write(p);
      }
    }
    final fin = ponct.contains(RegExp(r'[.!?…]'));
    if (courante.isNotEmpty && ponct.isNotEmpty) {
      courante.write(switch (ponct) {
        _ when ponct.contains('?') => '?',
        _ when ponct.contains('!') => '!',
        _ when fin => '.',
        _ => ponct[0],
      });
    }
    if (fin && courante.isNotEmpty) {
      phrases.add(courante.toString());
      courante = StringBuffer();
    }
  }
  if (courante.isNotEmpty) phrases.add('$courante.');
  return phrases;
}

/// Découpe un texte en paragraphes à lire (les lignes vides sont sautées). Renvoie
/// chaque paragraphe avec sa position de début dans le texte.
List<(int, String)> paragraphesALire(String texte, {int depuis = 0}) {
  final sortie = <(int, String)>[];
  var pos = 0;
  for (final ligne in texte.split('\n')) {
    final fin = pos + ligne.length;
    if (fin >= depuis && ligne.trim().isNotEmpty && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(ligne)) {
      final debut = max(pos, depuis);
      final t = texte.substring(debut, fin).trim();
      if (t.isNotEmpty) sortie.add((debut, t));
    }
    pos = fin + 1;
  }
  return sortie;
}
