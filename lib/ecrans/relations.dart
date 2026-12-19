// Vue d'ensemble des relations entre fiches : un schéma (les fiches en cercle,
// reliées par leurs relations) et la liste des relations, avec un filtre.
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../src/rust/api/idees.dart' show listerRelations, RelationInfo;
import '../src/rust/api/projet.dart';
import '../stockage.dart';
import 'chronologie.dart' show AnnuaireFiches;
import '../types_relations.dart';
import 'genealogie.dart';
import 'fiche.dart' show DialogueRelation;

class EcranRelations extends StatefulWidget {
  const EcranRelations({super.key, required this.projet, required this.onOuvrirFiche, required this.onModifie});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirFiche;
  final Future<void> Function() onModifie;

  @override
  State<EcranRelations> createState() => _EcranRelationsState();
}

class _EcranRelationsState extends State<EcranRelations> {
  List<RelationInfo>? _relations;
  String? _erreur;
  String? _fiche; // filtre : relations de cette fiche
  bool _arbre = false; // arbre généalogique plutôt que schéma

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final r = await listerRelations(dossier: widget.projet.racine, modelesAppli: await dossierModelesAppli());
      if (mounted) setState(() => _relations = r);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Future<void> _ajouter() async {
    await _charger(); // relations ajoutées entre-temps depuis une fiche
    final types = await typesRelations(widget.projet.racine);
    if (!mounted) return;
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => DialogueRelation(
        projet: widget.projet,
        depuis: null,
        natures: {
          for (final t in types) t.nom,
          for (final r in _relations ?? const <RelationInfo>[]) r.nature,
        }.where((n) => n.isNotEmpty).toList(),
        initiale: _fiche == null ? null : {'de': _fiche},
      ),
    );
    if (r == null) return;
    final de = r.remove('de') as String;
    try {
      final doc = await lireDocument(racine: widget.projet.racine, chemin: de);
      final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      meta['relations'] = [...((meta['relations'] as List?) ?? const []), r];
      await ecrireDocument(racine: widget.projet.racine, chemin: de, metaJson: jsonEncode(meta), corps: doc.corps);
      await _charger();
      await widget.onModifie();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) {
      return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    }
    final toutes = _relations;
    if (toutes == null) return const Center(child: CircularProgressIndicator());
    final annuaire = AnnuaireFiches(widget.projet);
    final relations = toutes
        .where((r) => annuaire.fiches.containsKey(r.de) && annuaire.fiches.containsKey(r.vers))
        .where((r) => _fiche == null || r.de == _fiche || r.vers == _fiche)
        .toList();
    final fichesFiltre = annuaire.fiches.entries.toList()
      ..sort((a, b) => a.value.nom.toLowerCase().compareTo(b.value.nom.toLowerCase()));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Relations', style: theme.textTheme.headlineSmall),
              DropdownButton<String?>(
                value: _fiche,
                items: [
                  const DropdownMenuItem(value: null, child: Text('Toutes les fiches')),
                  for (final e in fichesFiltre)
                    DropdownMenuItem(
                      value: e.key,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(AnnuaireFiches.icone(e.value.typeId), size: 18),
                          const SizedBox(width: 6),
                          Text(e.value.nom),
                        ],
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _fiche = v),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.hub_outlined), label: Text('Schéma')),
                  ButtonSegment(value: true, icon: Icon(Icons.account_tree_outlined), label: Text('Arbre généalogique')),
                ],
                selected: {_arbre},
                onSelectionChanged: (s) => setState(() => _arbre = s.first),
              ),
              FilledButton.icon(
                onPressed: annuaire.fiches.length < 2 ? null : _ajouter,
                icon: const Icon(Icons.add_link),
                label: const Text('Nouvelle relation'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _arbre
              ? ArbreGenealogique(
                  relations: [
                    for (final r in toutes)
                      if (annuaire.fiches.containsKey(r.de) && annuaire.fiches.containsKey(r.vers)) r,
                  ],
                  annuaire: annuaire,
                  onOuvrir: widget.onOuvrirFiche,
                )
              : relations.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      annuaire.fiches.length < 2
                          ? 'Créez au moins deux fiches (personnages, lieux…) pour les relier.'
                          : 'Aucune relation pour l\'instant.\n\nTouchez « Nouvelle relation », ou ouvrez une fiche : '
                                'la section « Relations » est en haut de la fiche.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    final large = c.maxWidth >= 900;
                    final schema = _Schema(
                      relations: relations,
                      annuaire: annuaire,
                      centre: _fiche,
                      onTap: (f) => setState(() => _fiche = _fiche == f ? null : f),
                    );
                    final liste = _Liste(relations: relations, annuaire: annuaire, onOuvrir: widget.onOuvrirFiche);
                    return large
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: schema),
                              const VerticalDivider(width: 1),
                              SizedBox(width: 360, child: liste),
                            ],
                          )
                        : Column(
                            children: [
                              SizedBox(height: math.min(420, c.maxHeight * 0.55), child: schema),
                              const Divider(height: 1),
                              Expanded(child: liste),
                            ],
                          );
                  },
                ),
        ),
      ],
    );
  }
}

