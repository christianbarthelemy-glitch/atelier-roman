// Emplacement des romans et installation du roman d'exemple.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _prefixeExemple = 'exemples/le-port-des-brumes/';

/// Dossier où l'application range les romans :
/// ~/Documents/Romans sous Linux et Windows, dossier privé de l'application sous Android.
Future<Directory> dossierRomans() async {
  String base;
  try {
    base = (await getApplicationDocumentsDirectory()).path;
  } catch (_) {
    // Certains Linux n'ont pas de dossier « Documents » déclaré (xdg-user-dirs absent).
    final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
    base = '$maison${Platform.pathSeparator}Documents';
  }
  final d = Directory('$base${Platform.pathSeparator}Romans');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Copie « Le Port des Brumes », livré avec l'application, dans le dossier des romans.
Future<String> installerExemple() async {
  final cible = Directory('${(await dossierRomans()).path}${Platform.pathSeparator}Le Port des Brumes');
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
