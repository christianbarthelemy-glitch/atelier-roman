// Gestion des romans depuis l'écran d'accueil : renommer, dupliquer, déplacer,
// mettre à la corbeille (et restaurer).
//
// La corbeille est rangée dans le dossier de l'application, hors du dossier des
// romans : elle n'est donc pas synchronisée, et un roman supprimé ici disparaît
// aussi du cloud à la synchronisation suivante, tout en restant récupérable sur
// cet appareil.
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'reglages.dart';
import 'stockage.dart';

const _fichierProjet = 'projet.json';
final _sep = Platform.pathSeparator;

String nomDe(String chemin) => chemin.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).lastOrNull ?? '';
String parentDe(String chemin) => Directory(chemin).parent.path;

/// Dossier privé de l'application (réglages, comptes, corbeille).
Future<String> dossierApplication() async {
  try {
    return (await getApplicationSupportDirectory()).path;
  } catch (_) {
    final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
    return '$maison$_sep.config${_sep}atelier-roman';
  }
}

Future<Directory> dossierCorbeille() async => Directory('${await dossierApplication()}${_sep}corbeille');

/// Change le titre écrit dans projet.json (les autres informations sont gardées).
Future<void> _ecrireTitre(String racine, String titre) async {
  final f = File('$racine$_sep$_fichierProjet');
  final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
  j['titre'] = titre;
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(j), flush: true);
  await tmp.rename(f.path);
}

/// Premier chemin libre : « Titre », « Titre 2 », « Titre 3 »…
Future<String> _cheminLibre(String parent, String nom) async {
  var chemin = '$parent$_sep$nom';
  var n = 2;
  while (await FileSystemEntity.type(chemin) != FileSystemEntityType.notFound) {
    chemin = '$parent$_sep$nom $n';
    n++;
  }
  return chemin;
}

Future<void> _copier(Directory source, Directory cible) async {
  await cible.create(recursive: true);
  await for (final e in source.list(followLinks: false)) {
    final nom = nomDe(e.path);
    if (nom == '.cache') continue; // reconstruit à l'ouverture
    if (e is Directory) {
      await _copier(e, Directory('${cible.path}$_sep$nom'));
    } else if (e is File) {
      await e.copy('${cible.path}$_sep$nom');
    }
  }
}

/// Déplace un dossier ; si c'est vers un autre disque, copie puis supprime l'original.
Future<void> _deplacer(String source, String cible) async {
  try {
    await Directory(source).rename(cible);
  } on FileSystemException {
    await _copier(Directory(source), Directory(cible));
    await Directory(source).delete(recursive: true);
  }
}

/// Garde la liste des romans rangés hors du dossier des romans à jour.
Future<void> _memoriserAilleurs({String? retirer, String? ajouter}) async {
  final romans = (await dossierRomans()).path;
  await Reglages.instance.modifier((r) {
    final l = [...r.romansAilleurs]..remove(retirer);
    if (ajouter != null && parentDe(ajouter) != romans && !l.contains(ajouter)) l.add(ajouter);
    r.romansAilleurs = l;
  });
}

/// Retient un roman ouvert hors du dossier des romans, pour le retrouver sur l'accueil.
Future<void> retenirRoman(String racine) => _memoriserAilleurs(ajouter: racine);

Future<void> oublierRoman(String racine) => _memoriserAilleurs(retirer: racine);

/// Renomme un roman. Avec [dossierAussi], son dossier prend le nouveau titre.
/// Renvoie le nouveau chemin du roman.
Future<String> renommerRoman(String racine, String titre, {bool dossierAussi = true}) async {
  await _ecrireTitre(racine, titre.trim());
  if (!dossierAussi || nomDe(racine) == nomDeDossier(titre)) return racine;
  final cible = await _cheminLibre(parentDe(racine), nomDeDossier(titre));
  await _deplacer(racine, cible);
  if (Reglages.instance.romansAilleurs.contains(racine)) {
    await _memoriserAilleurs(retirer: racine, ajouter: cible);
  }
  return cible;
}

/// Copie complète d'un roman, à côté de l'original, sous le titre « … (copie) ».
Future<String> dupliquerRoman(String racine, String titre) async {
  final nouveauTitre = '$titre (copie)';
  final cible = await _cheminLibre(parentDe(racine), nomDeDossier(nouveauTitre));
  await _copier(Directory(racine), Directory(cible));
  // Pas d'état de synchronisation hérité : la copie est un nouveau roman.
  final etat = Directory('$cible$_sep.synchro');
  if (await etat.exists()) await etat.delete(recursive: true);
  await _ecrireTitre(cible, nouveauTitre);
  if (parentDe(racine) != (await dossierRomans()).path) await _memoriserAilleurs(ajouter: cible);
  return cible;
}

