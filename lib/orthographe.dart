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

/// Valeur réservée qui surligne les passages commentés (commentaires de révision).
const String couleurCommentaire = '#fe0006';

bool estMarque(Object? couleur) =>
    couleur == couleurFaute ||
    couleur == couleurGrammaire ||
    couleur == couleurRecherche ||
    couleur == couleurRechercheCourante ||
    couleur == couleurRepetition ||
    couleur == couleurTic ||
    couleur == couleurCommentaire;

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

class Orthographe {
  Orthographe._();
  static final Orthographe instance = Orthographe._();

  final Set<String> _perso = {};
  Set<String> _extra = {};
  bool _charge = false;
  File? _fichier;

  /// Mots du dictionnaire personnel, triés.
  List<String> get motsPerso => _perso.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  Future<File> _fichierPerso() async {
    if (_fichier != null) return _fichier!;
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
      base = '$maison${Platform.pathSeparator}.config${Platform.pathSeparator}atelier-roman';
    }
    return _fichier = File('$base${Platform.pathSeparator}dictionnaire-personnel.txt');
  }

  Future<void> _charger() async {
    if (_charge) return;
    _charge = true;
    try {
      final f = await _fichierPerso();
      if (await f.exists()) {
        _perso.addAll((await f.readAsLines()).map((l) => l.trim()).where((l) => l.isNotEmpty));
      }
    } catch (_) {}
  }

  Future<void> _enregistrer() async {
    try {
      final f = await _fichierPerso();
      await f.parent.create(recursive: true);
      await f.writeAsString('${motsPerso.join('\n')}\n', flush: true);
    } catch (_) {}
  }

  Future<void> _transmettre() => rust.definirMotsPerso(mots: [..._perso, ..._extra]);

  /// Prépare le correcteur pour un roman : les noms de ses fiches (personnages,
  /// lieux…) et les mots de son lexique sont acceptés.
  Future<void> preparer(ProjetInfo projet) async {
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
    _perso.add(mot);
    await _enregistrer();
    await _transmettre();
  }

  Future<void> retirer(String mot) async {
    await _charger();
    _perso.remove(mot);
    await _enregistrer();
    await _transmettre();
  }

  Future<List<String>> lireMotsPerso() async {
    await _charger();
    return motsPerso;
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
  List<(int, int)> commentaires = const [],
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
  // Les derniers posés l'emportent : la recherche passe devant les fautes.
  for (final (couleur, liste) in [
    (couleurCommentaire, commentaires),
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
