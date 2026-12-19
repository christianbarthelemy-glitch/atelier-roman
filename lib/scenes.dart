// Statut et fiche de scène.
//
// - Statut : clé `statut` de l'en-tête de la scène (par défaut À écrire, Premier
//   jet, Révisé, Relu, Final ; la liste se règle pour tous les romans ou pour un
//   roman). L'ancienne valeur « Brouillon » vaut « Premier jet ».
// - Fiche de scène : champs définis comme ceux des fiches, dans le modèle
//   réservé `_scene.schema.json` (dossier `modeles/` du roman, sinon `_modeles`
//   de l'application, sinon le modèle par défaut ci-dessous). Les valeurs vont
//   dans l'en-tête de la scène. Les étiquettes libres sont dans `etiquettes`.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'modele.dart';
import 'reglages.dart';
import 'stockage.dart';

/// Identifiant du modèle des champs de scène (fichier `_scene.schema.json`).
const idModeleScene = '_scene';

/// Statut d'une scène : libellé et couleur. Les statuts se règlent pour tous les
/// romans (`<dossier des romans>/_statuts/statuts.json`, synchronisé) ou pour un
/// roman seul (`<roman>/statuts.json`, qui l'emporte s'il existe).
class StatutScene {
  const StatutScene(this.libelle, this.couleur, {this.anciens = const [], this.horsListe = false});

  final String libelle;
  final Color couleur;

  /// Anciens libellés (statut renommé, variantes d'écriture) : les scènes qui les
  /// portent encore ont ce statut.
  final List<String> anciens;

  /// Libellé d'une scène absent de la liste (statut retiré) : affiché en gris.
  final bool horsListe;

  /// Statuts en vigueur : ceux du roman ouvert, sinon ceux de l'application.
  static List<StatutScene> get values => Statuts.instance.liste;

  @override
  bool operator ==(Object other) => other is StatutScene && cleStatut(other.libelle) == cleStatut(libelle);

  @override
  int get hashCode => cleStatut(libelle).hashCode;

  StatutScene copie({String? libelle, Color? couleur, List<String>? anciens}) =>
      StatutScene(libelle ?? this.libelle, couleur ?? this.couleur, anciens: anciens ?? this.anciens);

  Map<String, dynamic> versJson() => {
        'libelle': libelle,
        'couleur': '#${(couleur.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
        if (anciens.isNotEmpty) 'anciens': anciens,
      };

  static StatutScene? depuisJson(Object? j) {
    if (j is! Map) return null;
    final libelle = '${j['libelle'] ?? ''}'.trim();
    if (libelle.isEmpty) return null;
    final c = int.tryParse('${j['couleur'] ?? ''}'.replaceFirst('#', ''), radix: 16);
    return StatutScene(
      libelle,
      Color(0xFF000000 | (c ?? 0x9E9E9E)),
      anciens: [for (final a in (j['anciens'] as List?) ?? const []) if ('$a'.trim().isNotEmpty) '$a'.trim()],
    );
  }

  /// Statut lu dans l'en-tête. Sans statut : le premier de la liste si la scène est
  /// vide, sinon le deuxième. Un libellé inconnu (statut retiré) est gardé tel quel, en gris.
  static StatutScene depuis(String? texte, {int mots = 0}) {
    final liste = values;
    final t = cleStatut(texte ?? '');
    if (t.isEmpty) return mots == 0 || liste.length < 2 ? liste.first : liste[1];
    for (final s in liste) {
      if (cleStatut(s.libelle) == t) return s;
    }
    for (final s in liste) {
      if (s.anciens.any((a) => cleStatut(a) == t)) return s;
    }
    return StatutScene(texte!.trim(), const Color(0xFF9E9E9E), horsListe: true);
  }
}

