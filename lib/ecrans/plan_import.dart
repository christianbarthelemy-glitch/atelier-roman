// Aperçu du plan d'un manuscrit importé : regroupements, chapitres et scènes trouvés,
// avec le début de leur texte. L'auteur corrige avant de valider : renommer, fusionner
// avec le précédent, couper ailleurs, changer de niveau, classer hors récit.
import 'package:material_ui/material_ui.dart';

import '../import_manuscrit.dart';
import '../reglages.dart';
import 'saisie.dart';

/// Lignes du plan, à placer dans une liste qui défile.
List<Widget> lignesPlanImport(
  BuildContext context, {
  required ManuscritImporte manuscrit,
  required Niveaux structure,
  required VoidCallback onChange,
}) {
  final theme = Theme.of(context);
  final nbGroupes = regroupements(structure).length;
  final avecScenes = !sansScenes(structure);
  final lignes = <Widget>[];
  var chapitre = 0, scene = 0;
  var horsRecitCourant = false;
  for (final (i, s) in manuscrit.sections.indexed) {
    final String nomAuto;
    final IconData icone;
    double retrait;
    String? remarque;
    switch (s.genre) {
      case GenreSection.groupe:
        nomAuto = 'Regroupement';
        icone = Icons.collections_bookmark_outlined;
        retrait = 0;
        if (s.profondeur >= nbGroupes) {
          remarque = nbGroupes == 0
              ? 'Titre ignoré : la structure choisie n\'a pas de regroupement'
              : 'Titre ignoré : niveau absent de la structure choisie';
        }
        scene = 0;
      case GenreSection.chapitre:
        chapitre++;
        scene = 0;
        horsRecitCourant = s.horsRecit;
        nomAuto = 'Chapitre $chapitre';
        icone = s.horsRecit ? Icons.bookmark_border : Icons.menu_book_outlined;
        retrait = nbGroupes > 0 ? 20 : 0;
        if (s.blocs.isNotEmpty) scene++;
      case GenreSection.scene:
        scene++;
        nomAuto = avecScenes ? 'Scène $scene' : 'Séparateur';
        icone = avecScenes ? Icons.notes : Icons.more_horiz;
        retrait = (nbGroupes > 0 ? 20 : 0) + 24;
        if (!avecScenes) {
          remarque = 'Structure sans scènes : texte ajouté au chapitre, après un séparateur ⁂';
        } else if (horsRecitCourant) {
          remarque = 'Chapitre hors récit : texte réuni au chapitre';
        }
    }
    final titre = s.titre.isEmpty ? nomAuto : s.titre;
    final details = [
      if (s.genre == GenreSection.chapitre && s.horsRecit) 'hors récit',
      if (s.blocs.isNotEmpty) '${s.mots} mot${s.mots > 1 ? 's' : ''}',
      if (s.blocs.any((b) => b.commentaires.isNotEmpty)) 'commentaires',
    ].join(' · ');
    lignes.add(Padding(
      padding: EdgeInsets.only(left: retrait),
      child: ListTile(
        dense: true,
        leading: Icon(icone, size: 20),
        title: Text(
          titre,
          style: (s.genre == GenreSection.scene ? theme.textTheme.bodyMedium : theme.textTheme.titleSmall)?.copyWith(
            fontStyle: s.titre.isEmpty || remarque != null ? FontStyle.italic : null,
            color: remarque != null ? theme.colorScheme.outline : null,
          ),
        ),
        subtitle: Text(
          [
            if (details.isNotEmpty) details,
            ?remarque,
            if (s.debut.isNotEmpty) s.debut,
          ].join('\n'),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => _renommer(context, manuscrit, i, titre, onChange),
        trailing: PopupMenuButton<String>(
          tooltip: 'Corriger',
          onSelected: (v) => _action(context, manuscrit, i, v, titre, onChange),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'renommer', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Renommer'), dense: true)),
            if (i > 0)
              const PopupMenuItem(
                value: 'fusionner',
                child: ListTile(leading: Icon(Icons.merge), title: Text('Réunir au morceau précédent'), dense: true),
              ),
            if (s.blocs.length > 1)
              const PopupMenuItem(
                value: 'couper',
                child: ListTile(leading: Icon(Icons.content_cut), title: Text('Couper ailleurs…'), dense: true),
              ),
            const PopupMenuDivider(),
            if (s.genre != GenreSection.chapitre)
              const PopupMenuItem(value: 'chapitre', child: ListTile(leading: Icon(Icons.menu_book_outlined), title: Text('En faire un chapitre'), dense: true)),
            if (s.genre != GenreSection.scene)
              const PopupMenuItem(value: 'scene', child: ListTile(leading: Icon(Icons.notes), title: Text('En faire une scène'), dense: true)),
            if (s.genre != GenreSection.groupe && nbGroupes > 0)
              const PopupMenuItem(
                value: 'groupe',
                child: ListTile(leading: Icon(Icons.collections_bookmark_outlined), title: Text('En faire un regroupement'), dense: true),
              ),
            if (s.genre == GenreSection.chapitre)
              PopupMenuItem(
                value: 'hors',
                child: ListTile(
                  leading: Icon(s.horsRecit ? Icons.bookmark_added_outlined : Icons.bookmark_border),
                  title: Text(s.horsRecit ? 'Remettre dans le récit' : 'Classer hors récit'),
                  dense: true,
                ),
              ),
          ],
        ),
      ),
    ));
  }
  return lignes;
}

