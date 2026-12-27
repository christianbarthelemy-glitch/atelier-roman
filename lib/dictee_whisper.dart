// Dictée hors ligne : le micro est écouté par « record », la voix est repérée par
// Silero VAD, et chaque phrase est transcrite par Whisper (sherpa-onnx), le tout
// sur l'appareil, sans connexion. Le calcul tourne dans un isolat à part pour ne
// pas figer l'interface.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

import 'dictee_moteur.dart';
import 'src/rust/api/dictee.dart' as rust;

/// Un modèle Whisper proposé au téléchargement.
class ModeleWhisper {
  const ModeleWhisper(this.id, this.titre, this.description, this.aTelecharger, this.installe);
  final String id;
  final String titre;
  final String description;
  final String aTelecharger;
  final String installe;

  String get url => '$_depot/sherpa-onnx-whisper-$id.tar.bz2';
  List<String> get fichiers => ['$id-encoder.int8.onnx', '$id-decoder.int8.onnx', '$id-tokens.txt', 'silero_vad.onnx'];
}

/// Adresse des modèles (publiés par le projet sherpa-onnx). La variable d'environnement
/// ATELIER_MODELES_URL permet d'en utiliser une copie (miroir local, essais).
final _depot = Platform.environment['ATELIER_MODELES_URL'] ?? 'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models';

String get urlDetecteurVoix => '$_depot/silero_vad.onnx';

/// Du plus petit au plus gros (place occupée une fois installé).
const modelesWhisper = <ModeleWhisper>[
  ModeleWhisper('base', 'Whisper base (léger) · 160 Mo', 'Plus rapide, mais fait plus de fautes. Pour les appareils modestes.', '200 Mo',
      '160 Mo'),
  ModeleWhisper('small', 'Whisper small (recommandé) · 360 Mo',
      'Bonne qualité en français. Conseillé sur ordinateur et appareils récents.', '640 Mo', '360 Mo'),
  ModeleWhisper('medium', 'Whisper medium · 950 Mo', "Plus précis que small, mais nettement plus lent. Pour un ordinateur puissant ; trop lent sur téléphone.",
      '1,9 Go', '950 Mo'),
  ModeleWhisper('turbo', 'Whisper large-v3 turbo · 1 Go',
      'Le plus précis, et plus rapide que medium. Pour un ordinateur puissant (2 Go de mémoire libre au moins).', '560 Mo', '1 Go'),
];

ModeleWhisper modeleWhisper(String id) => modelesWhisper.firstWhere((m) => m.id == id, orElse: () => modelesWhisper[1]);

/// Dossier où sont rangés les modèles (dans les données de l'application, pas avec les romans).
Future<Directory> dossierModele(ModeleWhisper m) async {
  final base = await getApplicationSupportDirectory();
  return Directory('${base.path}${Platform.pathSeparator}dictee${Platform.pathSeparator}whisper-${m.id}');
}

Future<bool> modeleInstalle(ModeleWhisper m) async {
  final d = await dossierModele(m);
  for (final f in m.fichiers) {
    if (!await File('${d.path}${Platform.pathSeparator}$f').exists()) return false;
  }
  return true;
}

/// Télécharge et installe le modèle. Le flux donne l'avancement de 0 à 1.
Stream<double> installerModele(ModeleWhisper m) async* {
  final d = await dossierModele(m);
  await for (final a in rust.installerModeleDictee(urlModele: m.url, urlVad: urlDetecteurVoix, dossier: d.path)) {
    if (a.erreur != null) throw Exception(a.erreur);
    if (a.etape == 0 && a.total > BigInt.zero) {
      yield 0.99 * a.recus.toDouble() / a.total.toDouble();
    } else if (a.etape == 1) {
      yield 0.99;
    }
  }
  yield 1;
}

void annulerInstallation() => rust.annulerInstallationDictee();

Future<void> supprimerModeleWhisper(ModeleWhisper m) async {
  final d = await dossierModele(m);
  if (await d.exists()) await d.delete(recursive: true);
}

/// Moteur de dictée Whisper. [onTexte] reçoit chaque phrase reconnue ;
/// [onEcoute] dit si quelqu'un parle (vrai) ou si une phrase est en cours de transcription.
class DicteeWhisper {
  DicteeWhisper({required this.onTexte, required this.onEcoute, required this.onErreur});

  final void Function(String texte) onTexte;
  final void Function(String etat) onEcoute;
  final void Function(String message) onErreur;

  final _micro = AudioRecorder();
  Isolate? _isolat;
  SendPort? _versIsolat;
  ReceivePort? _retour;
  StreamSubscription<Uint8List>? _abonnement;
  int? _octetEnAttente;

