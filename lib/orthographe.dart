// Correcteur orthographique : dictionnaire personnel et marquage des mots inconnus
// dans l'éditeur.
//
// Les mots inconnus sont marqués dans le document de l'éditeur par une « couleur »
// réservée (couleurFaute), affichée comme un soulignement ondulé rouge. Ce marquage
// n'est jamais enregistré : la conversion en Markdown ignore les couleurs, et il
// n'entre pas dans l'historique d'annulation.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:path_provider/path_provider.dart';

import 'src/rust/api/orthographe.dart' as rust;
import 'src/rust/api/projet.dart';
import 'stockage.dart';
import 'synchro.dart';

/// Valeur réservée de l'attribut « color » qui marque un mot inconnu.
const String couleurFaute = '#fe0001';

/// Valeur réservée de l'attribut « color » qui marque une faute de grammaire.
const String couleurGrammaire = '#0001fe';

/// Couleur du soulignement ondulé des fautes de grammaire.
const couleurSoulignementGrammaire = Color(0xFF1E6FD9);

/// Valeurs réservées qui surlignent les résultats d'une recherche (tous, et celui en cours).
const String couleurRecherche = '#fe0002';
const String couleurRechercheCourante = '#fe0003';

/// Valeurs réservées de l'analyse du style active : répétitions proches et tics personnels.
const String couleurRepetition = '#fe0004';
const String couleurTic = '#fe0005';

/// Valeurs réservées qui surlignent les passages commentés (commentaires de révision) :
/// « #fc » suivi de la couleur du commentaire (RRVVBB), par exemple « #fcffb300 ».
const String _prefixeCommentaire = '#fc';

/// Valeur réservée qui surligne un passage commenté de couleur [rvb] (0xRRVVBB).
String marqueCommentaire(int rvb) => '$_prefixeCommentaire${(rvb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Couleur (0xRRVVBB) d'une marque de commentaire, ou null si [valeur] n'en est pas une.
int? couleurMarqueCommentaire(Object? valeur) {
  if (valeur is! String || valeur.length != 9 || !valeur.startsWith(_prefixeCommentaire)) return null;
  return int.tryParse(valeur.substring(3), radix: 16);
}

bool estMarque(Object? couleur) =>
    couleur == couleurFaute ||
    couleur == couleurGrammaire ||
    couleur == couleurRecherche ||
    couleur == couleurRechercheCourante ||
    couleur == couleurRepetition ||
    couleur == couleurTic ||
    couleurMarqueCommentaire(couleur) != null;

/// Un mot du lexique du roman (mot inventé, nom propre…) et sa définition.
class EntreeLexique {
  EntreeLexique(this.mot, [this.definition = '']);
  String mot;
  String definition;
  Map<String, dynamic> versJson() => {'mot': mot, if (definition.isNotEmpty) 'definition': definition};
}

File _fichierLexique(String racine) => File('$racine${Platform.pathSeparator}lexique.json');

/// Lexique du roman (fichier lexique.json du roman, synchronisé avec lui).
Future<List<EntreeLexique>> lireLexique(String racine) async {
  try {
    final f = _fichierLexique(racine);
    if (!await f.exists()) return [];
    final j = jsonDecode(await f.readAsString());
    return [
      for (final e in ((j is Map ? j['mots'] : j) as List? ?? const []))
        if (e is Map && '${e['mot'] ?? ''}'.trim().isNotEmpty) EntreeLexique('${e['mot']}'.trim(), '${e['definition'] ?? ''}'),
    ]..sort((a, b) => a.mot.toLowerCase().compareTo(b.mot.toLowerCase()));
  } catch (_) {
    return [];
  }
}

Future<void> ecrireLexique(String racine, List<EntreeLexique> mots) async {
  final f = _fichierLexique(racine);
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert({'mots': [for (final e in mots) e.versJson()]}), flush: true);
  await tmp.rename(f.path);
}

/// Un mot du dictionnaire personnel.
class MotPerso {
  MotPerso(this.mot, {this.definition = '', this.supprime = false, this.date = 0});
  final String mot;
  String definition;

  /// Mis à la corbeille : gardé (sans être accepté) pour que la suppression
  /// gagne aussi sur les autres appareils.
  bool supprime;

  /// Dernière modification, en millisecondes : la plus récente l'emporte entre appareils.
  int date;

  Map<String, dynamic> versJson() =>
      {'mot': mot, if (definition.isNotEmpty) 'definition': definition, if (supprime) 'supprime': true, 'date': date};

  static MotPerso? depuisJson(Object? j) {
    if (j is! Map || '${j['mot'] ?? ''}'.trim().isEmpty) return null;
    return MotPerso('${j['mot']}'.trim(),
        definition: '${j['definition'] ?? ''}', supprime: j['supprime'] == true, date: (j['date'] as num?)?.toInt() ?? 0);
  }
}

