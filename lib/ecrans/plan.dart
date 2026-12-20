// Vue Plan : les scènes du roman en cartes (tableau de liège) que l'on déplace par
// glisser-déposer, ou en tableau avec des colonnes au choix et un tri.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../recit.dart';
import '../reglages.dart';
import '../scenes.dart';
import '../structures.dart';
import '../src/rust/api/projet.dart';
import 'fiche_scene.dart';

/// Une scène du plan, avec ce que l'on en lit dans son en-tête.
class ScenePlan {
  ScenePlan({
    required this.scene,
    required this.chapitre,
    required this.numeroChapitre,
    required this.numero,
    required this.meta,
    required this.debut,
    required this.nomPov,
  });
  final SceneInfo scene;
  final ChapitreInfo chapitre;
  final int numeroChapitre;

  /// Numéro de la scène dans tout le roman (ordre de lecture), à partir de 1.
  final int numero;
  final Map<String, dynamic> meta;

  /// Début du texte, quand la scène n'a ni résumé ni but.
  final String debut;
  final String? nomPov;

  StatutScene get statut => StatutScene.depuis(scene.statut, mots: scene.mots);
  String champ(String cle) => (meta[cle] is String) ? (meta[cle] as String).trim() : '';

  /// Ce que dit la carte : le résumé, sinon le but, sinon le début du texte.
  String get apercu {
    for (final c in ['resume', 'but']) {
      if (champ(c).isNotEmpty) return champ(c);
    }
    return debut;
  }
}

