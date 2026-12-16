// Réglages → Types de relations : la liste des relations proposées entre fiches,
// avec leur inverse, pour l'application ou propre au roman ouvert.
import 'package:material_ui/material_ui.dart';

import '../src/rust/api/projet.dart';
import '../stockage.dart';
import '../types_relations.dart';
import 'modeles.dart' show Portee;

class EditeurTypesRelations extends StatefulWidget {
  const EditeurTypesRelations({super.key, this.projet});
  final ProjetInfo? projet;

  @override
  State<EditeurTypesRelations> createState() => _EditeurTypesRelationsState();
}

class _Ligne {
  _Ligne(TypeRelation t)
      : nom = TextEditingController(text: t.nom),
        inverse = TextEditingController(text: t.inverse);
  final TextEditingController nom;
  final TextEditingController inverse;
  final cle = UniqueKey();
}

class _EditeurTypesRelationsState extends State<EditeurTypesRelations> {
  late Portee _portee = widget.projet == null ? Portee.application : Portee.roman;
  List<_Ligne> _lignes = [];
  bool _propreAuRoman = false;
  bool _modifie = false;
  bool _charge = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<String> _dossier() async =>
      _portee == Portee.roman ? dossierModelesRoman(widget.projet!.racine) : await dossierModelesAppli();

  Future<void> _charger() async {
    final appli = await lireTypesRelations(await dossierModelesAppli()) ?? typesRelationsParDefaut();
    final roman = widget.projet == null ? null : await lireTypesRelations(dossierModelesRoman(widget.projet!.racine));
    if (!mounted) return;
    setState(() {
      _propreAuRoman = roman != null;
      _lignes = [for (final t in (_portee == Portee.roman ? roman ?? appli : appli)) _Ligne(t)];
      _modifie = false;
      _charge = true;
    });
  }

  void _message(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _enregistrer() async {
    final types = [
      for (final l in _lignes)
        if (l.nom.text.trim().isNotEmpty) TypeRelation(l.nom.text.trim(), l.inverse.text.trim()),
    ];
    try {
      await ecrireTypesRelations(await _dossier(), types);
      _message(_portee == Portee.roman ? 'Types de relations enregistrés pour ce roman.' : "Types de relations de l'application enregistrés.");
      await _charger();
    } catch (e) {
      _message('Erreur : $e');
    }
  }

  Future<void> _revenir() async {
    if (_portee == Portee.roman) {
      await supprimerTypesRelations(dossierModelesRoman(widget.projet!.racine));
      _message("Ce roman utilise de nouveau la liste de l'application.");
    } else {
      await ecrireTypesRelations(await dossierModelesAppli(), typesRelationsParDefaut());
      _message('Liste de base rétablie.');
    }
    await _charger();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!_charge) return const Center(child: CircularProgressIndicator());
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (widget.projet != null) ...[
            SegmentedButton<Portee>(
              segments: const [
                ButtonSegment(value: Portee.application, label: Text('Application'), icon: Icon(Icons.apps)),
                ButtonSegment(value: Portee.roman, label: Text('Ce roman'), icon: Icon(Icons.menu_book)),
              ],
              selected: {_portee},
              onSelectionChanged: (s) {
                _portee = s.first;
                _charger();
              },
            ),
            const SizedBox(height: 12),
          ],
          Text(
            _portee == Portee.application
                ? 'Relations proposées quand vous reliez deux fiches, dans tous vos romans. '
                    "L'inverse s'affiche dans l'autre fiche : si Alice est « parent de » Jean, la fiche de Jean indique « enfant de Alice ». "
                    'On peut toujours taper une autre relation.'
                : _propreAuRoman
                    ? "Ce roman a sa propre liste, qui remplace celle de l'application."
                    : "Ce roman utilise la liste de l'application. En l'enregistrant ici, vous créez une liste propre à ce roman.",
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text('Relation', style: theme.textTheme.labelLarge)),
            const SizedBox(width: 12),
            Expanded(child: Text("Vue depuis l'autre fiche (inverse)", style: theme.textTheme.labelLarge)),
            const SizedBox(width: 48),
          ]),
          const SizedBox(height: 6),
          for (final (i, l) in _lignes.indexed)
            Padding(
              key: l.cle,
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: l.nom,
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: 'ex. parent de'),
                    onChanged: (_) => setState(() => _modifie = true),
                  ),
                ),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.swap_horiz, size: 18)),
                Expanded(
                  child: TextField(
                    controller: l.inverse,
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: 'ex. enfant de'),
                    onChanged: (_) => setState(() => _modifie = true),
                  ),
                ),
                IconButton(
                  tooltip: 'Supprimer',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _lignes.removeAt(i);
                    _modifie = true;
                  }),
                ),
              ]),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _lignes.add(_Ligne(TypeRelation('')));
                _modifie = true;
              }),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter un type de relation'),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _modifie || (_portee == Portee.roman && !_propreAuRoman) ? _enregistrer : null,
              icon: const Icon(Icons.save_outlined),
              label: Text(_portee == Portee.roman ? 'Enregistrer pour ce roman' : 'Enregistrer'),
            ),
            if (_portee == Portee.roman && _propreAuRoman)
              OutlinedButton(onPressed: _revenir, child: const Text("Revenir à la liste de l'application")),
            if (_portee == Portee.application)
              OutlinedButton(onPressed: _revenir, child: const Text('Rétablir la liste de base')),
          ]),
        ]),
      ),
    );
  }
}