/// Fusionne les dictionnaires de plusieurs appareils : pour chaque mot, la décision
/// la plus récente l'emporte (à égalité, la dernière liste, celle de cet appareil).
Map<String, MotPerso> fusionnerMotsPerso(List<List<MotPerso>> listes) {
  final mots = <String, MotPerso>{};
  for (final liste in listes) {
    for (final m in liste) {
      final actuel = mots[m.mot];
      if (actuel == null || m.date >= actuel.date) mots[m.mot] = m;
    }
  }
  return mots;
}

/// Dictionnaire personnel, partagé par tous les appareils.
///
/// Il est rangé dans le dossier des romans (`_dictionnaire/`), donc synchronisé
/// avec eux. Chaque appareil n'écrit que son propre fichier
/// (`_dictionnaire/<appareil>.json`) : deux appareils ne se disputent jamais le
/// même fichier. À la lecture, tous les fichiers sont fusionnés, mot par mot, et la
/// modification la plus récente l'emporte (ajout, définition ou mise à la corbeille).
class Orthographe {
  Orthographe._();
  static final Orthographe instance = Orthographe._();

  /// Fiche de chaque mot connu (y compris ceux mis à la corbeille), par mot.
  final Map<String, MotPerso> _mots = {};

  /// Ce que cet appareil a décidé lui-même (contenu de son fichier).
  final Map<String, MotPerso> _miens = {};
  Set<String> _extra = {};
  bool _charge = false;
  String? _appareilId;

  static const nomDossier = '_dictionnaire';

  /// Mots acceptés, triés.
  List<String> get motsPerso => [
        for (final m in _mots.values)
          if (!m.supprime) m.mot
      ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  /// Fiches des mots acceptés, triées.
  List<MotPerso> get entrees => [
        for (final m in _mots.values)
          if (!m.supprime) MotPerso(m.mot, definition: m.definition, date: m.date)
      ]..sort((a, b) => a.mot.toLowerCase().compareTo(b.mot.toLowerCase()));

  Future<Directory> _dossier() async =>
      Directory('${(await dossierRomans()).path}${Platform.pathSeparator}$nomDossier');

  Future<File> _monFichier() async {
    _appareilId ??= (await Synchro.instance.appareil()).id;
    return File('${(await _dossier()).path}${Platform.pathSeparator}$_appareilId.json');
  }

  /// Ancien emplacement (avant 0.35) : un fichier texte propre à l'appareil.
  Future<File> _ancienFichier() async {
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
      base = '$maison${Platform.pathSeparator}.config${Platform.pathSeparator}atelier-roman';
    }
    return File('$base${Platform.pathSeparator}dictionnaire-personnel.txt');
  }

