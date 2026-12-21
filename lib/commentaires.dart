// Commentaires de révision en marge : une remarque attachée à un passage d'une scène
// (« à vérifier », « trop long »). Ils sont rangés dans l'en-tête de la scène
// (meta « commentaires »), jamais exportés, et se cochent une fois traités.
// Le passage est retrouvé par son texte (l'extrait), à la place la plus proche de
// celle où il a été commenté.
//
// Chaque commentaire a une couleur de surlignage, prise dans une palette réglable
// (« À revoir », « Idée »…) commune à tous les romans : <dossier des romans>/_commentaires/couleurs.json,
// synchronisée avec eux.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'stockage.dart';

/// Couleur des commentaires qui n'en ont pas (créés avant la 0.42.0) : l'orange d'origine.
const couleurCommentaireParDefaut = 0xFFB300;

class Commentaire {
  Commentaire({
    required this.id,
    required this.extrait,
    required this.texte,
    this.position = 0,
    this.fait = false,
    this.couleur,
    DateTime? date,
  }) : date = date ?? DateTime.now();
  final String id;
  String extrait;
  String texte;

  /// Couleur de surlignage (0xRRVVBB) ; null : [couleurCommentaireParDefaut].
  int? couleur;

  int get rvb => (couleur ?? couleurCommentaireParDefaut) & 0xFFFFFF;

  /// Position du passage dans le texte au moment du commentaire (pour choisir parmi
  /// plusieurs occurrences de l'extrait).
  int position;
  bool fait;
  final DateTime date;

  Map<String, dynamic> versJson() => {
        'id': id,
        'extrait': extrait,
        'texte': texte,
        'position': position,
        if (fait) 'fait': true,
        if (couleur != null) 'couleur': hexaCouleur(couleur!),
        'date': date.toIso8601String().substring(0, 16),
      };

  static Commentaire? depuisJson(Object? j) {
    if (j is! Map) return null;
    final extrait = '${j['extrait'] ?? ''}';
    if (extrait.isEmpty) return null;
    return Commentaire(
      id: '${j['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      extrait: extrait,
      texte: '${j['texte'] ?? ''}',
      position: (j['position'] as num?)?.toInt() ?? 0,
      fait: j['fait'] == true,
      couleur: lireCouleur(j['couleur']),
      date: DateTime.tryParse('${j['date'] ?? ''}'),
    );
  }
}

List<Commentaire> commentairesDe(Map<String, dynamic> meta) => [
      for (final j in (meta['commentaires'] as List? ?? const [])) ?Commentaire.depuisJson(j),
    ];

void poserCommentaires(Map<String, dynamic> meta, List<Commentaire> liste) {
  if (liste.isEmpty) {
    meta.remove('commentaires');
  } else {
    meta['commentaires'] = [for (final c in liste) c.versJson()];
  }
}

/// Place du passage commenté dans [texte] : l'occurrence de l'extrait la plus proche
/// de sa position d'origine, ou null s'il a disparu.
int? placeDuCommentaire(String texte, Commentaire c) {
  if (c.extrait.isEmpty) return null;
  int? meilleure;
  var i = texte.indexOf(c.extrait);
  while (i >= 0) {
    if (meilleure == null || (i - c.position).abs() < (meilleure - c.position).abs()) meilleure = i;
    i = texte.indexOf(c.extrait, i + 1);
  }
  return meilleure;
}

/// « #rrvvbb » d'une couleur 0xRRVVBB.
String hexaCouleur(int rvb) => '#${(rvb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Couleur 0xRRVVBB lue en « #rrvvbb » (ou en nombre), null si illisible.
int? lireCouleur(Object? j) {
  if (j is num) return j.toInt() & 0xFFFFFF;
  if (j is! String) return null;
  final h = j.trim().replaceFirst('#', '');
  if (h.length != 6) return null;
  return int.tryParse(h, radix: 16);
}

/// Une couleur de la palette des commentaires, avec ce qu'elle veut dire.
class CouleurCommentaire {
  const CouleurCommentaire(this.libelle, this.rvb);
  final String libelle;

  /// 0xRRVVBB.
  final int rvb;

  Color get couleur => Color(0xFF000000 | rvb);

  /// Teinte du surlignage dans le texte (transparente, le texte reste lisible).
  Color get surlignage => Color(0x55000000 | rvb);

