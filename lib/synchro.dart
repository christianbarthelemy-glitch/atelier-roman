// Synchronisation du dossier des romans avec Nextcloud ou un autre cloud WebDAV.
//
// Le compte (genre, adresse, identifiant, mot de passe d'application) est rangé dans
// compte-nextcloud.json, dans le dossier de l'application, lisible par vous seul.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'ecrans/conflits.dart';
import 'modifications.dart';
import 'src/rust/api/synchro.dart' as rust;
import 'stockage.dart';

class CompteNextcloud {
  CompteNextcloud({
    this.genre = 'nextcloud',
    this.adresse = '',
    this.utilisateur = '',
    this.motDePasse = '',
    this.dossier = 'Graphiarium',
  });

  /// « nextcloud » (adresse du site) ou « webdav » (adresse WebDAV complète d'un autre service).
  String genre;
  bool get nextcloud => genre != 'webdav';

  /// Nom du service, pour l'interface.
  String get nomService => nextcloud ? 'Nextcloud' : 'votre cloud';

  String adresse;
  String utilisateur;
  String motDePasse;
  String dossier;

  bool get complet => adresse.trim().isNotEmpty && utilisateur.trim().isNotEmpty && motDePasse.isNotEmpty;

  Map<String, dynamic> versJson() => {
    'genre': genre,
    'adresse': adresse,
    'utilisateur': utilisateur,
    'motDePasse': motDePasse,
    'dossier': dossier,
  };

  static CompteNextcloud depuisJson(Map<String, dynamic> j) => CompteNextcloud(
    genre: (j['genre'] as String?) ?? 'nextcloud',
    adresse: (j['adresse'] as String?) ?? '',
    utilisateur: (j['utilisateur'] as String?) ?? '',
    motDePasse: (j['motDePasse'] as String?) ?? '',
    dossier: (j['dossier'] as String?) ?? 'Graphiarium',
  );
}

enum EtatSynchro { inactive, enCours, reussie, erreur }

/// Enregistrements en cours (éditeur, fiches) : la synchronisation les attend.
final Set<Future<void>> _enregistrements = {};

/// À appeler autour de chaque écriture de fichier lancée sans attendre (en quittant un écran).
void suivreEnregistrement(Future<void> f) {
  _enregistrements.add(f);
  f.whenComplete(() => _enregistrements.remove(f));
}

/// Attend la fin des écritures lancées sans attendre.
Future<void> enregistrementsTermines() => Future.wait([..._enregistrements]);

class Synchro extends ChangeNotifier {
  Synchro._();
  static final Synchro instance = Synchro._();

  CompteNextcloud compte = CompteNextcloud();
  bool active = false;
  EtatSynchro etat = EtatSynchro.inactive;
  String message = '';
  DateTime? derniere;
  File? _fichier;
  Future<rust.RapportSynchro?>? _enCours;

  bool get configuree => active && compte.complet;

  /// La synchronisation au lancement du logiciel a eu lieu (réussie ou non).
  bool demarrageFait = false;

  /// Avancement de la synchronisation en cours : (fichiers examinés, total), total 0 au début.
  (int, int) get avancement {
    final a = rust.avancementSynchro();
    return (a.faits, a.total);
  }

