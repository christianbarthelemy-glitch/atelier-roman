// Fenêtre « Caractères spéciaux » : majuscules accentuées, ponctuation, symboles, grec,
// styles de lettres (𝓐 𝔄 𝔸…) et casse de la sélection (« école » → « ÉCOLE »).
import 'package:material_ui/material_ui.dart';

import '../caracteres.dart';
import '../reglages.dart';

/// Ouvre la fenêtre. `selection` : le texte sélectionné dans l'éditeur (peut être vide).
/// Renvoie le texte à mettre à la place de la sélection (ou à insérer), ou null.
Future<String?> choisirCaracteres(BuildContext context, {String selection = ''}) =>
    showDialog<String>(context: context, builder: (_) => _DialogueCaracteres(selection: selection));

class _DialogueCaracteres extends StatefulWidget {
  const _DialogueCaracteres({required this.selection});
  final String selection;

  @override
  State<_DialogueCaracteres> createState() => _DialogueCaracteresState();
}

class _DialogueCaracteresState extends State<_DialogueCaracteres> {
  late final _texte = TextEditingController(text: widget.selection.trim().isEmpty ? '' : widget.selection);

  @override
  void dispose() {
    _texte.dispose();
    super.dispose();
  }

  void _choisir(String c) {
    Reglages.instance.modifier((r) {
      r.caracteresRecents = [c, ...r.caracteresRecents.where((x) => x != c)].take(24).toList();
    });
    Navigator.of(context).pop(c);
  }

  Widget _grille(List<String> caracteres) => Wrap(spacing: 4, runSpacing: 4, children: [
        for (final c in caracteres)
          Tooltip(
            message: nomsEspaces[c] ?? 'U+${c.runes.first.toRadixString(16).toUpperCase().padLeft(4, '0')}',
            child: SizedBox(
              width: nomsEspaces.containsKey(c) ? null : 40,
              height: 40,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                onPressed: () => _choisir(c),
                child: Text(nomsEspaces[c] ?? c, style: TextStyle(fontSize: nomsEspaces.containsKey(c) ? 12 : 18)),
              ),
            ),
          ),
      ]);

  Widget _styles(ThemeData theme) {
    final selection = widget.selection;
    return ListView(padding: const EdgeInsets.only(top: 12), children: [
      TextField(
        controller: _texte,
        decoration: const InputDecoration(
          labelText: 'Texte à transformer',
          hintText: 'Votre titre',
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 6),
      Text(
        'Ces lettres sont des caractères à part, pas une police : elles s\'affichent partout '
        '(titres, enseignes, effets ponctuels), mais le correcteur, la recherche et les '
        'lecteurs d\'écran ne les lisent pas comme du texte.',
        style: theme.textTheme.bodySmall,
      ),
      if (selection.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Casse de la sélection', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (nom, f) in [
            ('MAJUSCULES', enMajuscules),
            ('minuscules', enMinuscules),
            ('Début de phrase', enPhrase),
            ('Chaque Mot', enTitre),
          ])
            ActionChip(label: Text(nom), onPressed: () => Navigator.of(context).pop(f(selection))),
        ]),
      ],
      const SizedBox(height: 12),
      for (final s in stylesLettres)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(s.appliquer(_texte.text.isEmpty ? 'Votre titre 123' : _texte.text), style: const TextStyle(fontSize: 18)),
          subtitle: Text(s.nom),
          trailing: const Icon(Icons.input),
          enabled: _texte.text.isNotEmpty,
          onTap: () => Navigator.of(context).pop(s.appliquer(_texte.text)),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recents = Reglages.instance.caracteresRecents;
    final onglets = [
      if (recents.isNotEmpty) ('Récents', _grille(recents)),
      for (final f in famillesCaracteres) (f.nom, _grille(f.caracteres)),
    ];
    return AlertDialog(
      title: const Text('Caractères spéciaux'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 620,
        height: 460,
        child: DefaultTabController(
          length: onglets.length + 1,
          initialIndex: widget.selection.trim().isNotEmpty ? onglets.length : 0,
          child: Column(children: [
            TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              for (final (nom, _) in onglets) Tab(text: nom),
              const Tab(text: 'Styles de lettres'),
            ]),
            Expanded(
              child: TabBarView(children: [
                for (final (_, grille) in onglets) SingleChildScrollView(padding: const EdgeInsets.only(top: 12), child: grille),
                _styles(theme),
              ]),
            ),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer'))],
    );
  }
}
