// Types de relations entre fiches (« parent de », « habite à »…), avec leur inverse
// (« enfant de », « lieu de vie de ») qui s'affiche dans l'autre fiche.
//
// Comme les modèles de fiches, la liste existe à deux niveaux :
//  - celle de l'application : <dossier des romans>/_modeles/relations.json ;
//  - celle d'un roman (facultative) : <roman>/modeles/relations.json, qui remplace
//    entièrement celle de l'application pour ce roman.
import 'dart:convert';
import 'dart:io';

import 'stockage.dart';

class TypeRelation {
  TypeRelation(this.nom, [this.inverse = '']);
  String nom;

  /// Nature vue depuis l'autre fiche ; vide si on ne la connaît pas.
  String inverse;

  Map<String, dynamic> versJson() => {'nom': nom, if (inverse.trim().isNotEmpty) 'inverse': inverse};

  static TypeRelation depuisJson(Map<String, dynamic> j) => TypeRelation('${j['nom'] ?? ''}', '${j['inverse'] ?? ''}');
}

List<TypeRelation> typesRelationsParDefaut() => [
      TypeRelation('parent de', 'enfant de'),
      TypeRelation('enfant de', 'parent de'),
      TypeRelation('père de', 'enfant de'),
      TypeRelation('mère de', 'enfant de'),
      TypeRelation('frère ou sœur de', 'frère ou sœur de'),
      TypeRelation('conjoint de', 'conjoint de'),
      TypeRelation('amoureux de', 'aimé de'),
      TypeRelation('ami de', 'ami de'),
      TypeRelation('ennemi de', 'ennemi de'),
      TypeRelation('rival de', 'rival de'),
      TypeRelation('collègue de', 'collègue de'),
      TypeRelation('employé de', 'employeur de'),
      TypeRelation('mentor de', 'élève de'),
      TypeRelation('habite à', 'lieu de vie de'),
      TypeRelation('travaille à', 'lieu de travail de'),
      TypeRelation('né à', 'lieu de naissance de'),
      TypeRelation('possède', 'appartient à'),
      TypeRelation('se trouve à', 'contient'),
    ];

const nomFichierRelations = 'relations.json';

String _chemin(String dossier) => '$dossier${Platform.pathSeparator}$nomFichierRelations';

/// Liste d'un dossier de modèles, ou null s'il n'en a pas.
Future<List<TypeRelation>?> lireTypesRelations(String dossier) async {
  final f = File(_chemin(dossier));
  if (!await f.exists()) return null;
  try {
    final j = jsonDecode(await f.readAsString());
    final liste = j is Map ? j['types'] : j;
    return [
      for (final e in (liste as List? ?? const []))
        if (e is Map) TypeRelation.depuisJson(e.cast<String, dynamic>()),
    ].where((t) => t.nom.trim().isNotEmpty).toList();
  } catch (_) {
    return null;
  }
}

Future<void> ecrireTypesRelations(String dossier, List<TypeRelation> types) async {
  await Directory(dossier).create(recursive: true);
  final f = File(_chemin(dossier));
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(
    const JsonEncoder.withIndent('  ').convert({'types': [for (final t in types) t.versJson()]}),
    flush: true,
  );
  await tmp.rename(f.path);
}

Future<void> supprimerTypesRelations(String dossier) async {
  final f = File(_chemin(dossier));
  if (await f.exists()) await f.delete();
}

/// Types de relations en vigueur pour un roman (ou pour l'application si [racine] est null).
Future<List<TypeRelation>> typesRelations([String? racine]) async {
  if (racine != null) {
    final propres = await lireTypesRelations(dossierModelesRoman(racine));
    if (propres != null) return propres;
  }
  return await lireTypesRelations(await dossierModelesAppli()) ?? typesRelationsParDefaut();
}

/// Inverse d'une nature de relation (null si inconnu).
String? inverseDe(String nature, List<TypeRelation> types) {
  final n = nature.trim().toLowerCase();
  for (final t in types) {
    if (t.nom.trim().toLowerCase() == n && t.inverse.trim().isNotEmpty) return t.inverse.trim();
  }
  return null;
}
