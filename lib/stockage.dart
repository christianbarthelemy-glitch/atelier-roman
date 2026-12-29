// Emplacement des romans et installation du roman d'exemple.
import 'dart:io';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'reglages.dart';
import 'scenes.dart';
import 'types_relations.dart';
import 'src/rust/api/projet.dart';

const _prefixeExemple = 'exemples/le-port-des-brumes/';

/// Dossier où l'application range les romans : celui choisi dans les réglages, sinon
/// ~/Documents/Romans sous Linux et Windows, dossier privé de l'application sous Android.
/// Sur iPad, toujours Documents/Romans, visible dans l'app Fichiers : le chemin complet
/// change à chaque mise à jour, un dossier retenu dans les réglages ne serait plus valable.
Future<Directory> dossierRomans() async {
  final choisi = Platform.isIOS ? null : Reglages.instance.dossierRomans;
  if (choisi != null && choisi.isNotEmpty) {
    final d = Directory(choisi);
    if (!await d.exists()) await d.create(recursive: true);
    dernierDossierRomans = d.path;
    return d;
  }
  final d = await dossierRomansParDefaut();
  dernierDossierRomans = d.path;
  return d;
}

/// Dernier dossier des romans trouvé par [dossierRomans] (pour un accès sans attente).
String? dernierDossierRomans;

/// Chemin à montrer à l'utilisateur. Sur iPad, l'endroit où le trouver dans l'app
/// Fichiers ; ailleurs, le chemin lui-même.
String cheminLisible(String chemin) {
  final romans = dernierDossierRomans;
  if (!Platform.isIOS || romans == null) return chemin;
  final documents = Directory(romans).parent.path;
  if (!chemin.startsWith('$documents/')) return chemin;
  return 'Fichiers › Sur mon iPad › Graphiarium${chemin.substring(documents.length).replaceAll('/', ' › ')}';
}

Future<Directory> dossierRomansParDefaut() async {
  final sep = Platform.pathSeparator;
  final candidats = <String>[];
  String? documents;
  try {
    documents = (await getApplicationDocumentsDirectory()).path;
  } catch (_) {
    // Certains Linux n'ont pas de dossier « Documents » déclaré (xdg-user-dirs absent).
  }
  final maison = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (Platform.isWindows && maison != null) {
    // Windows peut rediriger « Documents » vers OneDrive (parfois vers un dossier
    // OneDrive qui n'existe pas) : les romans restent sur le PC, hors OneDrive.
    final local = '$maison${sep}Documents';
    // Des romans déjà rangés sous OneDrive y restent.
    final dejaSurOneDrive = documents != null && await Directory('$documents${sep}Romans').exists();
    if (documents == null || (documents.toLowerCase().contains('${sep}onedrive') && !dejaSurOneDrive)) {
      candidats.add(local);
    }
  }
  if (documents != null) candidats.add(documents);
  if (maison != null) candidats.addAll(['$maison${sep}Documents', maison]);
  Object? derniere;
  for (final base in candidats) {
    final d = Directory('$base${sep}Romans');
    try {
      if (!await d.exists()) await d.create(recursive: true);
      return d;
    } catch (e) {
      derniere = e;
    }
  }
  final secours = Directory('${(await getApplicationSupportDirectory()).path}${sep}Romans');
  try {
    if (!await secours.exists()) await secours.create(recursive: true);
  } catch (_) {
    throw derniere ?? FileSystemException('Dossier des romans introuvable');
  }
  return secours;
}

/// Copie « Le Port des Brumes », livré avec l'application, dans le dossier des romans.
/// S'il y est déjà (peut-être retravaillé, ou reçu par la synchronisation), il est
/// rendu tel quel : jamais écrasé par la version d'origine.
Future<String> installerExemple() async {
  final cible = Directory('${(await dossierRomans()).path}${Platform.pathSeparator}Le Port des Brumes');
  if (await File('${cible.path}${Platform.pathSeparator}projet.json').exists()) return cible.path;
  final manifeste = await AssetManifest.loadFromAssetBundle(rootBundle);
  for (final asset in manifeste.listAssets().where((a) => a.startsWith(_prefixeExemple))) {
    final relatif = asset.substring(_prefixeExemple.length);
    final fichier = File('${cible.path}/$relatif');
    await fichier.parent.create(recursive: true);
    final donnees = await rootBundle.load(asset);
    await fichier.writeAsBytes(donnees.buffer.asUint8List(), flush: true);
  }
  return cible.path;
}

/// Nom de dossier sûr à partir d'un titre.
String nomDeDossier(String titre) {
  final t = titre.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
  return t.isEmpty ? 'Mon roman' : t;
}