/// Début lisible d'un texte Markdown (sans titres, images ni balises).
String debutDuTexte(String corps, {int longueur = 180}) {
  final t = corps
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('!['))
      .join(' ')
      .replaceAll(RegExp(r'<[^>]+>|\^\[[^\]]*\]|[*_=~#>]|&nbsp;'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return t.length <= longueur ? t : '${t.substring(0, longueur).trimRight()}…';
}

/// Lit l'en-tête de chaque scène du roman.
Future<List<ScenePlan>> lireScenesDuPlan(ProjetInfo projet) async {
  final noms = {for (final f in projet.typesFiches.expand((t) => t.fiches)) f.chemin: f.nom};
  final sortie = <ScenePlan>[];
  var n = 0;
  for (final c in projet.chapitresDuRecit) {
    for (final s in c.scenes) {
      n++;
      var meta = <String, dynamic>{};
      var debut = '';
      try {
        final doc = await lireDocument(racine: projet.racine, chemin: s.chemin);
        meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
        debut = debutDuTexte(doc.corps);
      } catch (_) {}
      final pov = meta['pov'];
      sortie.add(ScenePlan(
        scene: s,
        chapitre: c,
        numeroChapitre: projet.numeroDe(c),
        numero: n,
        meta: meta,
        debut: debut,
        nomPov: pov is String && pov.isNotEmpty ? (noms[pov] ?? pov.split('/').last.replaceAll('.md', '')) : null,
      ));
    }
  }
  return sortie;
}

/// Colonnes possibles du tableau : clé → intitulé.
const colonnesDuPlan = <String, String>{
  'chapitre': 'Chapitre',
  'scene': 'Scène',
  'statut': 'Statut',
  'pov': 'Point de vue',
  'jour': 'Jour',
  'date': 'Date',
  'mots': 'Mots',
  'etiquettes': 'Étiquettes',
  'etape': 'Étape (structure)',
  'but': 'But',
  'conflit': 'Conflit',
  'issue': 'Issue',
  'resume': 'Résumé',
};

/// Valeur d'une colonne, pour l'affichage et le tri.
Comparable<Object> valeurColonne(ScenePlan s, String cle) => switch (cle) {
      'chapitre' => s.numeroChapitre,
      'scene' => s.numero,
      'statut' => StatutScene.values.indexOf(s.statut),
      'pov' => (s.nomPov ?? '').toLowerCase(),
      'mots' => s.scene.mots,
      'etiquettes' => s.scene.etiquettes.join(' ').toLowerCase(),
      'etape' => (nomEtape(s.meta['etape'] is String ? s.meta['etape'] as String : null) ?? '').toLowerCase(),
      _ => s.champ(cle).toLowerCase(),
    };

class EcranPlan extends StatefulWidget {
  const EcranPlan({
    super.key,
    required this.projet,
    required this.sansScenes,
    required this.onOuvrirScene,
    required this.onDeplacer,
  });
  final ProjetInfo projet;

  /// Structure « Chapitre » seul : une carte par chapitre.
  final bool sansScenes;
  final void Function(String chemin) onOuvrirScene;

  /// Déplace une scène (ou un chapitre) dans `parent`, à la position donnée.
  final Future<void> Function(String element, String parent, int position) onDeplacer;

  @override
  State<EcranPlan> createState() => _EcranPlanState();
}

class _EcranPlanState extends State<EcranPlan> {
  late Future<List<ScenePlan>> _scenes = lireScenesDuPlan(widget.projet);
  String _tri = 'scene';
  bool _croissant = true;

  @override
  void didUpdateWidget(EcranPlan old) {
    super.didUpdateWidget(old);
    if (old.projet != widget.projet) _scenes = lireScenesDuPlan(widget.projet);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const TabBar(tabs: [
          Tab(icon: Icon(Icons.dashboard_outlined), text: 'Tableau de liège'),
          Tab(icon: Icon(Icons.table_rows_outlined), text: 'Tableau des scènes'),
        ]),
        Expanded(
          child: FutureBuilder<List<ScenePlan>>(
            future: _scenes,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final scenes = snap.data!;
              if (scenes.isEmpty) return const Center(child: Text('Le manuscrit ne contient pas encore de scène.'));
              return TabBarView(children: [_liege(context, scenes), _tableau(context, scenes)]);
            },
          ),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------ tableau de liège

  Widget _liege(BuildContext context, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    if (widget.sansScenes) {
      // Une carte par chapitre, rangées par regroupement (livre, partie…).
      final groupes = <String, List<ScenePlan>>{};
      for (final s in scenes) {
        if (s.chapitre.scenes.first.chemin != s.scene.chemin) continue;
        groupes.putIfAbsent(s.chapitre.livre ?? '', () => []).add(s);
      }
      return ListView(padding: const EdgeInsets.all(16), children: [
        _aide(theme, 'Glissez une carte sur une autre pour placer ce chapitre juste avant.'),
        for (final MapEntry(key: parent, value: liste) in groupes.entries) ...[
          if (parent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Text(
                widget.projet.livres.where((l) => l.chemin == parent).firstOrNull?.titre ?? parent,
                style: theme.textTheme.titleMedium,
              ),
            ),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (i, s) in liste.indexed)
              _cible(s.chapitre.chemin, parent, i, _carte(context, s, chapitreSeul: true)),
          ]),
        ],
      ]);
    }
    final parChapitre = <String, List<ScenePlan>>{};
    for (final s in scenes) {
      parChapitre.putIfAbsent(s.chapitre.chemin, () => []).add(s);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      _aide(theme, 'Glissez une carte sur une autre pour placer la scène juste avant, '
          'ou sur le titre d\'un chapitre pour la mettre à la fin de ce chapitre.'),
      for (final c in widget.projet.chapitresDuRecit) ...[
        DragTarget<String>(
          onWillAcceptWithDetails: (d) => true,
          onAcceptWithDetails: (d) => widget.onDeplacer(d.data, c.chemin, c.scenes.length),
          builder: (context, candidats, _) => Container(
            margin: const EdgeInsets.only(top: 16, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: candidats.isNotEmpty ? theme.colorScheme.primaryContainer : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Expanded(
                child: Text(enteteChapitre(widget.projet.numeroDe(c), c.titre, Reglages.instance.titresChapitre),
                    style: theme.textTheme.titleMedium),
              ),
              Text('${c.scenes.fold<int>(0, (n, s) => n + s.mots)} mots', style: theme.textTheme.labelSmall),
            ]),
          ),
        ),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (j, s) in (parChapitre[c.chemin] ?? const <ScenePlan>[]).indexed)
            _cible(s.scene.chemin, c.chemin, j, _carte(context, s)),
        ]),
      ],
    ]);
  }

  Widget _aide(ThemeData theme, String texte) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(texte, style: theme.textTheme.bodySmall),
      );

  /// Carte que l'on peut glisser, et sur laquelle on peut lâcher une autre carte.
  Widget _cible(String element, String parent, int position, Widget carte) {
    final glissable = LongPressDraggable<String>(
      data: element,
      delay: const Duration(milliseconds: 150),
      feedback: Material(elevation: 6, borderRadius: BorderRadius.circular(12), child: Opacity(opacity: .9, child: carte)),
      childWhenDragging: Opacity(opacity: .3, child: carte),
      child: carte,
    );
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != element,
      onAcceptWithDetails: (d) => widget.onDeplacer(d.data, parent, position),
      builder: (context, candidats, _) => Container(
        decoration: candidats.isEmpty
            ? null
            : BoxDecoration(
                border: Border(left: BorderSide(color: Theme.of(context).colorScheme.primary, width: 4)),
              ),
        child: glissable,
      ),
    );
  }

  Widget _carte(BuildContext context, ScenePlan s, {bool chapitreSeul = false}) {
    final theme = Theme.of(context);
    final titre = chapitreSeul
        ? enteteChapitre(s.numeroChapitre, s.chapitre.titre, Reglages.instance.titresChapitre)
        : s.scene.titre;
    final jour = s.champ('jour').isNotEmpty ? s.champ('jour') : s.champ('date');
    return SizedBox(
      width: 240,
      height: 180,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onOuvrirScene(s.scene.chemin),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PastilleStatut(s.statut),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(titre,
                      style: theme.textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              ]),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  s.apercu.isEmpty ? '(vide)' : s.apercu,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.fade,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                [
                  if (s.nomPov != null) s.nomPov!,
                  if (jour.isNotEmpty) jour,
                  '${s.scene.mots} mots',
                ].join(' · '),
                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (s.scene.etiquettes.isNotEmpty)
                Text(s.scene.etiquettes.map((e) => '#$e').join(' '),
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ tableau des scènes

  Widget _tableau(BuildContext context, List<ScenePlan> scenes) {
    final theme = Theme.of(context);
    final colonnes = [for (final c in Reglages.instance.colonnesPlan) if (colonnesDuPlan.containsKey(c)) c];
    final tries = [...scenes]..sort((a, b) {
        final r = valeurColonne(a, _tri).compareTo(valeurColonne(b, _tri));
        final r2 = r != 0 ? r : a.numero.compareTo(b.numero);
        return _croissant ? r2 : -r2;
      });
    final total = scenes.fold<int>(0, (n, s) => n + s.scene.mots);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(children: [
          Expanded(
            child: Text('${scenes.length} scènes · $total mots. Touchez un en-tête pour trier, une ligne pour ouvrir la scène.',
                style: theme.textTheme.bodySmall),
          ),
          PopupMenuButton<String>(
            tooltip: 'Colonnes affichées',
            icon: const Icon(Icons.view_column_outlined),
            itemBuilder: (_) => [
              for (final MapEntry(key: cle, value: titre) in colonnesDuPlan.entries)
                CheckedPopupMenuItem(value: cle, checked: colonnes.contains(cle), child: Text(titre)),
            ],
            onSelected: (cle) {
              Reglages.instance.modifier((r) {
                final l = [...r.colonnesPlan];
                if (!l.remove(cle)) {
                  // Rangée dans l'ordre de la liste des colonnes possibles.
                  l.add(cle);
                  final ordre = colonnesDuPlan.keys.toList();
                  l.sort((a, b) => ordre.indexOf(a).compareTo(ordre.indexOf(b)));
                }
                r.colonnesPlan = l;
              });
              setState(() {});
            },
          ),
        ]),
      ),
      Expanded(
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(8),
            child: DataTable(
              showCheckboxColumn: false,
              sortColumnIndex: colonnes.contains(_tri) ? colonnes.indexOf(_tri) : null,
              sortAscending: _croissant,
              columnSpacing: 20,
              dataRowMaxHeight: 64,
              columns: [
                for (final c in colonnes)
                  DataColumn(
                    label: Text(colonnesDuPlan[c]!),
                    numeric: c == 'mots',
                    onSort: (_, _) => setState(() {
                      _croissant = _tri == c ? !_croissant : true;
                      _tri = c;
                    }),
                  ),
              ],
              rows: [
                for (final s in tries)
                  DataRow(
                    onSelectChanged: (_) => widget.onOuvrirScene(s.scene.chemin),
                    cells: [for (final c in colonnes) DataCell(_cellule(theme, s, c))],
                  ),
              ],
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _cellule(ThemeData theme, ScenePlan s, String cle) {
    Widget texte(String t, {double largeur = 220}) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: largeur),
          child: Text(t, maxLines: 3, overflow: TextOverflow.ellipsis),
        );
    return switch (cle) {
      'chapitre' => texte(enteteChapitre(s.numeroChapitre, s.chapitre.titre, Reglages.instance.titresChapitre), largeur: 180),
      'scene' => texte(s.scene.titre, largeur: 180),
      'statut' => Row(mainAxisSize: MainAxisSize.min, children: [
          PastilleStatut(s.statut),
          const SizedBox(width: 6),
          Text(s.statut.libelle),
        ]),
      'pov' => texte(s.nomPov ?? '', largeur: 140),
      'mots' => Text('${s.scene.mots}'),
      'etiquettes' => texte(s.scene.etiquettes.map((e) => '#$e').join(' '), largeur: 160),
      'etape' => texte(nomEtape(s.meta['etape'] is String ? s.meta['etape'] as String : null) ?? '', largeur: 160),
      _ => texte(s.champ(cle)),
    };
  }
}
