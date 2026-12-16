// Analyses du manuscrit conservées : historique daté (dossier analyse/historique
// du roman), remarques à traiter, export en Markdown, et liens vers le texte.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'analyse_style.dart';
import 'reglages.dart';
import 'src/rust/api/projet.dart';

/// Une remarque d'une analyse, avec le passage concerné et son état.
class Remarque {
  Remarque({required this.categorie, required this.texte, this.citation = '', this.scene, this.titreScene = '', this.traitee = false});

  factory Remarque.depuisConstat(Constat c) => Remarque(
        categorie: c.categorie,
        texte: c.message,
        citation: c.passage?.extrait ?? '',
        scene: c.passage?.scene,
        titreScene: c.passage?.titre ?? '',
      );

  factory Remarque.depuisJson(Map<String, dynamic> j) => Remarque(
        categorie: '${j['categorie'] ?? ''}',
        texte: '${j['texte'] ?? ''}',
        citation: '${j['citation'] ?? ''}',
        scene: j['scene'] as String?,
        titreScene: '${j['titreScene'] ?? ''}',
        traitee: j['traitee'] == true,
      );

  final String categorie;
  final String texte;

  /// Extrait exact du texte, pour retrouver le passage.
  final String citation;

  /// Scène où se trouve le passage (chemin dans le roman), si on l'a retrouvée.
  final String? scene;
  final String titreScene;
  bool traitee;

  Map<String, dynamic> versJson() => {
        'categorie': categorie,
        'texte': texte,
        if (citation.isNotEmpty) 'citation': citation,
        if (scene != null) 'scene': scene,
        if (titreScene.isNotEmpty) 'titreScene': titreScene,
        if (traitee) 'traitee': true,
      };
}

/// Une analyse (du style ou par l'IA), éventuellement conservée dans l'historique.
class Analyse {
  Analyse({
    required this.genre,
    required this.titre,
    required this.portee,
    required this.date,
    this.modele,
    this.resume = const {},
    this.texte = '',
    required this.remarques,
    this.fichier,
  });

