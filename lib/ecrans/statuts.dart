// Réglage des statuts des scènes (À écrire, Premier jet…) : pour tous les romans
// (onglet « Écriture ») ou pour le roman ouvert (onglet « Ce roman »).
import 'package:material_ui/material_ui.dart';

import '../scenes.dart';
import 'fiche_scene.dart' show PastilleStatut;

/// Liste modifiable des statuts d'un niveau : renommer, recolorer, déplacer,
/// ajouter, retirer. Chaque modification est enregistrée aussitôt.
class EditeurStatuts extends StatelessWidget {
  const EditeurStatuts({super.key, required this.niveau});
  final NiveauStatuts niveau;

  Future<void> _enregistrer(List<StatutScene> l) => Statuts.instance.enregistrer(niveau, l);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Statuts.instance,
        builder: (context, _) {
          final theme = Theme.of(context);
          final liste = Statuts.instance.de(niveau);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, s) in liste.indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: PastilleStatut(s, taille: 16),
                title: Text(s.libelle),
                subtitle: i == 0
                    ? const Text('Scènes vides sans statut')
                    : i == 1
                    ? const Text('Scènes commencées sans statut')
                    : null,
                onTap: () => _modifier(context, liste, i),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Monter',
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    onPressed: i == 0 ? null : () => _enregistrer([...liste]..insert(i - 1, liste[i])..removeAt(i + 1)),
                  ),
                  IconButton(
                    tooltip: 'Descendre',
                    icon: const Icon(Icons.arrow_downward, size: 18),
                    onPressed: i == liste.length - 1 ? null : () => _enregistrer([...liste]..insert(i + 2, liste[i])..removeAt(i)),
                  ),
                  IconButton(
                    tooltip: 'Modifier',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _modifier(context, liste, i),
                  ),
                  IconButton(
                    tooltip: 'Retirer',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: liste.length <= 1 ? null : () => _retirer(context, liste, i),
                  ),
                ]),
              ),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un statut'),
                onPressed: () => _modifier(context, liste, null),
              ),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: Text(niveau == NiveauStatuts.roman ? 'Reprendre ceux de l\'application' : 'Statuts d\'origine'),
                onPressed: () => _retablir(context),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "Renommer un statut ne touche pas aux scènes : celles qui portent l'ancien nom prennent le nouveau. "
                "Une scène dont le statut a été retiré le garde, affiché en gris, jusqu'à ce que vous lui en choisissiez un autre.",
                style: theme.textTheme.bodySmall,
              ),
            ),
          ]);
        },
      );

  Future<void> _modifier(BuildContext context, List<StatutScene> liste, int? i) async {
    final avant = i == null ? null : liste[i];
    final r = await showDialog<StatutScene>(
      context: context,
      builder: (_) => _DialogueStatut(
        statut: avant,
        autres: [for (final (j, s) in liste.indexed) if (j != i) s.libelle],
      ),
    );
    if (r == null) return;
    final l = [...liste];
    if (avant == null || i == null) {
      l.add(r);
    } else {
      // Renommé : l'ancien nom reste reconnu, pour les scènes qui le portent.
      final anciens = [
        ...avant.anciens.where((a) => cleStatut(a) != cleStatut(r.libelle)),
        if (cleStatut(avant.libelle) != cleStatut(r.libelle)) avant.libelle,
      ];
      l[i] = r.copie(anciens: anciens);
    }
    // Un nom repris par un statut n'est plus l'ancien nom d'un autre.
    final cle = cleStatut(r.libelle);
    for (final (j, s) in l.indexed) {
      if (s.libelle != r.libelle && s.anciens.any((a) => cleStatut(a) == cle)) {
        l[j] = s.copie(anciens: s.anciens.where((a) => cleStatut(a) != cle).toList());
      }
    }
    await _enregistrer(l);
  }

  Future<void> _retirer(BuildContext context, List<StatutScene> liste, int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Retirer « ${liste[i].libelle} » ?'),
        content: const Text(
            "Les scènes qui ont ce statut le gardent, affiché en gris : vous pourrez leur en choisir un autre, ou le recréer."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (ok == true) await _enregistrer([...liste]..removeAt(i));
  }

  Future<void> _retablir(BuildContext context) async {
    final roman = niveau == NiveauStatuts.roman;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(roman ? 'Reprendre les statuts de l\'application ?' : 'Revenir aux statuts d\'origine ?'),
        content: Text(roman
            ? 'Ce roman n\'aura plus de statuts propres : il suivra ceux de l\'onglet « Écriture ».'
            : 'À écrire, Premier jet, Révisé, Relu, Final. Les romans qui ont leurs propres statuts les gardent.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok == true) await Statuts.instance.enregistrer(niveau, null);
  }
}

class _DialogueStatut extends StatefulWidget {
  const _DialogueStatut({this.statut, required this.autres});
  final StatutScene? statut;
  final List<String> autres;

  @override
  State<_DialogueStatut> createState() => _DialogueStatutState();
}

class _DialogueStatutState extends State<_DialogueStatut> {
  late final _nom = TextEditingController(text: widget.statut?.libelle ?? '');
  late Color _couleur = widget.statut?.couleur ?? couleursStatuts[5];

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  String? get _erreur {
    final n = _nom.text.trim();
    if (n.isEmpty) return null;
    if (widget.autres.any((a) => cleStatut(a) == cleStatut(n))) return 'Ce statut existe déjà.';
    return null;
  }

  void _valider() {
    final n = _nom.text.trim();
    if (n.isEmpty || _erreur != null) return;
    Navigator.pop(context, StatutScene(n, _couleur, anciens: widget.statut?.anciens ?? const []));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.statut == null ? 'Nouveau statut' : 'Modifier le statut'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: _nom,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Nom', errorText: _erreur),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _valider(),
            ),
            const SizedBox(height: 16),
            Text('Couleur', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in couleursStatuts)
                InkWell(
                  onTap: () => setState(() => _couleur = c),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 3,
                        color: c.toARGB32() == _couleur.toARGB32() ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(
            onPressed: _nom.text.trim().isEmpty || _erreur != null ? null : _valider,
            child: const Text('OK'),
          ),
        ],
      );
}