/// Clé de comparaison d'un libellé : minuscules, sans accents ni espaces superflues.
String cleStatut(String s) {
  const accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', 'œ': 'oe', 'æ': 'ae'};
  final b = StringBuffer();
  for (final c in s.trim().toLowerCase().split('')) {
    b.write(accents[c] ?? c);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Statuts proposés à l'origine.
const statutsParDefaut = [
  StatutScene('À écrire', Color(0xFF9E9E9E), anciens: ['À faire']),
  StatutScene('Premier jet', Color(0xFFEF8F00), anciens: ['Brouillon']),
  StatutScene('Révisé', Color(0xFF1E88E5), anciens: ['Révisée']),
  StatutScene('Relu', Color(0xFF8E24AA), anciens: ['Relue']),
  StatutScene('Final', Color(0xFF2E7D32), anciens: ['Finale', 'Terminé']),
];

/// Couleurs proposées pour les statuts.
const couleursStatuts = [
  Color(0xFF9E9E9E), Color(0xFF795548), Color(0xFFE53935), Color(0xFFEF8F00), Color(0xFFFDD835),
  Color(0xFF7CB342), Color(0xFF2E7D32), Color(0xFF00ACC1), Color(0xFF1E88E5), Color(0xFF3949AB),
  Color(0xFF8E24AA), Color(0xFFD81B60),
];

/// Niveau d'une liste de statuts : pour tous les romans, ou pour le roman ouvert.
enum NiveauStatuts { application, roman }

/// Listes de statuts (application et roman ouvert), lues dans leurs fichiers.
class Statuts extends ChangeNotifier {
  Statuts._();
  static final Statuts instance = Statuts._();

  static const nomDossier = '_statuts';
  static const nomFichier = 'statuts.json';

  /// Lecture mise en cache : (chemin, date du fichier, dernière vérification, liste).
  final _cache = <String, (DateTime?, DateTime, List<StatutScene>?)>{};

  String get _sep => Platform.pathSeparator;

  String? chemin(NiveauStatuts n) {
    if (n == NiveauStatuts.roman) {
      final r = Reglages.instance.racineRoman;
      return r == null ? null : '$r$_sep$nomFichier';
    }
    final romans = dernierDossierRomans;
    return romans == null ? null : '$romans$_sep$nomDossier$_sep$nomFichier';
  }

  /// Liste enregistrée à ce niveau (null : aucune).
  List<StatutScene>? lue(NiveauStatuts n) {
    final ch = chemin(n);
    if (ch == null) return null;
    final maintenant = DateTime.now();
    final connu = _cache[ch];
    // Le fichier n'est réexaminé qu'une fois par seconde au plus (appelé pour chaque scène affichée).
    if (connu != null && maintenant.difference(connu.$2).inMilliseconds < 1000) return connu.$3;
    final f = File(ch);
    DateTime? date;
    try {
      date = f.existsSync() ? f.lastModifiedSync() : null;
    } catch (_) {}
    if (connu != null && connu.$1 == date) {
      _cache[ch] = (date, maintenant, connu.$3);
      return connu.$3;
    }
    List<StatutScene>? liste;
    if (date != null) {
      try {
        final j = jsonDecode(f.readAsStringSync());
        final l = [for (final e in (j is Map ? j['statuts'] : j) as List? ?? const []) ?StatutScene.depuisJson(e)];
        if (l.isNotEmpty) liste = l;
      } catch (_) {}
    }
    _cache[ch] = (date, maintenant, liste);
    return liste;
  }

  /// Statuts de l'application (ceux par défaut s'ils n'ont jamais été modifiés).
  List<StatutScene> get application => lue(NiveauStatuts.application) ?? statutsParDefaut;

  /// Le roman ouvert a ses propres statuts.
  bool get romanPropre => lue(NiveauStatuts.roman) != null;

  /// Statuts en vigueur.
  List<StatutScene> get liste => lue(NiveauStatuts.roman) ?? application;

  /// Statuts d'un niveau, tels qu'on les modifie.
  List<StatutScene> de(NiveauStatuts n) => n == NiveauStatuts.roman ? liste : application;

  /// Enregistre une liste (null : retire le fichier ; l'application revient aux
  /// statuts par défaut, le roman à ceux de l'application).
  Future<void> enregistrer(NiveauStatuts n, List<StatutScene>? statuts) async {
    final ch = chemin(n) ?? (n == NiveauStatuts.application ? (await _cheminApplication()) : null);
    if (ch == null) return;
    final f = File(ch);
    try {
      if (statuts == null || statuts.isEmpty) {
        if (await f.exists()) await f.delete();
      } else {
        await f.parent.create(recursive: true);
        final tmp = File('$ch.tmp');
        await tmp.writeAsString(
            const JsonEncoder.withIndent('  ').convert({'statuts': [for (final s in statuts) s.versJson()]}),
            flush: true);
        await tmp.rename(ch);
      }
    } finally {
      _cache.remove(ch);
      notifyListeners();
    }
  }

  Future<String> _cheminApplication() async =>
      '${(await dossierRomans()).path}$_sep$nomDossier$_sep$nomFichier';
}

/// Modèle par défaut des champs de scène.
Map<String, dynamic> modeleSceneParDefaut() => {
      'title': 'Scènes',
      'titleSingular': 'Scène',
      'description': "Champs de la fiche de chaque scène (bouton « Fiche de scène » au-dessus du texte).",
      'type': 'object',
      'properties': {
        'pov': {
          'type': 'string',
          'title': 'Point de vue',
          'description': 'Le personnage par les yeux de qui la scène est racontée.',
          'format': 'fiche',
          'x-type-fiche': 'personnages',
        },
        'but': {'type': 'string', 'title': 'But', 'description': 'Ce que veut le personnage dans cette scène.', 'format': 'textarea'},
        'conflit': {'type': 'string', 'title': 'Conflit', 'description': "Ce qui s'y oppose.", 'format': 'textarea'},
        'issue': {
          'type': 'string',
          'title': 'Issue',
          'description': 'Comment la scène se termine : réussite, échec, rebondissement…',
          'format': 'textarea',
        },
        'jour': {'type': 'string', 'title': "Jour de l'histoire", 'description': 'Par exemple « Jour 3 » ou « Lundi ».'},
      },
      'x-ordre': ['pov', 'but', 'conflit', 'issue', 'jour'],
    };

/// Modèle des champs de scène d'un roman.
Future<Modele> modeleScene(String racine) async {
  final roman = await lireModeles(dossierModelesRoman(racine));
  if (roman[idModeleScene] case final m?) return Modele.depuisCarte(m);
  final appli = await lireModeles(await dossierModelesAppli());
  if (appli[idModeleScene] case final m?) return Modele.depuisCarte(m);
  return Modele.depuisCarte(modeleSceneParDefaut());
}

/// Crée le modèle de scène de l'application s'il n'existe pas encore, pour qu'il
/// apparaisse dans l'onglet « Modèles de fiches ».
Future<void> assurerModeleScene(String dossierModeles) async {
  final f = File('$dossierModeles${Platform.pathSeparator}$idModeleScene.schema.json');
  if (await f.exists()) return;
  try {
    await ecrireModele(dossierModeles, idModeleScene, modeleSceneParDefaut());
  } catch (_) {}
}

/// Étiquettes de l'en-tête d'une scène.
List<String> etiquettesDe(Map<String, dynamic> meta) =>
    [for (final e in (meta['etiquettes'] as List?) ?? const []) if ('$e'.trim().isNotEmpty) '$e'.trim()];