// ------------------------------------------------------------ modèles de fiches

/// Nom du dossier des modèles de l'application, rangé avec les romans
/// (il suit donc les romans dans le cloud).
const nomDossierModeles = '_modeles';

/// Dossier des modèles de fiches communs à tous les romans ; créé avec les modèles
/// de base (personnages, lieux) s'il est vide.
Future<String> dossierModelesAppli() async {
  final d = '${(await dossierRomans()).path}${Platform.pathSeparator}$nomDossierModeles';
  await initialiserModeles(dossier: d);
  await assurerModeleScene(d);
  return d;
}

/// Dossier des modèles propres à un roman.
String dossierModelesRoman(String racine) => '$racine${Platform.pathSeparator}modeles';

Future<ProjetInfo> ouvrirRoman(String racine) async =>
    ouvrirProjet(dossier: racine, modelesAppli: await dossierModelesAppli());

Future<ProjetInfo> creerRoman(String racine, String titre) async {
  final modeles = await dossierModelesAppli();
  await creerProjet(dossier: racine, titre: titre, modelesAppli: modeles);
  // Le roman garde sa propre copie des réglages par défaut (modèles de fiches,
  // types de relations, découpage) : les changer plus tard dans l'application
  // n'affecte pas les romans déjà commencés.
  await copierModelesDansRoman(modeles, racine);
  final niveaux = Reglages.instance.niveaux;
  await definirNiveaux(racine: racine, propres: niveaux, avant: const [], apres: regroupements(niveaux));
  return ouvrirRoman(racine);
}

/// Copie les modèles de fiches (`*.schema.json`) et les types de relations de
/// l'application dans le dossier `modeles/` du roman (sans rien écraser).
Future<void> copierModelesDansRoman(String modelesAppli, String racine) async {
  final source = Directory(modelesAppli);
  if (!await source.exists()) return;
  final cible = Directory('$racine${Platform.pathSeparator}modeles');
  await cible.create(recursive: true);
  await for (final e in source.list()) {
    if (e is! File) continue;
    final nom = e.uri.pathSegments.last;
    if (!nom.endsWith('.schema.json') && nom != 'relations.json') continue;
    final f = File('${cible.path}${Platform.pathSeparator}$nom');
    if (!await f.exists()) await e.copy(f.path);
  }
  // Types de relations : ceux de l'application, ou ceux par défaut s'ils n'ont jamais été modifiés.
  if (await lireTypesRelations(cible.path) == null) {
    await ecrireTypesRelations(cible.path, await lireTypesRelations(modelesAppli) ?? typesRelationsParDefaut());
  }
}

/// Modèles (identifiant → JSON) d'un dossier.
Future<Map<String, Map<String, dynamic>>> lireModeles(String dossier) async {
  final sortie = <String, Map<String, dynamic>>{};
  final d = Directory(dossier);
  if (!await d.exists()) return sortie;
  final fichiers = await d.list().where((e) => e is File && e.path.endsWith('.schema.json')).cast<File>().toList();
  fichiers.sort((a, b) => a.path.compareTo(b.path));
  for (final f in fichiers) {
    final nom = f.uri.pathSegments.last;
    try {
      sortie[nom.substring(0, nom.length - '.schema.json'.length)] = (jsonDecode(await f.readAsString()) as Map)
          .cast<String, dynamic>();
    } catch (_) {
      // Un modèle illisible est ignoré ici ; l'ouverture du roman le signalera.
    }
  }
  return sortie;
}

Future<void> ecrireModele(String dossier, String id, Map<String, dynamic> json) async {
  await Directory(dossier).create(recursive: true);
  final f = File('$dossier${Platform.pathSeparator}$id.schema.json');
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString('${const JsonEncoder.withIndent('  ').convert(json)}\n', flush: true);
  await tmp.rename(f.path);
}

Future<void> supprimerModele(String dossier, String id) async {
  final f = File('$dossier${Platform.pathSeparator}$id.schema.json');
  if (await f.exists()) await f.delete();
}

/// Identifiant de fichier sûr (minuscules, sans accents) à partir d'un nom.
String identifiant(String nom) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'ç': 'c',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ÿ': 'y',
    'œ': 'oe',
    'æ': 'ae',
  };
  final b = StringBuffer();
  for (final c in nom.toLowerCase().split('')) {
    final r = accents[c] ?? c;
    b.write(RegExp(r'^[a-z0-9]+$').hasMatch(r) ? r : '-');
  }
  final id = b.toString().replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  return id.isEmpty ? 'sans-nom' : id;
}