  Future<File> _fichierCompte() async {
    if (_fichier != null) return _fichier!;
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
      base = '$maison${Platform.pathSeparator}.config${Platform.pathSeparator}atelier-roman';
    }
    return _fichier = File('$base${Platform.pathSeparator}compte-nextcloud.json');
  }

  Future<void> charger() async {
    try {
      final f = await _fichierCompte();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      compte = CompteNextcloud.depuisJson((j['compte'] as Map?)?.cast<String, dynamic>() ?? {});
      active = (j['active'] as bool?) ?? false;
    } catch (_) {}
  }

  Future<void> enregistrer() async {
    final f = await _fichierCompte();
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode({'active': active, 'compte': compte.versJson()}), flush: true);
    if (!Platform.isWindows) {
      // Lisible par vous seul.
      await Process.run('chmod', ['600', tmp.path]);
    }
    await tmp.rename(f.path);
    notifyListeners();
  }

  static String horodatage(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
      '${t.hour.toString().padLeft(2, '0')}h${t.minute.toString().padLeft(2, '0')}';

  Future<int> tester(CompteNextcloud c) => rust
      .testerNextcloud(
        adresse: c.adresse,
        utilisateur: c.utilisateur,
        motDePasse: c.motDePasse,
        dossierDistant: c.dossier,
        nextcloud: c.nextcloud,
      )
      .then((n) => n);

  /// Lance une synchronisation (ou attend celle en cours). Renvoie null si elle n'est pas configurée.
  Future<rust.RapportSynchro?> lancer() {
    if (!configuree) return Future.value(null);
    return _enCours ??= _lancer().whenComplete(() => _enCours = null);
  }

  Future<rust.RapportSynchro?> _lancer() async {
    etat = EtatSynchro.enCours;
    message = 'Synchronisation…';
    notifyListeners();
    try {
      await Future.wait([..._enregistrements]);
      final dossier = (await dossierRomans()).path;
      final r = await rust.synchroniserNextcloud(
        dossierLocal: dossier,
        adresse: compte.adresse,
        utilisateur: compte.utilisateur,
        motDePasse: compte.motDePasse,
        dossierDistant: compte.dossier,
        horodatage: horodatage(DateTime.now()),
        nextcloud: compte.nextcloud,
      );
      derniere = DateTime.now();
      etat = EtatSynchro.reussie;
      Modifications.instance.synchronise();
      final parties = [
        if (r.envoyes > 0) '${r.envoyes} envoyé${r.envoyes > 1 ? 's' : ''}',
        if (r.recus > 0) '${r.recus} reçu${r.recus > 1 ? 's' : ''}',
        if (r.supprimes > 0) '${r.supprimes} supprimé${r.supprimes > 1 ? 's' : ''}',
        if (r.conflits.isNotEmpty) '${r.conflits.length} conflit${r.conflits.length > 1 ? 's' : ''}',
      ];
      message = parties.isEmpty ? 'À jour' : parties.join(', ');
      notifyListeners();
      return r;
    } catch (e) {
      etat = EtatSynchro.erreur;
      message = '$e';
      notifyListeners();
      rethrow;
    }
  }

  /// Texte court pour l'interface : « À jour · 17h20 ».
  String get resume {
    if (!configuree) return 'Non configurée';
    final h = derniere == null
        ? ''
        : ' · ${derniere!.hour.toString().padLeft(2, '0')}h${derniere!.minute.toString().padLeft(2, '0')}';
    return switch (etat) {
      EtatSynchro.inactive => 'Pas encore synchronisé',
      EtatSynchro.enCours => 'Synchronisation…',
      EtatSynchro.reussie => '$message$h',
      EtatSynchro.erreur => 'Erreur : $message',
    };
  }
}

/// Lance la synchronisation et affiche le résultat (conflits, erreurs) en bas de l'écran.
/// `onRegler` ouvre l'écran des conflits (par défaut, il est simplement ouvert par-dessus).
Future<bool> synchroniserAvecMessage(BuildContext context, {VoidCallback? onRegler}) async {
  final messager = ScaffoldMessenger.of(context);
  final navigateur = Navigator.of(context);
  try {
    final r = await Synchro.instance.lancer();
    if (r == null) return false;
    signalerConflits(messager, navigateur, r, onRegler: onRegler);
    return true;
  } catch (e) {
    messager.showSnackBar(
      SnackBar(duration: const Duration(seconds: 8), content: Text('Synchronisation impossible : $e')),
    );
    return false;
  }
}

/// Affiche en bas de l'écran les copies créées lors de conflits, s'il y en a.
void signalerConflits(ScaffoldMessengerState messager, NavigatorState navigateur, rust.RapportSynchro r,
    {VoidCallback? onRegler}) {
  if (r.conflits.isEmpty) return;
  messager.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 12),
      content: Text(
        'Modifié sur deux appareils : les deux versions sont gardées. Copies créées :\n'
        '${r.conflits.map((c) => '• $c').join('\n')}',
      ),
      action: SnackBarAction(
        label: 'Régler',
        onPressed: onRegler ?? () => navigateur.push(MaterialPageRoute<void>(builder: (_) => const EcranConflits())),
      ),
    ),
  );
}