  Map<String, dynamic> versJson() => {'libelle': libelle, 'couleur': hexaCouleur(rvb)};

  static CouleurCommentaire? depuisJson(Object? j) {
    if (j is! Map) return null;
    final rvb = lireCouleur(j['couleur']);
    if (rvb == null) return null;
    return CouleurCommentaire('${j['libelle'] ?? ''}'.trim(), rvb);
  }
}

/// Palette proposée au départ.
const couleursCommentairesParDefaut = [
  CouleurCommentaire('À revoir', couleurCommentaireParDefaut),
  CouleurCommentaire('À corriger', 0xE53935),
  CouleurCommentaire('Idée', 0x1E88E5),
  CouleurCommentaire('Question', 0x8E24AA),
  CouleurCommentaire('Réussi', 0x43A047),
];

/// Couleurs proposées pour composer la palette.
const nuancesCommentaires = [
  0xFFB300, 0xFDD835, 0xEF6C00, 0xE53935, 0xD81B60, 0xF48FB1, 0x8E24AA, 0x3949AB,
  0x1E88E5, 0x00ACC1, 0x26A69A, 0x43A047, 0x9CCC65, 0x8D6E63, 0x9E9E9E,
];

/// Palette des couleurs des commentaires (pour tous les romans).
class CouleursCommentaires extends ChangeNotifier {
  CouleursCommentaires._();
  static final CouleursCommentaires instance = CouleursCommentaires._();

  static const nomDossier = '_commentaires';
  static const nomFichier = 'couleurs.json';

  String? _cheminLu;
  DateTime? _dateLue;
  List<CouleurCommentaire>? _lue;

  /// Dernière couleur choisie pour un nouveau commentaire (0xRRVVBB).
  int? derniere;

  String get _sep => Platform.pathSeparator;

  String? get _chemin {
    final romans = dernierDossierRomans;
    return romans == null ? null : '$romans$_sep$nomDossier$_sep$nomFichier';
  }

  /// Palette en vigueur (celle par défaut tant qu'elle n'a pas été modifiée).
  List<CouleurCommentaire> get liste {
    final ch = _chemin;
    if (ch == null) return couleursCommentairesParDefaut;
    final f = File(ch);
    DateTime? date;
    try {
      date = f.existsSync() ? f.lastModifiedSync() : null;
    } catch (_) {}
    if (ch != _cheminLu || date != _dateLue) {
      _cheminLu = ch;
      _dateLue = date;
      _lue = null;
      if (date != null) {
        try {
          final j = jsonDecode(f.readAsStringSync());
          final l = [for (final e in (j is Map ? j['couleurs'] : j) as List? ?? const []) ?CouleurCommentaire.depuisJson(e)];
          if (l.isNotEmpty) _lue = l;
        } catch (_) {}
      }
    }
    return _lue ?? couleursCommentairesParDefaut;
  }

  /// Entrée de la palette de cette couleur, ou null (couleur retirée de la palette).
  CouleurCommentaire? de(int rvb) {
    for (final c in liste) {
      if (c.rvb == rvb & 0xFFFFFF) return c;
    }
    return null;
  }

  /// Couleur proposée pour un nouveau commentaire : la dernière choisie si elle est
  /// toujours dans la palette, sinon la première.
  int get proposee {
    final l = liste;
    if (derniere != null && l.any((c) => c.rvb == derniere)) return derniere!;
    return l.first.rvb;
  }

  /// Enregistre la palette (null ou vide : revient à celle par défaut).
  Future<void> enregistrer(List<CouleurCommentaire>? couleurs) async {
    final ch = _chemin ?? '${(await dossierRomans()).path}$_sep$nomDossier$_sep$nomFichier';
    final f = File(ch);
    try {
      if (couleurs == null || couleurs.isEmpty) {
        if (await f.exists()) await f.delete();
      } else {
        await f.parent.create(recursive: true);
        final tmp = File('$ch.tmp');
        await tmp.writeAsString(
            const JsonEncoder.withIndent('  ').convert({'couleurs': [for (final c in couleurs) c.versJson()]}),
            flush: true);
        await tmp.rename(ch);
      }
    } finally {
      _cheminLu = null;
      notifyListeners();
    }
  }
}
