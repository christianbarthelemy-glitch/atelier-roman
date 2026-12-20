// Statut, étiquettes et fiche d'une scène (point de vue, but, conflit…), au-dessus du texte.
import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../scenes.dart';
import '../src/rust/api/projet.dart';
import '../structures.dart';
import 'structure.dart' show ChampsPoedem;

/// Pastille de couleur d'un statut.
class PastilleStatut extends StatelessWidget {
  const PastilleStatut(this.statut, {super.key, this.taille = 10});
  final StatutScene statut;
  final double taille;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: statut.libelle,
        child: Container(
          width: taille,
          height: taille,
          decoration: BoxDecoration(color: statut.couleur, shape: BoxShape.circle),
        ),
      );
}

/// Toutes les étiquettes déjà employées dans le roman.
List<String> etiquettesDuRoman(ProjetInfo projet) =>
    ({for (final c in projet.chapitres) for (final s in c.scenes) ...s.etiquettes}.toList()..sort());

/// Statut, fiche de scène et étiquettes : modifie `meta` puis appelle `onModifie`.
class BandeauScene extends StatelessWidget {
  const BandeauScene({
    super.key,
    required this.projet,
    required this.meta,
    required this.mots,
    required this.onModifie,
    this.couleur,
    this.ficheScene = true,
  });
  final ProjetInfo projet;

  /// Bouton « Fiche de scène » (absent pour une page hors récit).
  final bool ficheScene;
  final Map<String, dynamic> meta;
  final int mots;
  final VoidCallback onModifie;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final statut = StatutScene.depuis(meta['statut'] as String?, mots: mots);
    final etiquettes = etiquettesDe(meta);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: couleur);
    return Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      PopupMenuButton<StatutScene>(
        tooltip: 'Statut de la scène',
        initialValue: statut,
        onSelected: (s) {
          meta['statut'] = s.libelle;
          onModifie();
        },
        itemBuilder: (_) => [
          for (final s in StatutScene.values)
            PopupMenuItem(
              value: s,
              child: Row(children: [PastilleStatut(s), const SizedBox(width: 10), Text(s.libelle)]),
            ),
        ],
        child: Chip(
          avatar: PastilleStatut(statut),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(statut.libelle, style: style),
            const Icon(Icons.arrow_drop_down, size: 18),
          ]),
          visualDensity: VisualDensity.compact,
        ),
      ),
      if (ficheScene) ActionChip(
        avatar: const Icon(Icons.movie_outlined, size: 16),
        label: Text(_resume(), style: style),
        tooltip: 'Point de vue, but, conflit, issue, étiquettes…',
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          if (await modifierFicheScene(context, projet: projet, meta: meta)) onModifie();
        },
      ),
      for (final e in etiquettes)
        Chip(
          label: Text('#$e', style: style),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
    ]);
  }

  String _resume() {
    final pov = meta['pov'];
    if (pov is String && pov.isNotEmpty) {
      final nom = projet.typesFiches.expand((t) => t.fiches).where((f) => f.chemin == pov).firstOrNull?.nom;
      if (nom != null) return 'Point de vue : $nom';
    }
    return 'Fiche de scène';
  }
}

/// Ouvre la fiche de la scène. Renvoie vrai si `meta` a été modifié.
Future<bool> modifierFicheScene(BuildContext context, {required ProjetInfo projet, required Map<String, dynamic> meta}) async {
  final modele = await modeleScene(projet.racine);
  final structure = structureParId((await StructureRoman.charger(projet.racine)).structure);
  if (!context.mounted) return false;
  final copie = Map<String, dynamic>.from(meta);
  if (copie['poedem'] is Map) copie['poedem'] = Map<String, dynamic>.from(copie['poedem'] as Map);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogueFicheScene(projet: projet, modele: modele, meta: copie, structure: structure),
  );
  if (ok != true) return false;
  meta
    ..clear()
    ..addAll(copie);
  return true;
}

class _DialogueFicheScene extends StatefulWidget {
  const _DialogueFicheScene({required this.projet, required this.modele, required this.meta, this.structure});
  final ProjetInfo projet;

  /// Structure narrative du roman : la scène peut être rattachée à l'une de ses étapes.
  final StructureNarrative? structure;
  final Modele modele;
  final Map<String, dynamic> meta;

  @override
  State<_DialogueFicheScene> createState() => _DialogueFicheSceneState();
}

class _DialogueFicheSceneState extends State<_DialogueFicheScene> {
  final _nouvelle = TextEditingController();

  @override
  void dispose() {
    _nouvelle.dispose();
    super.dispose();
  }

  void _poser(String cle, Object? v) => setState(() {
        if (v == null || (v is String && v.trim().isEmpty)) {
          widget.meta.remove(cle);
        } else {
          widget.meta[cle] = v;
        }
      });

