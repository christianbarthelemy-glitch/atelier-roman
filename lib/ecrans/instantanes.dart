// Fenêtre des instantanés d'une scène : en prendre un, comparer avec le texte
// actuel, restaurer, supprimer.
import 'package:material_ui/material_ui.dart';

import '../conflits.dart' show lignesDifferentes;
import '../instantanes.dart';
import '../markdown.dart' show compterMots;
import 'saisie.dart';

String dateInstantane(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year} '
    'à ${t.hour.toString().padLeft(2, '0')}h${t.minute.toString().padLeft(2, '0')}';

/// Renvoie le texte (Markdown) à restaurer, ou null.
Future<String?> ouvrirInstantanes(BuildContext context,
        {required String racine, required String scene, required String titre, required String Function() corpsActuel}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogueInstantanes(racine: racine, scene: scene, titre: titre, corpsActuel: corpsActuel),
    );

class _DialogueInstantanes extends StatefulWidget {
  const _DialogueInstantanes({required this.racine, required this.scene, required this.titre, required this.corpsActuel});
  final String racine;
  final String scene;
  final String titre;
  final String Function() corpsActuel;

  @override
  State<_DialogueInstantanes> createState() => _DialogueInstantanesState();
}

class _DialogueInstantanesState extends State<_DialogueInstantanes> {
  List<Instantane>? _liste;
  Instantane? _choisi;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({String? choisir}) async {
    final l = await listerInstantanes(widget.racine, widget.scene);
    if (!mounted) return;
    setState(() {
      _liste = l;
      _choisi = l.where((i) => i.chemin == (choisir ?? _choisi?.chemin)).firstOrNull ?? l.firstOrNull;
    });
  }

  Future<void> _prendre() async {
    final note = await demanderTexte(context,
        titre: 'Prendre un instantané', libelle: 'Note (facultative)', aide: 'Par exemple « avant de réécrire la fin ».', vide: true);
    if (note == null) return;
    final i = await prendreInstantane(widget.racine, widget.scene, widget.corpsActuel(), note: note);
    if (!mounted) return;
    if (i == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le texte est identique au dernier instantané.')));
    }
    await _charger(choisir: i?.chemin);
  }

  Future<void> _supprimer(Instantane i) async {
    await supprimerInstantane(widget.racine, i);
    if (_choisi == i) _choisi = null;
    await _charger();
  }

  Widget _colonne(String titre, String sousTitre, List<String> lignes, Set<int> diff) {
    final theme = Theme.of(context);
    final fond = theme.brightness == Brightness.dark ? const Color(0xFF5A4A00) : const Color(0xFFFFF59D);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titre, style: theme.textTheme.titleSmall),
          Text(sousTitre, style: theme.textTheme.bodySmall),
          const Divider(),
          Expanded(
            child: SingleChildScrollView(
              child: SelectionArea(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < lignes.length; i++)
                    Container(
                      color: diff.contains(i) ? fond : null,
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      child: Text(lignes[i].isEmpty ? ' ' : lignes[i]),
                    ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = _liste;
    final taille = MediaQuery.sizeOf(context);
    final etroit = taille.width < 800;
    final choisi = _choisi;
    final actuel = widget.corpsActuel();
    Widget? comparaison;
    if (choisi != null) {
      final la = choisi.corps.split('\n'), lb = actuel.split('\n');
      comparaison = Flex(
        direction: etroit ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _colonne('Instantané du ${dateInstantane(choisi.date)}', '${choisi.mots} mots${choisi.note.isEmpty ? '' : ' · ${choisi.note}'}', la,
                lignesDifferentes(la, lb)),
          ),
          const SizedBox(width: 10, height: 10),
          Expanded(child: _colonne('Texte actuel', '${compterMotsTexte(actuel)} mots', lb, lignesDifferentes(lb, la))),
        ],
      );
    }
    final liste = l == null
        ? const Center(child: CircularProgressIndicator())
        : l.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: Text("Aucun instantané pour cette scène. Prenez-en un avant une grosse réécriture : vous pourrez "
                    "toujours comparer et revenir en arrière. Graphiarium en prend aussi un automatiquement avant un "
                    "remplacement par l'IA ou un remplacement dans tout le manuscrit."),
              )
            : ListView(children: [
                for (final i in l)
                  ListTile(
                    dense: true,
                    selected: i.chemin == choisi?.chemin,
                    leading: Icon(i.auto ? Icons.history_toggle_off : Icons.camera_alt_outlined, size: 20),
                    title: Text(dateInstantane(i.date)),
                    subtitle: Text([if (i.note.isNotEmpty) i.note else if (i.auto) 'Automatique', '${i.mots} mots'].join(' · ')),
                    onTap: () => setState(() => _choisi = i),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      tooltip: 'Supprimer cet instantané',
                      onPressed: () => _supprimer(i),
                    ),
                  ),
              ]);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: 1100,
        height: taille.height * 0.85,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Instantanés : ${widget.titre}', style: theme.textTheme.titleLarge)),
              FilledButton.tonalIcon(onPressed: _prendre, icon: const Icon(Icons.camera_alt_outlined), label: const Text('Prendre un instantané')),
            ]),
            const SizedBox(height: 4),
            Text('Les passages qui diffèrent sont surlignés. Restaurer remplace le texte de la scène (Ctrl+Z annule) ; '
                "le texte actuel est d'abord gardé dans un instantané.", style: theme.textTheme.bodySmall),
            const SizedBox(height: 10),
            Expanded(
              child: etroit
                  ? Column(children: [SizedBox(height: 180, child: liste), const SizedBox(height: 8), Expanded(child: comparaison ?? const SizedBox())])
                  : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(width: 280, child: liste),
                      const VerticalDivider(),
                      Expanded(child: comparaison ?? const Center(child: Text('Choisissez un instantané.'))),
                    ]),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: choisi == null ? null : () => Navigator.pop(context, choisi.corps),
                icon: const Icon(Icons.restore),
                label: const Text('Restaurer cet instantané'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

int compterMotsTexte(String markdown) => compterMots(markdown);
