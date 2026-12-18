// Instantanés de scène : copies datées du texte d'une scène, à comparer et à restaurer.
//
// Rangés dans le roman (donc synchronisés) : `instantanes/<scène>/<date>.md`,
// où <scène> est le chemin de la scène avec « / » remplacé par « __ ». Chaque
// fichier a un en-tête `instantane: {date, note, auto}` et le texte de la scène.
import 'dart:convert';
import 'dart:io';

import 'markdown.dart';
import 'src/rust/api/projet.dart';

const nomDossierInstantanes = 'instantanes';

/// Instantanés automatiques gardés par scène (les plus anciens sont retirés ; les
/// instantanés pris à la main ne le sont jamais).
const maxInstantanesAuto = 30;

class Instantane {
  Instantane({required this.chemin, required this.date, required this.note, required this.auto, required this.corps});

  /// Chemin relatif au roman.
  final String chemin;
  final DateTime date;
  final String note;
  final bool auto;
  final String corps;
  int get mots => compterMots(corps);
}

String _dossierScene(String scene) =>
    '$nomDossierInstantanes/${scene.replaceAll(RegExp(r'\.md$'), '').replaceAll('/', '__')}';

String _horodatage(DateTime d) {
  String p(int n, [int l = 2]) => n.toString().padLeft(l, '0');
  return '${p(d.year, 4)}${p(d.month)}${p(d.day)}-${p(d.hour)}${p(d.minute)}${p(d.second)}';
}

Future<List<Instantane>> listerInstantanes(String racine, String scene) async {
  final rel = _dossierScene(scene);
  final d = Directory('$racine${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}');
  if (!await d.exists()) return [];
  final sortie = <Instantane>[];
  await for (final e in d.list()) {
    if (e is! File || !e.path.endsWith('.md')) continue;
    final chemin = '$rel/${e.uri.pathSegments.last}';
    try {
      final doc = await lireDocument(racine: racine, chemin: chemin);
      final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      final i = (meta['instantane'] as Map?)?.cast<String, dynamic>() ?? {};
      sortie.add(Instantane(
        chemin: chemin,
        date: DateTime.tryParse('${i['date'] ?? ''}') ?? await e.lastModified(),
        note: '${i['note'] ?? ''}',
        auto: i['auto'] == true,
        corps: doc.corps,
      ));
    } catch (_) {}
  }
  sortie.sort((a, b) => b.date.compareTo(a.date));
  return sortie;
}

/// Prend un instantané du texte `corps` de la scène. Rien n'est pris si le texte est
/// identique au dernier instantané (renvoie null).
Future<Instantane?> prendreInstantane(String racine, String scene, String corps, {String note = '', bool auto = false}) async {
  final existants = await listerInstantanes(racine, scene);
  if (existants.isNotEmpty && existants.first.corps.trim() == corps.trim()) return null;
  if (corps.trim().isEmpty) return null;
  final date = DateTime.now();
  var chemin = '${_dossierScene(scene)}/${_horodatage(date)}.md';
  for (var n = 2; existants.any((e) => e.chemin == chemin); n++) {
    chemin = '${_dossierScene(scene)}/${_horodatage(date)}-$n.md';
  }
  await ecrireDocument(
    racine: racine,
    chemin: chemin,
    metaJson: jsonEncode({
      'instantane': {'date': date.toIso8601String(), 'note': note, if (auto) 'auto': true, 'scene': scene},
    }),
    corps: corps,
  );
  // Ménage : seuls les instantanés automatiques en trop sont retirés.
  final autos = existants.where((e) => e.auto).toList();
  for (final vieux in autos.skip(maxInstantanesAuto - (auto ? 1 : 0))) {
    await supprimerInstantane(racine, vieux);
  }
  return Instantane(chemin: chemin, date: date, note: note, auto: auto, corps: corps);
}

Future<void> supprimerInstantane(String racine, Instantane i) async {
  final f = File('$racine${Platform.pathSeparator}${i.chemin.replaceAll('/', Platform.pathSeparator)}');
  if (await f.exists()) await f.delete();
}

/// Instantané automatique du texte actuel d'une scène (lu sur le disque), avant un
/// remplacement dans tout le manuscrit par exemple.
Future<void> instantaneAutoDuFichier(String racine, String scene, String note) async {
  try {
    final doc = await lireDocument(racine: racine, chemin: scene);
    await prendreInstantane(racine, scene, doc.corps, note: note, auto: true);
  } catch (_) {}
}