/// Liste des relations, regroupées par fiche de départ.
class _Liste extends StatelessWidget {
  const _Liste({required this.relations, required this.annuaire, required this.onOuvrir});
  final List<RelationInfo> relations;
  final AnnuaireFiches annuaire;
  final void Function(String) onOuvrir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tri = [...relations]..sort((a, b) => annuaire.nom(a.de).toLowerCase().compareTo(annuaire.nom(b.de).toLowerCase()));
    Widget nom(String f) => InkWell(
      onTap: () => onOuvrir(f),
      child: Text(
        annuaire.nom(f),
        style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
      ),
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final r in tri)
          ListTile(
            dense: true,
            leading: Icon(AnnuaireFiches.icone(annuaire.fiches[r.de]?.typeId ?? '')),
            title: Wrap(spacing: 6, children: [nom(r.de), Text(r.nature), nom(r.vers)]),
            subtitle: r.note.isEmpty ? null : Text(r.note),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Touchez un nom pour ouvrir sa fiche (et y modifier ou retirer la relation).',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Schéma : les fiches en cercle (ou autour de la fiche choisie), reliées par des flèches.
class _Schema extends StatelessWidget {
  const _Schema({required this.relations, required this.annuaire, required this.centre, required this.onTap});
  final List<RelationInfo> relations;
  final AnnuaireFiches annuaire;
  final String? centre;
  final void Function(String) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final noeuds = <String>{
      for (final r in relations) ...[r.de, r.vers],
    }.toList()..sort((a, b) => annuaire.nom(a).toLowerCase().compareTo(annuaire.nom(b).toLowerCase()));
    return LayoutBuilder(
      builder: (context, c) {
        // Taille du dessin : assez grande pour que les noms ne se chevauchent pas.
        final cote = math.max(math.min(c.maxWidth, c.maxHeight), 120.0 * math.sqrt(noeuds.length) + 240);
        final taille = Size(math.max(c.maxWidth, cote), math.max(c.maxHeight, cote));
        final milieu = Offset(taille.width / 2, taille.height / 2);
        final rayon = math.min(taille.width, taille.height) / 2 - 90;
        final autour = noeuds.where((n) => n != centre).toList();
        final positions = <String, Offset>{
          if (centre != null && noeuds.contains(centre)) centre!: milieu,
          for (final (i, n) in autour.indexed)
            n:
                milieu +
                Offset.fromDirection(
                  -math.pi / 2 + 2 * math.pi * i / autour.length,
                  autour.length == 1 && centre == null ? 0 : rayon,
                ),
        };
        return InteractiveViewer(
          constrained: false,
          boundaryMargin: const EdgeInsets.all(200),
          minScale: 0.3,
          maxScale: 2.5,
          child: SizedBox.fromSize(
            size: taille,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Liens(
                      relations: relations,
                      positions: positions,
                      couleur: theme.colorScheme.outline,
                      style: theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      fond: theme.colorScheme.surface,
                    ),
                  ),
                ),
                for (final n in noeuds)
                  Positioned(
                    left: positions[n]!.dx - 80,
                    top: positions[n]!.dy - 20,
                    width: 160,
                    height: 40,
                    child: Center(
                      child: ActionChip(
                        avatar: Icon(AnnuaireFiches.icone(annuaire.fiches[n]?.typeId ?? ''), size: 18),
                        label: Text(annuaire.nom(n), overflow: TextOverflow.ellipsis),
                        backgroundColor: n == centre
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.surfaceContainerHigh,
                        tooltip: n == centre ? 'Afficher toutes les fiches' : 'Ne montrer que ses relations',
                        onPressed: () => onTap(n),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Liens extends CustomPainter {
  _Liens({required this.relations, required this.positions, required this.couleur, required this.style, required this.fond});
  final List<RelationInfo> relations;
  final Map<String, Offset> positions;
  final Color couleur;
  final TextStyle style;
  final Color fond;

  @override
  void paint(Canvas canvas, Size size) {
    final trait = Paint()
      ..color = couleur
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    // Plusieurs relations entre les deux mêmes fiches : on décale les courbes.
    final compte = <String, int>{};
    for (final r in relations) {
      final a = positions[r.de], b = positions[r.vers];
      if (a == null || b == null || a == b) continue;
      final cle = ([r.de, r.vers]..sort()).join('|');
      final rang = compte[cle] = (compte[cle] ?? 0) + 1;
      final d = b - a;
      final normale = Offset(-d.dy, d.dx) / d.distance;
      final courbure = (rang - 1) * 28.0 * (r.de.compareTo(r.vers) < 0 ? 1 : -1);
      final ctrl = (a + b) / 2 + normale * courbure;
      // On s'arrête au bord de l'étiquette d'arrivée (environ 24 px).
      final fin = b - (b - ctrl) / (b - ctrl).distance * 24;
      final chemin = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, fin.dx, fin.dy);
      canvas.drawPath(chemin, trait);
      // Pointe de flèche.
      final dir = (fin - ctrl) / (fin - ctrl).distance;
      final cote = Offset(-dir.dy, dir.dx);
      final pointe = Path()
        ..moveTo(fin.dx, fin.dy)
        ..lineTo((fin - dir * 9 + cote * 5).dx, (fin - dir * 9 + cote * 5).dy)
        ..lineTo((fin - dir * 9 - cote * 5).dx, (fin - dir * 9 - cote * 5).dy)
        ..close();
      canvas.drawPath(pointe, Paint()..color = couleur);
      // Nature du lien, au milieu de la courbe.
      final milieu = a * 0.25 + ctrl * 0.5 + b * 0.25;
      final tp = TextPainter(
        text: TextSpan(text: r.nature, style: style),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 140);
      final cadre = Rect.fromCenter(center: milieu, width: tp.width + 8, height: tp.height + 4);
      canvas.drawRRect(RRect.fromRectAndRadius(cadre, const Radius.circular(4)), Paint()..color = fond.withValues(alpha: 0.9));
      tp.paint(canvas, cadre.topLeft + const Offset(4, 2));
    }
  }

  @override
  bool shouldRepaint(_Liens old) => old.relations != relations || old.positions != positions || old.couleur != couleur;
}