  factory Analyse.depuisJson(Map<String, dynamic> j, {String? fichier}) => Analyse(
        genre: '${j['genre'] ?? 'ia'}',
        titre: '${j['titre'] ?? ''}',
        portee: '${j['portee'] ?? ''}',
        date: DateTime.tryParse('${j['date']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
        modele: j['modele'] as String?,
        resume: {for (final e in ((j['resume'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt()},
        texte: '${j['texte'] ?? ''}',
        remarques: [for (final r in (j['remarques'] as List? ?? const [])) Remarque.depuisJson((r as Map).cast<String, dynamic>())],
        fichier: fichier,
      );

  /// « style » (sans IA) ou « ia ».
  final String genre;

  /// Intitulé de l'analyse (« Rythme », « Style »…).
  final String titre;

  /// Ce qui a été analysé (« Chapitre 3. Le phare », « Tout le roman »).
  final String portee;
  final DateTime date;
  final String? modele;

  /// Nombre de remarques par catégorie (pour suivre la progression).
  final Map<String, int> resume;

  /// Réponse brute de l'IA, quand elle n'a pas pu être découpée en remarques.
  final String texte;
  final List<Remarque> remarques;

  /// Fichier de l'historique (null : analyse non conservée).
  String? fichier;

  Map<String, dynamic> versJson() => {
        'genre': genre,
        'titre': titre,
        'portee': portee,
        'date': date.toIso8601String(),
        if (modele != null) 'modele': modele,
        if (resume.isNotEmpty) 'resume': resume,
        if (texte.isNotEmpty) 'texte': texte,
        'remarques': [for (final r in remarques) r.versJson()],
      };

  /// L'analyse en Markdown, pour l'exporter ou la copier.
  String enMarkdown(String titreRoman) {
    final sb = StringBuffer('# $titre : $titreRoman\n\n');
    sb.write('*${dateLisible(date)} · $portee${modele == null ? '' : ' · $modele'}*\n\n');
    if (resume.isNotEmpty) {
      for (final e in resume.entries) {
        sb.write('- ${e.key} : ${e.value}\n');
      }
      sb.write('\n');
    }
    String? categorie;
    for (final r in remarques) {
      if (r.categorie.isNotEmpty && r.categorie != categorie) {
        categorie = r.categorie;
        sb.write('\n## $categorie\n\n');
      }
      sb.write('- ${r.traitee ? '[x] ' : '[ ] '}${r.texte}');
      if (r.citation.isNotEmpty) sb.write(' — « ${r.citation} »');
      if (r.titreScene.isNotEmpty) sb.write(' (${r.titreScene})');
      sb.write('\n');
    }
    if (remarques.isEmpty && texte.isNotEmpty) sb.write('$texte\n');
    return sb.toString();
  }
}

String _deux(int n) => n.toString().padLeft(2, '0');

String dateLisible(DateTime d) => '${_deux(d.day)}/${_deux(d.month)}/${d.year} à ${d.hour} h ${_deux(d.minute)}';

/// Historique des analyses d'un roman.
class Historique {
  Historique(this.racine);
  final String racine;

  Directory get dossier => Directory('$racine/analyse/historique');

  /// Ancien audit de cohérence de l'assistant IA (compté parmi les analyses).
  File get audit => File('$racine/analyse/audit-coherence.md');

  Future<List<Analyse>> lister() async {
    final liste = <Analyse>[];
    if (!await dossier.exists()) return liste;
    await for (final f in dossier.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        liste.add(Analyse.depuisJson((jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>(), fichier: f.path));
      } catch (_) {}
    }
    liste.sort((a, b) => b.date.compareTo(a.date));
    return liste;
  }

  /// Enregistre l'analyse (nouveau fichier daté, ou mise à jour du sien).
  Future<void> conserver(Analyse a) async {
    if (a.fichier == null) {
      await dossier.create(recursive: true);
      final d = a.date;
      final nom = '${d.year}-${_deux(d.month)}-${_deux(d.day)}_${_deux(d.hour)}-${_deux(d.minute)}-${_deux(d.second)}_'
          '${a.genre}-${_slug(a.titre)}';
      var chemin = '${dossier.path}/$nom.json';
      for (var i = 2; await File(chemin).exists(); i++) {
        chemin = '${dossier.path}/$nom-$i.json';
      }
      a.fichier = chemin;
    }
    await File(a.fichier!).writeAsString(const JsonEncoder.withIndent('  ').convert(a.versJson()), flush: true);
  }

  Future<void> oublier(Analyse a) async {
    final f = a.fichier;
    if (f == null) return;
    try {
      await File(f).delete();
    } catch (_) {}
    a.fichier = null;
  }

  /// Supprime toutes les analyses conservées (et l'audit de cohérence).
  Future<void> toutSupprimer() async {
    if (await dossier.exists()) await dossier.delete(recursive: true);
    if (await audit.exists()) await audit.delete();
  }
}

String _slug(String s) {
  const accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c'};
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final r = accents[c] ?? c;
    b.write(RegExp(r'[a-z0-9]').hasMatch(r) ? r : '-');
  }
  return b.toString().replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-|-$'), '');
}

// ------------------------------------------------------------------ retrouver un passage

String _normaliser(String s) => s.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r'\s+'), ' ').trim();

/// Scène qui contient une citation (texte lu de chaque scène), ou null.
/// Si la citation exacte est introuvable, essaie avec ses premiers mots.
({String chemin, String titre, String extrait})? retrouverCitation(String citation, List<SceneAAnalyser> scenes) {
  final c = _normaliser(citation.replaceAll(RegExp(r'^[«"“\s]+|[»"”\s.…]+$'), ''));
  if (c.length < 4) return null;
  final textes = [for (final s in scenes) paragraphesDe(s.markdown).map((p) => p.texte).join('\n')];
  final normaux = [for (final t in textes) _normaliser(t)];
  final essais = <String>[c];
  final mots = c.split(' ');
  if (mots.length > 5) essais.add(mots.take(5).join(' '));
  if (mots.length > 3) essais.add(mots.take(3).join(' '));
  for (final e in essais) {
    for (final (i, t) in normaux.indexed) {
      final pos = t.indexOf(e);
      if (pos < 0) continue;
      // Extrait exact (tel qu'il est écrit) pour la recherche dans l'éditeur.
      final exact = _extraitExact(textes[i], e);
      return (chemin: scenes[i].chemin, titre: scenes[i].titre, extrait: exact ?? citation);
    }
  }
  return null;
}

String? _extraitExact(String texte, String cherche) {
  final motif = RegExp(
    cherche.split(' ').map((m) => RegExp.escape(m).replaceAll("'", "['’]")).join(r'\s+'),
    caseSensitive: false,
    unicode: true,
  );
  return motif.firstMatch(texte)?[0];
}

// ------------------------------------------------------------------ aller au passage

/// Passage à montrer à l'ouverture d'une scène (l'éditeur le cherche et le sélectionne).
class PassageDemande {
  PassageDemande._();
  static final PassageDemande instance = PassageDemande._();

  String? scene;
  String? texte;

  void demander(String scene, String texte) {
    this.scene = scene;
    this.texte = texte;
  }

  /// Le texte demandé pour cette scène (une seule fois).
  String? prendre(String chemin) {
    if (scene != chemin) return null;
    final t = texte;
    scene = null;
    texte = null;
    return t;
  }
}

// ------------------------------------------------------------------ surlignage dans l'éditeur

/// Analyse du style « active » : tant qu'elle l'est, l'éditeur surligne les
/// répétitions et les tics personnels.
class AnalyseActive extends ChangeNotifier {
  AnalyseActive._();
  static final AnalyseActive instance = AnalyseActive._();

  bool _active = false;
  bool get active => _active;

  set active(bool v) {
    if (v == _active) return;
    _active = v;
    notifyListeners();
  }
}

/// Paramètres de l'analyse du style, tirés des réglages.
ParametresStyle parametresStyle() {
  final r = Reglages.instance;
  return ParametresStyle(
    distance: r.distanceRepetitions,
    phraseLongue: r.phraseLongue,
    repliques: r.repliquesSansIncise,
    ticsPerso: r.ticsPerso,
  );
}

/// Les scènes d'un chapitre (ou de tout le roman), avec leur texte.
Future<List<SceneAAnalyser>> scenesAAnalyser(ProjetInfo projet, {int? chapitre}) async {
  final liste = <SceneAAnalyser>[];
  for (final (i, ch) in projet.chapitres.indexed) {
    if (chapitre != null && chapitre != i) continue;
    for (final sc in ch.scenes) {
      try {
        final d = await lireDocument(racine: projet.racine, chemin: sc.chemin);
        liste.add(SceneAAnalyser(sc.chemin, sc.titre, d.corps, chapitre: 'Chapitre ${i + 1}'));
      } catch (_) {}
    }
  }
  return liste;
}

/// Intitulé d'un chapitre (« Chapitre 3. Le phare »).
String intituleChapitre(ProjetInfo projet, int i) {
  final t = projet.chapitres[i].titre;
  return 'Chapitre ${i + 1}${t.isEmpty ? '' : '. $t'}';
}
