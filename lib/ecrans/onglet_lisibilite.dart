// Onglet « Lisibilité » de l'analyse : indice de Kandel et Moles et longueur des
// phrases, pour le roman et chapitre par chapitre.
import 'package:material_ui/material_ui.dart';

import '../lisibilite.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'recherche_manuscrit.dart' show texteDeScene;

class OngletLisibilite extends StatefulWidget {
  const OngletLisibilite({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  @override
  State<OngletLisibilite> createState() => _OngletLisibiliteState();
}

class _OngletLisibiliteState extends State<OngletLisibilite> {
  late final Future<List<Lisibilite>> _chapitres = _mesurer();

  Future<List<Lisibilite>> _mesurer() async {
    final sortie = <Lisibilite>[];
    for (final c in widget.projet.chapitres) {
      final l = Lisibilite();
      for (final s in c.scenes) {
        try {
          final doc = await lireDocument(racine: widget.projet.racine, chemin: s.chemin);
          l.ajouter(mesurerLisibilite(texteDeScene(doc.corps)));
        } catch (_) {}
      }
      sortie.add(l);
    }
    return sortie;
  }

  static String _nombre(double v, [int decimales = 1]) => v.toStringAsFixed(decimales).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<List<Lisibilite>>(
      future: _chapitres,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final chapitres = snap.data!;
        final roman = Lisibilite();
        for (final c in chapitres) {
          roman.ajouter(c);
        }
        if (roman.mots == 0) return const Center(child: Text('Le manuscrit est vide.'));
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Le roman', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 32, runSpacing: 12, children: [
                  _chiffre(theme, _nombre(roman.indice, 0), 'indice de lisibilité (${roman.appreciation})'),
                  _chiffre(theme, _nombre(roman.motsParPhrase), 'mots par phrase en moyenne'),
                  _chiffre(theme, _nombre(roman.syllabesParMot, 2), 'syllabes par mot'),
                  _chiffre(theme, '${roman.phrasesLongues}', 'phrases de plus de 30 mots'),
                ]),
                const SizedBox(height: 12),
                Text(
                  "Indice de Kandel et Moles, l'adaptation au français de l'indice de Flesch : de 0 (très difficile) "
                  "à 100 (très facile). Il ne mesure que la longueur des phrases et des mots, pas la qualité du style : "
                  "60 à 80 correspond à la plupart des romans grand public. Les syllabes sont estimées.",
                  style: theme.textTheme.bodySmall,
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Text('Par chapitre', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              columnSpacing: 24,
              columns: const [
                DataColumn(label: Text('Chapitre')),
                DataColumn(label: Text('Indice'), numeric: true),
                DataColumn(label: Text('Appréciation')),
                DataColumn(label: Text('Mots / phrase'), numeric: true),
                DataColumn(label: Text('Phrases > 30 mots'), numeric: true),
              ],
              rows: [
                for (final (i, l) in chapitres.indexed)
                  if (l.mots > 0)
                    DataRow(
                      onSelectChanged: widget.projet.chapitres[i].scenes.isEmpty
                          ? null
                          : (_) => widget.onOuvrirScene(widget.projet.chapitres[i].scenes.first.chemin),
                      cells: [
                        DataCell(ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(
                            enteteChapitre(i + 1, widget.projet.chapitres[i].titre, Reglages.instance.titresChapitre),
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                        DataCell(Text(_nombre(l.indice, 0))),
                        DataCell(Text(l.appreciation)),
                        DataCell(Text(_nombre(l.motsParPhrase))),
                        DataCell(Text('${l.phrasesLongues}')),
                      ],
                    ),
              ],
            ),
          ),
        ]);
      },
    );
  }

  Widget _chiffre(ThemeData theme, String valeur, String libelle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(valeur, style: theme.textTheme.headlineMedium),
          Text(libelle, style: theme.textTheme.bodySmall),
        ],
      );
}
