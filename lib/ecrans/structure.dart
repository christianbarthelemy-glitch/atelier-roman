// Écran « Structure narrative » : choisir une structure (trois actes, voyage du héros,
// Flocon, sept points, Save the Cat…), y rattacher les scènes et voir si elles tombent
// au bon endroit du livre ; suivre l'arc des personnages ; grille POEDEM des scènes.
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../journal.dart';
import '../modifications.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import '../structures.dart';
import '../synchro.dart';
import 'plan.dart' show ScenePlan, lireScenesDuPlan;

class EcranStructure extends StatefulWidget {
  const EcranStructure({super.key, required this.projet, required this.onOuvrirScene, required this.onOuvrirFiche});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;
  final void Function(String chemin) onOuvrirFiche;

  @override
  State<EcranStructure> createState() => _EcranStructureState();
}

class _EcranStructureState extends State<EcranStructure> {
  StructureRoman? _structure;
  List<ScenePlan>? _scenes;
  Timer? _attente;
  final Map<String, Timer> _attentesScenes = {};
  final Map<String, Future<void> Function()> _ecrituresScenes = {};

  String get _racine => widget.projet.racine;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final s = await StructureRoman.charger(_racine);
    final scenes = await lireScenesDuPlan(widget.projet);
    if (!mounted) return;
    setState(() {
      _structure = s;
      _scenes = scenes;
    });
  }

  @override
  void dispose() {
    // Les écritures en attente partent tout de suite.
    if (_attente?.isActive ?? false) {
      _attente!.cancel();
      suivreEnregistrement(_ecrireStructure());
    }
    for (final MapEntry(key: c, value: t) in _attentesScenes.entries) {
      if (t.isActive) {
        t.cancel();
        suivreEnregistrement(_ecrituresScenes[c]!());
      }
    }
    Modifications.instance.oublier(this);
    super.dispose();
  }

  // ------------------------------------------------------------------ écritures

  Future<void> _ecrireStructure() async {
    await _structure!.enregistrer(_racine);
    Modifications.instance.enregistre(this);
  }

  /// structure.json est écrit une seconde après la dernière modification.
  void _structureModifiee({bool tout = false}) {
    Modifications.instance.modifie(this, _ecrireStructure);
    _attente?.cancel();
    if (tout) {
      suivreEnregistrement(_ecrireStructure());
      setState(() {});
      return;
    }
    _attente = Timer(const Duration(seconds: 1), () => suivreEnregistrement(_ecrireStructure()));
  }

  /// Modifie l'en-tête d'une scène sur le disque (après les écritures en cours).
  Future<void> _ecrireScene(ScenePlan s) async {
    await enregistrementsTermines();
    final doc = await lireDocument(racine: _racine, chemin: s.scene.chemin);
    final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
    for (final cle in ['etape', 'poedem']) {
      if (s.meta[cle] == null) {
        meta.remove(cle);
      } else {
        meta[cle] = s.meta[cle];
      }
    }
    await ecrireDocument(racine: _racine, chemin: s.scene.chemin, metaJson: jsonEncode(meta), corps: doc.corps);
    Modifications.instance.ecriture();
  }

  void _sceneModifiee(ScenePlan s, {bool tout = false}) {
    final c = s.scene.chemin;
    _ecrituresScenes[c] = () => _ecrireScene(s);
    _attentesScenes[c]?.cancel();
    if (tout) {
      suivreEnregistrement(_ecrireScene(s));
      setState(() {});
      return;
    }
    _attentesScenes[c] = Timer(const Duration(seconds: 1), () => suivreEnregistrement(_ecrireScene(s)));
  }

  // ------------------------------------------------------------------ affichage

  @override
  Widget build(BuildContext context) {
    final structure = _structure;
    final scenes = _scenes;
    if (structure == null || scenes == null) return const Center(child: CircularProgressIndicator());
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        const TabBar(tabs: [
          Tab(icon: Icon(Icons.account_tree_outlined), text: 'Structure'),
          Tab(icon: Icon(Icons.trending_up), text: 'Arcs des personnages'),
          Tab(icon: Icon(Icons.fact_check_outlined), text: 'Grille POEDEM'),
        ]),
        Expanded(
          child: TabBarView(children: [
            _ongletStructure(context, structure, scenes),
            _ongletArcs(context, structure, scenes),
            _ongletPoedem(context, scenes),
          ]),
        ),
      ]),
    );
  }

  String _titreScene(ScenePlan s) =>
      '${enteteChapitre(s.numeroChapitre, s.chapitre.titre, Reglages.instance.titresChapitre)} — ${s.scene.titre}';

  String _pourcent(double p) => '${(p * 100).round()} %';

  // ------------------------------------------------------------------ structure

  Widget _ongletStructure(BuildContext context, StructureRoman roman, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    final choisie = structureParId(roman.structure);
    final mots = [for (final s in scenes) s.scene.mots];
    final total = mots.fold<int>(0, (n, m) => n + m);
    final objectif = JournalEcriture.instance.objectifs.mots;
    final reference = (objectif != null && objectif > total) ? objectif : total;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(
        'Choisissez une structure pour guider votre récit. Rattachez ensuite les scènes à ses étapes : '
        'Graphiarium indique où elles tombent dans le livre, comparé à la place conseillée.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String?>(
        key: ValueKey(roman.structure),
        initialValue: choisie?.id,
        decoration: const InputDecoration(labelText: 'Structure du roman', border: OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('Aucune')),
          for (final s in structuresNarratives) DropdownMenuItem(value: s.id, child: Text(s.nom)),
        ],
        onChanged: (v) {
          roman.structure = v;
          _structureModifiee(tout: true);
        },
      ),
      if (choisie == null) ...[
        const SizedBox(height: 16),
        for (final s in structuresNarratives)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.nom),
            subtitle: Text('${s.resume}\n${s.auteur} · ${s.etapes.length} étapes'),
            isThreeLine: true,
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              roman.structure = s.id;
              _structureModifiee(tout: true);
            },
          ),
      ] else ...[
        const SizedBox(height: 8),
        Text('${choisie.resume} (${choisie.auteur})', style: theme.textTheme.bodyMedium),
        if (!choisie.methode) ...[
          const SizedBox(height: 16),
          _frise(context, choisie, scenes, mots),
          const SizedBox(height: 4),
          Text(
            reference == 0
                ? 'Le manuscrit est vide : les places conseillées s\'afficheront en mots dès qu\'il y aura du texte.'
                : objectif != null && objectif > total
                    ? 'Places calculées sur l\'objectif du roman : $objectif mots (actuellement $total).'
                    : 'Places calculées sur la longueur actuelle : $total mots.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 12),
        for (final e in choisie.etapes) _carteEtape(context, roman, choisie, e, scenes, mots, reference),
      ],
    ]);
  }

  /// Frise du livre : les étapes à leur place conseillée (traits) et les scènes
  /// rattachées à leur place réelle (pastilles).
  Widget _frise(BuildContext context, StructureNarrative st, List<ScenePlan> scenes, List<int> mots) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, c) {
      final l = c.maxWidth;
      final reperes = <Widget>[];
      for (final (i, e) in st.etapes.indexed) {
        final x = (e.position ?? 0) * l;
        reperes.add(Positioned(
          left: (x - 1).clamp(0, l - 2),
          top: 12,
          child: Tooltip(message: e.nom, child: Container(width: 2, height: 22, color: theme.colorScheme.primary)),
        ));
        reperes.add(Positioned(
          left: (x - 8).clamp(0, l - 16),
          top: 36,
          child: SizedBox(width: 16, child: Text('${i + 1}', textAlign: TextAlign.center, style: theme.textTheme.labelSmall)),
        ));
      }
      for (final (i, s) in scenes.indexed) {
        final ref = s.meta['etape'];
        if (ref is! String || !ref.startsWith('${st.id}/')) continue;
        final x = placeDansLeRoman(mots, i) * l;
        reperes.add(Positioned(
          left: (x - 5).clamp(0, l - 10),
          top: 18,
          child: Tooltip(
            message: '${s.scene.titre} : ${nomEtape(ref) ?? ''}',
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: theme.colorScheme.tertiary, shape: BoxShape.circle),
            ),
          ),
        ));
      }
      return SizedBox(
        height: 52,
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 20,
            child: Container(
              height: 6,
              decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          ...reperes,
        ]),
      );
    });
  }

  Widget _carteEtape(BuildContext context, StructureRoman roman, StructureNarrative st, Etape e, List<ScenePlan> scenes,
      List<int> mots, int reference) {
    final theme = Theme.of(context);
    final ref = '${st.id}/${e.id}';
    final rattachees = [
      for (final (i, s) in scenes.indexed)
        if (s.meta['etape'] == ref) (i, s),
    ];
    final numero = st.etapes.indexOf(e) + 1;
    String? ecart;
    if (e.position != null && rattachees.isNotEmpty) {
      final reelle = placeDansLeRoman(mots, rattachees.first.$1);
      final d = reelle - e.position!;
      ecart = d.abs() <= 0.05
          ? 'À sa place (${_pourcent(reelle)})'
          : d < 0
              ? 'Arrive tôt : à ${_pourcent(reelle)}'
              : 'Arrive tard : à ${_pourcent(reelle)}';
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (!st.methode)
              CircleAvatar(radius: 12, child: Text('$numero', style: theme.textTheme.labelSmall)),
            if (!st.methode) const SizedBox(width: 8),
            Expanded(child: Text(e.nom, style: theme.textTheme.titleMedium)),
            if (e.position != null)
              Text(
                'Conseillée vers ${_pourcent(e.position!)}${reference > 0 ? ' (≈ ${(e.position! * reference).round()} mots)' : ''}',
                style: theme.textTheme.labelSmall,
              ),
          ]),
          const SizedBox(height: 6),
          Text(e.description),
          for (final q in e.questions)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 8),
              child: Text('• $q', style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ),
          if (!st.methode) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final (_, s) in rattachees)
                InputChip(
                  label: Text(s.scene.titre),
                  tooltip: _titreScene(s),
                  onPressed: () => widget.onOuvrirScene(s.scene.chemin),
                  onDeleted: () {
                    s.meta.remove('etape');
                    _sceneModifiee(s, tout: true);
                  },
                  deleteButtonTooltipMessage: 'Détacher de cette étape',
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: const Text('Rattacher des scènes'),
                onPressed: () => _rattacher(context, ref, e, scenes),
              ),
              if (ecart != null)
                Text(ecart, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.tertiary)),
            ]),
          ],
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey('note-$ref'),
            initialValue: roman.notes[ref] ?? '',
            minLines: st.methode ? 3 : 1,
            maxLines: st.methode ? 20 : 6,
            decoration: InputDecoration(
              labelText: st.methode ? 'Votre travail pour cette étape' : 'Notes',
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (t) {
              if (t.trim().isEmpty) {
                roman.notes.remove(ref);
              } else {
                roman.notes[ref] = t;
              }
              _structureModifiee();
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _rattacher(BuildContext context, String ref, Etape e, List<ScenePlan> scenes) async {
    final choisies = {for (final s in scenes) if (s.meta['etape'] == ref) s.scene.chemin};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, maj) => AlertDialog(
          title: Text('Scènes de l\'étape « ${e.nom} »'),
          content: SizedBox(
            width: 520,
            child: ListView(shrinkWrap: true, children: [
              for (final s in scenes)
                CheckboxListTile(
                  dense: true,
                  value: choisies.contains(s.scene.chemin),
                  title: Text(_titreScene(s)),
                  subtitle: s.meta['etape'] is String && s.meta['etape'] != ref
                      ? Text('Actuellement : ${nomEtape(s.meta['etape'] as String) ?? s.meta['etape']}')
                      : null,
                  onChanged: (v) => maj(() => v == true ? choisies.add(s.scene.chemin) : choisies.remove(s.scene.chemin)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Valider')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    for (final s in scenes) {
      final avant = s.meta['etape'] == ref;
      final apres = choisies.contains(s.scene.chemin);
      if (avant == apres) continue;
      if (apres) {
        s.meta['etape'] = ref;
      } else {
        s.meta.remove('etape');
      }
      _sceneModifiee(s, tout: true);
    }
  }

  // ------------------------------------------------------------------ arcs

  Widget _ongletArcs(BuildContext context, StructureRoman roman, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    final types = widget.projet.typesFiches;
    final personnages = [
      for (final t in [...types.where((t) => t.id == 'personnages'), ...types.where((t) => t.id != 'personnages')])
        for (final f in t.fiches) (f.chemin, f.nom),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(
        "L'arc d'un personnage, c'est son évolution intérieure au fil du récit. Choisissez le type d'arc, "
        'puis notez pour chaque étape ce qui se passe et dans quelle scène.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in arcsPersonnages)
          Tooltip(
            message: a.resume,
            child: ActionChip(
              avatar: const Icon(Icons.add, size: 16),
              label: Text(a.nom),
              onPressed: () {
                roman.arcs.add(ArcSuivi(id: '${DateTime.now().microsecondsSinceEpoch}', arc: a.id));
                _structureModifiee(tout: true);
              },
            ),
          ),
      ]),
      const SizedBox(height: 12),
      for (final arc in roman.arcs) _carteArc(context, roman, arc, personnages, scenes),
    ]);
  }

  Widget _carteArc(BuildContext context, StructureRoman roman, ArcSuivi arc, List<(String, String)> personnages, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    final type = arcParId(arc.arc) ?? arcsPersonnages.first;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        key: ValueKey('arc-${arc.id}'),
        initiallyExpanded: arc.personnage == null,
        title: Text(
          '${personnages.where((p) => p.$1 == arc.personnage).firstOrNull?.$2 ?? 'Personnage à choisir'} · ${type.nom}',
        ),
        subtitle: Text(type.resume, style: theme.textTheme.bodySmall),
        childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: personnages.any((p) => p.$1 == arc.personnage) ? arc.personnage : null,
                decoration: const InputDecoration(labelText: 'Personnage', border: OutlineInputBorder(), isDense: true),
                items: [
                  const DropdownMenuItem(value: null, child: Text('—')),
                  for (final p in personnages) DropdownMenuItem(value: p.$1, child: Text(p.$2)),
                ],
                onChanged: (v) {
                  arc.personnage = v;
                  _structureModifiee(tout: true);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: type.id,
                decoration: const InputDecoration(labelText: "Type d'arc", border: OutlineInputBorder(), isDense: true),
                items: [for (final a in arcsPersonnages) DropdownMenuItem(value: a.id, child: Text(a.nom))],
                onChanged: (v) {
                  if (v == null) return;
                  arc.arc = v;
                  _structureModifiee(tout: true);
                },
              ),
            ),
            if (arc.personnage != null)
              IconButton(
                tooltip: 'Ouvrir la fiche',
                icon: const Icon(Icons.badge_outlined),
                onPressed: () => widget.onOuvrirFiche(arc.personnage!),
              ),
            IconButton(
              tooltip: 'Supprimer cet arc',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Supprimer cet arc ?'),
                    content: const Text('Les notes de ses étapes seront perdues.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
                    ],
                  ),
                );
                if (ok != true) return;
                roman.arcs.remove(arc);
                _structureModifiee(tout: true);
              },
            ),
          ]),
          const SizedBox(height: 12),
          for (final e in type.etapes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.nom, style: theme.textTheme.titleSmall),
                Text(e.description, style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: ValueKey('arc-${arc.id}-${arc.arc}-${e.id}'),
                      initialValue: arc.notes[e.id] ?? '',
                      minLines: 1,
                      maxLines: 6,
                      decoration: const InputDecoration(labelText: 'Ce qui se passe', border: OutlineInputBorder(), isDense: true),
                      onChanged: (t) {
                        t.trim().isEmpty ? arc.notes.remove(e.id) : arc.notes[e.id] = t;
                        _structureModifiee();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: scenes.any((s) => s.scene.chemin == arc.scenes[e.id]) ? arc.scenes[e.id] : null,
                      decoration: const InputDecoration(labelText: 'Scène', border: OutlineInputBorder(), isDense: true),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('—')),
                        for (final s in scenes)
                          DropdownMenuItem(value: s.scene.chemin, child: Text(_titreScene(s), overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        v == null ? arc.scenes.remove(e.id) : arc.scenes[e.id] = v;
                        _structureModifiee(tout: true);
                      },
                    ),
                  ),
                  if (arc.scenes[e.id] != null)
                    IconButton(
                      tooltip: 'Ouvrir la scène',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => widget.onOuvrirScene(arc.scenes[e.id]!),
                    ),
                ]),
              ]),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ POEDEM

  Widget _ongletPoedem(BuildContext context, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    if (scenes.isEmpty) return const Center(child: Text('Le manuscrit ne contient pas encore de scène.'));
    final completes = scenes.where((s) => casesPoedem(s.meta) == grillePoedem.length).length;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(
        'La grille POEDEM vérifie qu\'une scène « travaille » : Personnage, Objectif, Enjeu, Décision, '
        'Émotion, Manque. Une case vide signale souvent une scène à renforcer. '
        '$completes scène${completes > 1 ? 's' : ''} complète${completes > 1 ? 's' : ''} sur ${scenes.length}.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      for (final s in scenes)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ExpansionTile(
            key: ValueKey('poedem-${s.scene.chemin}'),
            title: Text(_titreScene(s)),
            subtitle: s.apercu.isEmpty ? null : Text(s.apercu, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: _pastillePoedem(theme, casesPoedem(s.meta)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              ChampsPoedem(meta: s.meta, onModifie: () {
                setState(() {});
                _sceneModifiee(s);
              }),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Ouvrir la scène'),
                  onPressed: () => widget.onOuvrirScene(s.scene.chemin),
                ),
              ),
            ],
          ),
        ),
    ]);
  }

  Widget _pastillePoedem(ThemeData theme, int n) => Chip(
        label: Text('$n/${grillePoedem.length}'),
        visualDensity: VisualDensity.compact,
        backgroundColor: n == grillePoedem.length ? theme.colorScheme.primaryContainer : null,
      );
}

/// Les six champs POEDEM d'une scène (modifie `meta['poedem']`).
class ChampsPoedem extends StatelessWidget {
  const ChampsPoedem({super.key, required this.meta, required this.onModifie});
  final Map<String, dynamic> meta;
  final VoidCallback onModifie;

  @override
  Widget build(BuildContext context) {
    final p = meta['poedem'] is Map ? (meta['poedem'] as Map).cast<String, dynamic>() : <String, dynamic>{};
    return Column(children: [
      for (final (cle, nom, question) in grillePoedem)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFormField(
            initialValue: '${p[cle] ?? ''}',
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: nom, hintText: question, border: const OutlineInputBorder(), isDense: true),
            onChanged: (t) {
              final m = meta['poedem'] is Map ? (meta['poedem'] as Map).cast<String, dynamic>() : <String, dynamic>{};
              t.trim().isEmpty ? m.remove(cle) : m[cle] = t;
              if (m.isEmpty) {
                meta.remove('poedem');
              } else {
                meta['poedem'] = m;
              }
              onModifie();
            },
          ),
        ),
    ]);
  }
}