Future<void> _renommer(BuildContext context, ManuscritImporte m, int i, String titre, VoidCallback onChange) async {
  final t = await demanderTexte(context, titre: 'Renommer', libelle: 'Titre', valeur: titre);
  if (t == null || t.trim().isEmpty) return;
  m.sections[i].titre = t.trim();
  onChange();
}

Future<void> _action(BuildContext context, ManuscritImporte m, int i, String action, String titre, VoidCallback onChange) async {
  final s = m.sections[i];
  switch (action) {
    case 'renommer':
      return _renommer(context, m, i, titre, onChange);
    case 'fusionner':
      m.fusionner(i);
    case 'couper':
      final r = await showDialog<(int, GenreSection)>(context: context, builder: (_) => _DialogueCoupe(section: s));
      if (r == null) return;
      final premier = texteSimple(s.blocs[r.$1].texte);
      final titreLigne = r.$2 == GenreSection.chapitre && premier.length <= 60 && !RegExp(r'[.!?…»]$').hasMatch(premier);
      m.couper(i, r.$1, r.$2, titre: titreLigne ? premier : '');
      if (titreLigne) m.sections[i + 1].blocs.removeAt(0);
    case 'chapitre':
      m.changerGenre(i, GenreSection.chapitre);
      s.horsRecit = estHorsRecit(s.titre);
    case 'scene':
      m.changerGenre(i, GenreSection.scene);
    case 'groupe':
      m.changerGenre(i, GenreSection.groupe);
    case 'hors':
      s.horsRecit = !s.horsRecit;
  }
  onChange();
}

/// Choix de l'endroit où couper : un paragraphe du morceau, qui commencera la nouvelle
/// scène ou le nouveau chapitre.
class _DialogueCoupe extends StatefulWidget {
  const _DialogueCoupe({required this.section});
  final Section section;

  @override
  State<_DialogueCoupe> createState() => _DialogueCoupeState();
}

class _DialogueCoupeState extends State<_DialogueCoupe> {
  GenreSection _genre = GenreSection.scene;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocs = widget.section.blocs;
    return AlertDialog(
      title: const Text('Couper ailleurs'),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<GenreSection>(
            segments: const [
              ButtonSegment(value: GenreSection.scene, label: Text('Nouvelle scène'), icon: Icon(Icons.notes)),
              ButtonSegment(value: GenreSection.chapitre, label: Text('Nouveau chapitre'), icon: Icon(Icons.menu_book_outlined)),
            ],
            selected: {_genre},
            onSelectionChanged: (v) => setState(() => _genre = v.first),
          ),
          const SizedBox(height: 8),
          Text('Touchez le paragraphe qui commencera la nouvelle partie. '
              'Pour un chapitre, une ligne courte devient son titre.', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: blocs.length - 1,
              itemBuilder: (_, k) {
                final t = texteSimple(blocs[k + 1].texte);
                return ListTile(
                  dense: true,
                  leading: Text('${k + 2}', style: theme.textTheme.bodySmall),
                  title: Text(t.length > 220 ? '${t.substring(0, 220)}…' : t, maxLines: 3, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(context, (k + 1, _genre)),
                );
              },
            ),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler'))],
    );
  }
}

/// Résumé chiffré : chapitres, scènes, mots, images, commentaires.
String resumeImport(ManuscritImporte m, Niveaux structure) {
  final chapitres = m.chapitres(structure);
  final scenes = chapitres.fold(0, (n, c) => n + c.scenes.length);
  final images = m.sections.expand((s) => s.blocs).where((b) => b.texte.contains('](import:')).length;
  final commentaires = m.sections.expand((s) => s.blocs).fold(0, (n, b) => n + b.commentaires.length);
  final notes = m.sections.expand((s) => s.blocs).fold(0, (n, b) => n + '^['.allMatches(b.texte).length);
  String n(int v, String un, [String? plusieurs]) => '$v ${v > 1 ? (plusieurs ?? '${un}s') : un}';
  return [
    n(chapitres.length, 'chapitre'),
    if (!sansScenes(structure)) n(scenes, 'scène'),
    n(m.mots, 'mot'),
    if (images > 0) n(images, 'image'),
    if (notes > 0) n(notes, 'note'),
    if (commentaires > 0) n(commentaires, 'commentaire'),
  ].join(' · ');
}