/// Déplace un roman dans [parent]. Renvoie son nouveau chemin.
Future<String> deplacerRoman(String racine, String parent) async {
  final cible = await _cheminLibre(parent, nomDe(racine));
  if (cible.startsWith('$racine$_sep')) {
    throw const FileSystemException('Impossible de déplacer un roman dans son propre dossier.');
  }
  await _deplacer(racine, cible);
  await _memoriserAilleurs(retirer: racine, ajouter: cible);
  return cible;
}

/// Un roman mis à la corbeille.
class RomanSupprime {
  const RomanSupprime({required this.dossier, required this.titre, required this.origine, required this.date});

  /// Dossier dans la corbeille (contient le roman et origine.txt).
  final String dossier;
  final String titre;

  /// Chemin du roman avant sa suppression.
  final String origine;
  final DateTime date;

  String get racine => '$dossier$_sep${nomDe(origine)}';
}

/// Met un roman à la corbeille de l'application.
Future<void> supprimerRoman(String racine) async {
  final corbeille = await dossierCorbeille();
  final date = DateTime.now();
  final id = date.toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
  final dossier = Directory('${corbeille.path}$_sep$id');
  await dossier.create(recursive: true);
  await File('${dossier.path}${_sep}origine.txt').writeAsString(racine);
  await _deplacer(racine, '${dossier.path}$_sep${nomDe(racine)}');
  await _memoriserAilleurs(retirer: racine);
}

Future<List<RomanSupprime>> listerCorbeille() async {
  final corbeille = await dossierCorbeille();
  if (!await corbeille.exists()) return [];
  final liste = <RomanSupprime>[];
  await for (final d in corbeille.list()) {
    if (d is! Directory) continue;
    try {
      final origine = (await File('${d.path}${_sep}origine.txt').readAsString()).trim();
      final racine = '${d.path}$_sep${nomDe(origine)}';
      var titre = nomDe(origine);
      try {
        final j = jsonDecode(await File('$racine$_sep$_fichierProjet').readAsString()) as Map;
        titre = (j['titre'] as String?) ?? titre;
      } catch (_) {}
      liste.add(RomanSupprime(dossier: d.path, titre: titre, origine: origine, date: (await d.stat()).modified));
    } catch (_) {}
  }
  liste.sort((a, b) => b.date.compareTo(a.date));
  return liste;
}

/// Remet un roman à sa place d'origine (ou à côté, si la place est prise). Renvoie son chemin.
Future<String> restaurerRoman(RomanSupprime r) async {
  final parent = parentDe(r.origine);
  await Directory(parent).create(recursive: true);
  final cible = await _cheminLibre(parent, nomDe(r.origine));
  await _deplacer(r.racine, cible);
  await Directory(r.dossier).delete(recursive: true);
  await _memoriserAilleurs(ajouter: cible);
  return cible;
}

Future<void> effacerDefinitivement(RomanSupprime r) => Directory(r.dossier).delete(recursive: true);

/// Retire du roman des images inutilisées : elles sont rangées dans le dossier de
/// l'application (`images-retirees/date/roman/`), hors synchronisation, au cas où.
/// Renvoie le dossier où elles sont rangées.
Future<String> retirerMedias(String racine, List<String> chemins) async {
  final t = DateTime.now();
  final date = '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  final cible = Directory('${await dossierApplication()}${_sep}images-retirees$_sep$date$_sep${nomDe(racine)}');
  await cible.create(recursive: true);
  for (final c in chemins) {
    final source = File('$racine$_sep${c.replaceAll('/', _sep)}');
    if (!await source.exists()) continue;
    var dest = '${cible.path}$_sep${nomDe(c)}';
    var n = 2;
    while (await File(dest).exists()) {
      dest = '${cible.path}$_sep$n-${nomDe(c)}';
      n++;
    }
    try {
      await source.rename(dest);
    } on FileSystemException {
      await source.copy(dest);
      await source.delete();
    }
  }
  return cible.path;
}

/// Retire un élément du manuscrit (scène, chapitre ou livre) : il est rangé dans le
/// dossier de l'application (`elements-supprimes/date/roman/…`), hors synchronisation.
Future<void> mettreDeCote(String racine, String chemin) async {
  final t = DateTime.now();
  final date = '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  final source = '$racine$_sep${chemin.replaceAll('/', _sep)}';
  var cible = '${await dossierApplication()}${_sep}elements-supprimes$_sep$date$_sep${nomDe(racine)}$_sep${chemin.replaceAll('/', _sep)}';
  var n = 2;
  while (await FileSystemEntity.type(cible) != FileSystemEntityType.notFound) {
    cible = '${cible.replaceFirst(RegExp(r' \(\d+\)$'), '')} ($n)';
    n++;
  }
  await Directory(parentDe(cible)).create(recursive: true);
  final type = await FileSystemEntity.type(source);
  if (type == FileSystemEntityType.directory) {
    await _deplacer(source, cible);
  } else {
    try {
      await File(source).rename(cible);
    } on FileSystemException {
      await File(source).copy(cible);
      await File(source).delete();
    }
  }
}