  static List<MotPerso> _lireFichier(File f) {
    try {
      final j = jsonDecode(f.readAsStringSync());
      return [
        for (final e in ((j is Map ? j['mots'] : j) as List? ?? const []))
          ?MotPerso.depuisJson(e),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Relit les fichiers de tous les appareils (après une synchronisation, par exemple).
  Future<void> recharger() async {
    _charge = false;
    await _charger();
    await _transmettre();
  }

  Future<void> _charger() async {
    if (_charge) return;
    _charge = true;
    try {
      final moi = await _monFichier();
      _miens
        ..clear()
        ..addEntries((await moi.exists() ? _lireFichier(moi) : const <MotPerso>[]).map((m) => MapEntry(m.mot, m)));
      // Reprise de l'ancien dictionnaire de cet appareil, une seule fois.
      final ancien = await _ancienFichier();
      if (await ancien.exists()) {
        for (final l in (await ancien.readAsLines()).map((l) => l.trim()).where((l) => l.isNotEmpty)) {
          _miens.putIfAbsent(l, () => MotPerso(l, date: DateTime.now().millisecondsSinceEpoch));
        }
        await _enregistrer();
        await ancien.rename('${ancien.path}.repris');
      }
      final dossier = await _dossier();
      final fichiers = await dossier.exists()
          ? dossier.listSync().whereType<File>().where((f) => f.path.endsWith('.json') && f.path != moi.path).toList()
          : <File>[];
      _mots
        ..clear()
        ..addAll(fusionnerMotsPerso([for (final f in fichiers) _lireFichier(f), _miens.values.toList()]));
    } catch (_) {}
  }

  Future<void> _enregistrer() async {
    try {
      final f = await _monFichier();
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      final liste = _miens.values.toList()..sort((a, b) => a.mot.toLowerCase().compareTo(b.mot.toLowerCase()));
      await tmp.writeAsString(
          const JsonEncoder.withIndent('  ').convert({'mots': [for (final m in liste) m.versJson()]}), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  /// Note une décision de cet appareil sur un mot (elle devient la plus récente).
  void _decider(String mot, {String? definition, required bool supprime}) {
    final avant = _mots[mot];
    final m = MotPerso(mot,
        definition: definition ?? avant?.definition ?? '', supprime: supprime, date: DateTime.now().millisecondsSinceEpoch);
    _mots[mot] = m;
    _miens[mot] = m;
  }

  Future<void> _transmettre() => rust.definirMotsPerso(mots: [...motsPerso, ..._extra]);

  /// Prépare le correcteur pour un roman : les noms de ses fiches (personnages,
  /// lieux…) et les mots de son lexique sont acceptés.
  Future<void> preparer(ProjetInfo projet) async {
    _charge = false; // un autre appareil a pu en ajouter depuis
    await _charger();
    final lexique = await lireLexique(projet.racine);
    _extra = {
      for (final t in projet.typesFiches)
        for (final f in t.fiches) ...f.nom.split(RegExp(r"[\s'’-]+")).where((m) => m.isNotEmpty),
      for (final e in lexique) ...e.mot.split(RegExp(r"[\s'’-]+")).where((m) => m.isNotEmpty),
    };
    await _transmettre();
  }

  Future<void> ajouter(String mot) async {
    await _charger();
    _decider(mot.trim(), supprime: false);
    await _enregistrer();
    await _transmettre();
  }

  Future<void> retirer(String mot) => modifier(corbeille: {mot});

  /// Enregistre en une fois les définitions changées, les mots ajoutés et ceux mis à la corbeille.
  Future<void> modifier({Map<String, String> definitions = const {}, Set<String> corbeille = const {}}) async {
    await _charger();
    definitions.forEach((mot, def) {
      if (mot.trim().isEmpty || corbeille.contains(mot)) return;
      final avant = _mots[mot.trim()];
      if (avant != null && !avant.supprime && avant.definition == def.trim()) return;
      _decider(mot.trim(), definition: def.trim(), supprime: false);
    });
    for (final mot in corbeille) {
      if (_mots.containsKey(mot)) _decider(mot, supprime: true);
    }
    await _enregistrer();
    await _transmettre();
  }

  Future<List<String>> lireMotsPerso() async {
    await _charger();
    return motsPerso;
  }

  Future<List<MotPerso>> lireEntrees() async {
    await _charger();
    return entrees;
  }
}

/// Calcule le Delta (opérations « retain ») qui fait passer le marquage actuel du
/// document [ops] au marquage voulu : [plages] (début, longueur) pour les mots
/// inconnus, [grammaire] pour les fautes de grammaire (l'orthographe l'emporte
/// quand les deux se recouvrent). Renvoie une liste vide s'il n'y a rien à changer.
List<Map<String, dynamic>> calculerMarquage(
  List<dynamic> ops,
  List<(int, int)> plages, [
  List<(int, int)> grammaire = const [],
  List<(int, int)> recherche = const [],
  (int, int)? rechercheCourante,
  List<(int, int)> repetitions = const [],
  List<(int, int)> tics = const [],
  List<(int, int, int)> commentaires = const [],
]) {
  // Marquage actuel, caractère par caractère, et caractères marquables (texte).
  final actuel = <String?>[];
  final texte = <bool>[];
  for (final op in ops) {
    final insert = (op as Map)['insert'];
    final couleur = (op['attributes'] as Map?)?['color'];
    if (insert is String) {
      for (var i = 0; i < insert.length; i++) {
        actuel.add(estMarque(couleur) ? couleur as String : null);
        texte.add(insert[i] != '\n');
      }
    } else {
      actuel.add(null);
      texte.add(false);
    }
  }
  final voulu = List<String?>.filled(actuel.length, null);
  // Passages commentés, chacun de sa couleur (debut, longueur, 0xRRVVBB).
  for (final (debut, longueur, rvb) in commentaires) {
    final marque = marqueCommentaire(rvb);
    for (var i = debut; i < debut + longueur && i < voulu.length; i++) {
      if (texte[i]) voulu[i] = marque;
    }
  }
  // Les derniers posés l'emportent : la recherche passe devant les fautes.
  for (final (couleur, liste) in [
    (couleurRepetition, repetitions),
    (couleurTic, tics),
    (couleurGrammaire, grammaire),
    (couleurFaute, plages),
    (couleurRecherche, recherche),
    if (rechercheCourante != null) (couleurRechercheCourante, [rechercheCourante]),
  ]) {
    for (final (debut, longueur) in liste) {
      for (var i = debut; i < debut + longueur && i < voulu.length; i++) {
        if (texte[i]) voulu[i] = couleur;
      }
    }
  }
  final sortie = <Map<String, dynamic>>[];
  var i = 0;
  var aRetenir = 0;
  while (i < actuel.length) {
    if (actuel[i] == voulu[i]) {
      aRetenir++;
      i++;
      continue;
    }
    if (aRetenir > 0) sortie.add({'retain': aRetenir});
    aRetenir = 0;
    final ajout = voulu[i];
    var n = 0;
    while (i < actuel.length && actuel[i] != voulu[i] && voulu[i] == ajout) {
      n++;
      i++;
    }
    sortie.add({
      'retain': n,
      'attributes': {'color': ajout},
    });
  }
  return sortie;
}
