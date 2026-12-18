// Éléments supprimés d'un roman (scènes, chapitres, regroupements, fiches) : les remettre
// dans le roman ou les effacer pour de bon.
import 'package:material_ui/material_ui.dart';

import '../romans.dart';

/// Ouvre la liste ; renvoie true si un élément a été remis dans le roman.
Future<bool> ouvrirElementsSupprimes(BuildContext context, String racine) async =>
    await showDialog<bool>(context: context, builder: (_) => _Dialogue(racine: racine)) ?? false;

class _Dialogue extends StatefulWidget {
  const _Dialogue({required this.racine});
  final String racine;

  @override
  State<_Dialogue> createState() => _DialogueState();
}

class _DialogueState extends State<_Dialogue> {
  List<ElementSupprime>? _elements;
  bool _restaure = false;
  String? _message;

  static const _noms = {'scene': 'Scène', 'chapitre': 'Chapitre', 'groupe': 'Regroupement', 'fiche': 'Fiche'};
  static const _icones = {
    'scene': Icons.description_outlined,
    'chapitre': Icons.folder_outlined,
    'groupe': Icons.collections_bookmark_outlined,
    'fiche': Icons.badge_outlined,
  };

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final l = await listerElementsSupprimes(widget.racine);
    if (mounted) setState(() => _elements = l);
  }

  String _date(String d) {
    final p = d.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : d;
  }

  Future<void> _restaurer(ElementSupprime e) async {
    try {
      final chemin = await restaurerElement(widget.racine, e);
      _restaure = true;
      _message = chemin == e.chemin ? '« ${e.titre} » est revenu à sa place.' : '« ${e.titre} » est revenu dans le roman ($chemin).';
    } catch (err) {
      _message = 'Restauration impossible : $err';
    }
    await _charger();
  }

  Future<void> _effacer(ElementSupprime e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Effacer « ${e.titre} » pour de bon ?'),
        content: const Text('Il ne pourra plus être restauré.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Effacer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await effacerElement(e);
    } catch (_) {}
    _message = null;
    await _charger();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = _elements;
    return AlertDialog(
      title: const Text('Éléments supprimés'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Scènes, chapitres et fiches supprimés de ce roman sur cet appareil. '
            '« Restaurer » les remet à leur place (une scène dont le chapitre a disparu va dans le dernier chapitre).',
            style: theme.textTheme.bodySmall,
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_message!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary)),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: l == null
                ? const Center(child: CircularProgressIndicator())
                : l.isEmpty
                    ? const Center(child: Text('Aucun élément supprimé.'))
                    : ListView(children: [
                        for (final e in l)
                          ListTile(
                            dense: true,
                            leading: Icon(_icones[e.genre]),
                            title: Text(e.titre),
                            subtitle: Text('${_noms[e.genre]} · supprimé le ${_date(e.date)}'),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              TextButton.icon(
                                onPressed: () => _restaurer(e),
                                icon: const Icon(Icons.restore, size: 18),
                                label: const Text('Restaurer'),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_forever_outlined),
                                tooltip: 'Effacer pour de bon',
                                onPressed: () => _effacer(e),
                              ),
                            ]),
                          ),
                      ]),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, _restaure), child: const Text('Fermer'))],
    );
  }
}
