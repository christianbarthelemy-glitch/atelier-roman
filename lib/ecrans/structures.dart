// Structures du manuscrit : l'auteur choisit les niveaux au-dessus du chapitre
// (Livre, Tome > Partie, Acte…) et si les chapitres se divisent en scènes, pour
// l'application et pour chaque roman.
import 'package:material_ui/material_ui.dart';

import '../reglages.dart';

/// Fenêtre de création ou de modification d'une structure.
Future<Niveaux?> demanderStructure(BuildContext context, {Niveaux? initiale}) => showDialog<Niveaux>(
      context: context,
      builder: (_) => _DialogueStructure(initiale: initiale),
    );

class _DialogueStructure extends StatefulWidget {
  const _DialogueStructure({this.initiale});
  final Niveaux? initiale;

  @override
  State<_DialogueStructure> createState() => _DialogueStructureState();
}

class _DialogueStructureState extends State<_DialogueStructure> {
  late final _texte = TextEditingController(text: regroupements(widget.initiale ?? const []).join(' > '));
  late bool _scenes = !sansScenes(widget.initiale ?? const []);

  @override
  void dispose() {
    _texte.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final niveaux = structureDe(lireNiveaux(_texte.text), scenes: _scenes);
    return AlertDialog(
      title: Text(widget.initiale == null ? 'Nouvelle structure' : 'Modifier la structure'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'Tapez les niveaux qui regroupent les chapitres, du plus grand au plus petit, séparés par « > ». '
            'Le chapitre est toujours là, en dessous ; il peut se diviser en scènes ou non.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _texte,
            autofocus: true,
            onChanged: (t) => setState(() {
              if (texteSansScenes(t)) _scenes = false;
            }),
            onSubmitted: (_) => Navigator.of(context).pop(niveaux),
            decoration: const InputDecoration(
              labelText: 'Niveaux au-dessus du chapitre',
              hintText: 'Ex. : Tome > Partie',
              helperText: 'Laissez vide pour commencer au chapitre.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _scenes,
            onChanged: (v) => setState(() => _scenes = v ?? true),
            title: const Text('Les chapitres se divisent en scènes'),
            subtitle: const Text('Décochez pour écrire directement dans chaque chapitre.'),
          ),
          const SizedBox(height: 16),
          Text('Résultat', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(nomStructure(niveaux), style: theme.textTheme.titleMedium),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.of(context).pop(niveaux), child: const Text('Valider')),
      ],
    );
  }
}

/// Ajoute une structure à la liste des réglages si elle n'y est pas.
void retenirStructure(Niveaux n) {
  if (Reglages.instance.structures.any((s) => memesNiveaux(s, n))) return;
  Reglages.instance.modifier((r) => r.structures.add([...n]));
}

/// Section des réglages : structure par défaut, et liste des structures proposées.
class SectionStructures extends StatelessWidget {
  const SectionStructures({super.key});

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    final defaut = r.structures.indexWhere((s) => memesNiveaux(s, r.niveaux));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<int>(
        key: ValueKey('${r.structures.length}:$defaut'),
        initialValue: defaut < 0 ? null : defaut,
        decoration: const InputDecoration(labelText: 'Structure par défaut', border: OutlineInputBorder()),
        items: [
          for (final (i, s) in r.structures.indexed) DropdownMenuItem(value: i, child: Text(nomStructure(s))),
        ],
        onChanged: (i) {
          if (i != null) r.modifier((r) => r.niveaux = [...r.structures[i]]);
        },
      ),
      const SizedBox(height: 12),
      Text('Structures proposées', style: theme.textTheme.labelLarge),
      for (final (i, s) in r.structures.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.account_tree_outlined),
          title: Text(nomStructure(s)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Modifier',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final n = await demanderStructure(context, initiale: s);
                if (n == null) return;
                final defautModifie = memesNiveaux(s, r.niveaux);
                r.modifier((r) {
                  r.structures[i] = n;
                  if (defautModifie) r.niveaux = [...n];
                });
              },
            ),
            IconButton(
              tooltip: memesNiveaux(s, r.niveaux) ? 'Structure par défaut : choisissez-en une autre avant de la retirer' : 'Retirer de la liste',
              icon: const Icon(Icons.delete_outline),
              onPressed: memesNiveaux(s, r.niveaux) ? null : () => r.modifier((r) => r.structures.removeAt(i)),
            ),
          ]),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Nouvelle structure…'),
          onPressed: () async {
            final n = await demanderStructure(context);
            if (n != null) retenirStructure(n);
          },
        ),
      ),
    ]);
  }
}