  void _ajouterEtiquette(String e) {
    final t = e.trim().replaceFirst(RegExp(r'^#'), '');
    if (t.isEmpty) return;
    final liste = etiquettesDe(widget.meta);
    if (!liste.contains(t)) _poser('etiquettes', [...liste, t]);
    _nouvelle.clear();
  }

  Widget _champ(Champ c) {
    final valeur = widget.meta[c.cle];
    final aide = c.description.isEmpty ? null : c.description;
    final deco = InputDecoration(labelText: c.titre, helperText: aide, helperMaxLines: 2, border: const OutlineInputBorder());
    if (c.estCase) {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(c.titre),
        subtitle: aide == null ? null : Text(aide),
        value: valeur == true,
        onChanged: (v) => _poser(c.cle, v == true ? true : null),
      );
    }
    if (c.estChoix || c.estLienFiche) {
      final options = c.estChoix
          ? [for (final x in c.choix) (x, x)]
          : [
              for (final f in widget.projet.typesFiches
                  .where((t) => c.typeFicheLiee == null || t.id == c.typeFicheLiee)
                  .expand((t) => t.fiches))
                (f.chemin, f.nom),
            ];
      return DropdownButtonFormField<String>(
        key: ValueKey('${c.cle}=$valeur'),
        initialValue: options.any((o) => o.$1 == valeur) ? valeur as String : null,
        decoration: deco,
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final o in options) DropdownMenuItem(value: o.$1, child: Text(o.$2)),
        ],
        onChanged: (v) => _poser(c.cle, v),
      );
    }
    if (c.estImage) return const SizedBox.shrink();
    return TextFormField(
      initialValue: valeur == null ? '' : '$valeur',
      decoration: deco,
      minLines: c.estTexteLong ? 2 : 1,
      maxLines: c.estTexteLong ? 6 : 1,
      keyboardType: c.estNombre ? TextInputType.number : null,
      onChanged: (t) => _poser(c.cle, c.estNombre ? (num.tryParse(t.replaceAll(',', '.')) ?? (t.trim().isEmpty ? null : t)) : t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final etiquettes = etiquettesDe(widget.meta);
    final connues = etiquettesDuRoman(widget.projet).where((e) => !etiquettes.contains(e)).toList();
    return AlertDialog(
      title: Text('Fiche de scène : ${widget.meta['titre'] ?? ''}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final c in widget.modele.champs) ...[_champ(c), const SizedBox(height: 12)],
            if (widget.structure case final st? when !st.methode) ...[
              DropdownButtonFormField<String?>(
                initialValue: st.etapes.any((e) => '${st.id}/${e.id}' == widget.meta['etape']) ? widget.meta['etape'] as String : null,
                decoration: InputDecoration(labelText: 'Étape de la structure (${st.nom})', border: const OutlineInputBorder()),
                items: [
                  const DropdownMenuItem(value: null, child: Text('—')),
                  for (final e in st.etapes) DropdownMenuItem(value: '${st.id}/${e.id}', child: Text(e.nom)),
                ],
                onChanged: (v) => _poser('etape', v),
              ),
              const SizedBox(height: 12),
            ],
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Grille POEDEM (${casesPoedem(widget.meta)}/${grillePoedem.length})', style: theme.textTheme.labelLarge),
              subtitle: Text('Personnage, Objectif, Enjeu, Décision, Émotion, Manque', style: theme.textTheme.bodySmall),
              children: [ChampsPoedem(meta: widget.meta, onModifie: () => setState(() {}))],
            ),
            const SizedBox(height: 12),
            Text('Étiquettes', style: theme.textTheme.labelLarge),
            Text('Mots libres pour regrouper les scènes : intrigue, flash-back, à revoir…', style: theme.textTheme.bodySmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in etiquettes)
                InputChip(
                  label: Text('#$e'),
                  onDeleted: () => _poser('etiquettes', etiquettes.where((x) => x != e).toList()),
                  deleteButtonTooltipMessage: 'Retirer',
                ),
            ]),
            const SizedBox(height: 6),
            TextField(
              controller: _nouvelle,
              decoration: InputDecoration(
                hintText: 'Nouvelle étiquette',
                isDense: true,
                suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: () => _ajouterEtiquette(_nouvelle.text)),
              ),
              onSubmitted: _ajouterEtiquette,
            ),
            if (connues.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in connues)
                  ActionChip(label: Text('+ $e'), visualDensity: VisualDensity.compact, onPressed: () => _ajouterEtiquette(e)),
              ]),
            ],
            const SizedBox(height: 8),
            Text('Les champs se modifient dans Réglages → Modèles de fiches → Scènes.', style: theme.textTheme.bodySmall),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Valider')),
      ],
    );
  }
}