  /// Démarre l'écoute. Renvoie un message d'erreur, ou null si tout va bien.
  Future<String?> demarrer(ModeleWhisper modele) async {
    if (!await modeleInstalle(modele)) {
      return 'Le modèle de dictée hors ligne n\'est pas installé (Réglages > Écriture > Dictée).';
    }
    if (!await _micro.hasPermission()) {
      return Platform.isAndroid || Platform.isIOS ? "Autorisez l'accès au micro dans les réglages ${Platform.isIOS ? "de l'iPad (Graphiarium)" : "d'Android"}." : 'Le micro est inaccessible.';
    }
    final dossier = (await dossierModele(modele)).path;
    final retour = ReceivePort();
    _retour = retour;
    final pret = Completer<String?>();
    retour.listen((message) {
      if (message is SendPort) {
        _versIsolat = message;
      } else if (message is List && message.first == 'pret') {
        if (!pret.isCompleted) pret.complete(null);
      } else if (message is List && message.first == 'erreur') {
        if (!pret.isCompleted) {
          pret.complete(message[1] as String);
        } else {
          onErreur(message[1] as String);
        }
      } else if (message is List && message.first == 'texte') {
        onTexte(message[1] as String);
      } else if (message is List && message.first == 'etat') {
        onEcoute(message[1] as String);
      }
    });
    onEcoute('Chargement du modèle…');
    _isolat = await Isolate.spawn(_travail, [retour.sendPort, dossier, modele.id, min(4, Platform.numberOfProcessors)]);
    final erreur = await pret.future;
    if (erreur != null) {
      await _fermer();
      return erreur;
    }
    try {
      final flux = await _micro.startStream(
        const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1, autoGain: true, noiseSuppress: true),
      );
      _abonnement = flux.listen(_envoyer, onError: (Object e) => onErreur('Micro : $e'));
    } catch (e) {
      await _fermer();
      return Platform.isLinux
          ? 'Micro inaccessible ($e). Sous Linux, installez « pulseaudio-utils » : sudo apt install pulseaudio-utils'
          : 'Micro inaccessible ($e).';
    }
    onEcoute('');
    return null;
  }

  /// Convertit le son 16 bits du micro en nombres entre -1 et 1 pour sherpa-onnx.
  void _envoyer(Uint8List octets) {
    var donnees = octets;
    if (_octetEnAttente != null) {
      donnees = Uint8List(octets.length + 1)
        ..[0] = _octetEnAttente!
        ..setRange(1, octets.length + 1, octets);
      _octetEnAttente = null;
    }
    if (donnees.length.isOdd) {
      _octetEnAttente = donnees.last;
      donnees = Uint8List.sublistView(donnees, 0, donnees.length - 1);
    }
    _versIsolat?.send(pcm16VersFlottants(donnees));
  }

  /// Arrête le micro ; la dernière phrase est encore transcrite avant la fermeture.
  Future<void> arreter() async {
    await _abonnement?.cancel();
    _abonnement = null;
    try {
      await _micro.stop();
    } catch (_) {}
    final fini = Completer<void>();
    if (_isolat != null) {
      // L'isolat transcrit ce qui reste puis s'arrête ; ses dernières phrases arrivent encore.
      final sortie = ReceivePort();
      _isolat!.addOnExitListener(sortie.sendPort);
      sortie.first.then((_) => fini.complete());
      _versIsolat?.send('fin');
      await fini.future.timeout(const Duration(seconds: 60), onTimeout: () {});
      sortie.close();
    }
    await _fermer();
  }

  Future<void> _fermer() async {
    _isolat?.kill(priority: Isolate.immediate);
    _isolat = null;
    _versIsolat = null;
    _retour?.close();
    _retour = null;
    _octetEnAttente = null;
  }

  Future<void> liberer() async {
    await arreter();
    await _micro.dispose();
  }
}

/// Travail de l'isolat : détection de la voix puis transcription de chaque phrase.
void _travail(List<Object> args) {
  final retour = args[0] as SendPort;
  final Transcripteur transcripteur;
  try {
    so.initBindings();
    transcripteur = Transcripteur(
      dossier: args[1] as String,
      modele: args[2] as String,
      fils: args[3] as int,
      onEtat: (etat) => retour.send(['etat', etat]),
    );
  } catch (e) {
    retour.send(['erreur', 'Impossible de charger le modèle de dictée : $e']);
    return;
  }
  final reception = ReceivePort();
  retour.send(reception.sendPort);
  retour.send(['pret']);
  reception.listen((message) {
    if (message is Float32List) {
      for (final t in transcripteur.ajouter(message)) {
        retour.send(['texte', t]);
      }
    } else if (message == 'fin') {
      for (final t in transcripteur.terminer()) {
        retour.send(['texte', t]);
      }
      transcripteur.liberer();
      reception.close();
      Isolate.exit();
    }
  });
}
