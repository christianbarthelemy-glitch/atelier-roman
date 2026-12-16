// Conflits de synchronisation.
//
// Quand un fichier a été modifié des deux côtés (cet appareil et le cloud), la
// synchronisation garde les deux versions : la plus récente sous le nom d'origine,
// l'autre à côté sous le nom « … (conflit 2026-12-15 19h39).md ». Ce fichier
// retrouve ces copies et permet de choisir la version à garder. La version
// écartée n'est pas effacée : elle est rangée dans le dossier de l'application
// (versions-ecartees), hors du dossier des romans, donc hors synchronisation.
import 'dart:io';

import 'romans.dart';
import 'stockage.dart';

final _sep = Platform.pathSeparator;
final _marque = RegExp(r' \(conflit \d{4}-\d{2}-\d{2} \d{2}h\d{2}[^)]*\)');

/// Vrai si le chemin est une copie créée par un conflit de synchronisation.
bool estCopieConflit(String chemin) => _marque.hasMatch(nomDe(chemin));

/// Chemin du fichier d'origine d'une copie de conflit.
String originalDe(String copie) {
  final i = copie.length - nomDe(copie).length;
  return copie.substring(0, i) + nomDe(copie).replaceFirst(_marque, '');
}

/// Date indiquée dans le nom de la copie (« 2026-12-15 19h39 »).
String dateDuConflit(String copie) {
  final m = RegExp(r'\(conflit (\d{4}-\d{2}-\d{2} \d{2}h\d{2})').firstMatch(nomDe(copie));
  return m?.group(1) ?? '';
}

class Conflit {
  Conflit({required this.copie, required this.original, required this.relatif});

  /// Chemins complets.
  final String copie;
  final String original;

  /// Chemin de la copie, relatif au dossier des romans (pour l'affichage).
  final String relatif;

  bool get originalExiste => File(original).existsSync();
  String get date => dateDuConflit(copie);
}

/// Toutes les copies de conflit sous `dossier` (par défaut : le dossier des romans).
Future<List<Conflit>> listerConflits([String? dossier]) async {
  final racine = dossier ?? (await dossierRomans()).path;
  final sortie = <Conflit>[];
  Future<void> parcourir(Directory d) async {
    if (!await d.exists()) return;
    await for (final e in d.list(followLinks: false)) {
      final nom = nomDe(e.path);
      if (e is Directory) {
        if (!nom.startsWith('.')) await parcourir(e);
      } else if (e is File && estCopieConflit(e.path)) {
        sortie.add(
          Conflit(
            copie: e.path,
            original: originalDe(e.path),
            relatif: e.path.substring(racine.length).replaceFirst(RegExp(r'^[\\/]'), ''),
          ),
        );
      }
    }
  }

  await parcourir(Directory(racine));
  sortie.sort((a, b) => a.relatif.compareTo(b.relatif));
  return sortie;
}

Future<Directory> dossierVersionsEcartees() async => Directory('${await dossierApplication()}${_sep}versions-ecartees');

/// Range un fichier écarté dans le dossier de l'application, sans l'effacer.
Future<void> _ecarter(String chemin, String relatif) async {
  final t = DateTime.now();
  final date = '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  final cible = File('${(await dossierVersionsEcartees()).path}$_sep$date$_sep$relatif');
  await cible.parent.create(recursive: true);
  var c = cible;
  var n = 2;
  while (await c.exists()) {
    c = File('${cible.path}.$n');
    n++;
  }
  try {
    await File(chemin).rename(c.path);
  } on FileSystemException {
    await File(chemin).copy(c.path);
    await File(chemin).delete();
  }
}

/// Garde la version d'origine : la copie de conflit est écartée.
Future<void> garderOriginal(Conflit c) => _ecarter(c.copie, c.relatif);

/// Garde la copie : elle remplace l'original (écarté), et reprend son nom.
Future<void> garderCopie(Conflit c) async {
  if (c.originalExiste) {
    final relOriginal = originalDe(c.relatif);
    await _ecarter(c.original, relOriginal);
  }
  try {
    await File(c.copie).rename(c.original);
  } on FileSystemException {
    await File(c.copie).copy(c.original);
    await File(c.copie).delete();
  }
}

/// Lignes de `a` absentes de `b` (comparaison simple, ligne à ligne), pour
/// mettre en évidence ce qui diffère entre deux versions.
Set<int> lignesDifferentes(List<String> a, List<String> b) {
  // Plus longue sous-suite commune (programmation dynamique, textes courts).
  final n = a.length, m = b.length;
  if (n * m > 4000000) {
    final dansB = b.toSet();
    return {
      for (var i = 0; i < n; i++)
        if (!dansB.contains(a[i])) i,
    };
  }
  final t = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      t[i][j] = a[i] == b[j] ? t[i + 1][j + 1] + 1 : (t[i + 1][j] >= t[i][j + 1] ? t[i + 1][j] : t[i][j + 1]);
    }
  }
  final communes = <int>{};
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      communes.add(i);
      i++;
      j++;
    } else if (t[i + 1][j] >= t[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return {
    for (var k = 0; k < n; k++)
      if (!communes.contains(k)) k,
  };
}
