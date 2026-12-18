// Lier des fiches (personnages, lieux, objets…) à une scène ou à un événement,
// même quand le roman en compte beaucoup : recherche par nom, fiches rangées par
// type (les plus récemment modifiées d'abord), et suggestions des fiches dont le
// nom apparaît dans le texte.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'chronologie.dart' show AnnuaireFiches;

/// Petits mots qui ne suffisent pas à reconnaître une fiche (« Le port » → « port »).
const _motsVides = {'le', 'la', 'les', 'de', 'du', 'des', 'un', 'une', 'et', 'en', 'au', 'aux', 'sur', 'dans'};

String sansAccents(String s) {
  const avec = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const sans = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = avec.indexOf(c);
    b.write(i < 0 ? c : sans[i]);
  }
  return b.toString();
}

/// Mots qui désignent une fiche dans un texte : son nom entier, et chacun de ses mots
/// d'au moins 4 lettres qui n'est pas un petit mot (« Alice Morvan » → alice, morvan).
List<String> clesDeNom(String nom) {
  final n = sansAccents(nom).trim();
  final mots = n
      .split(RegExp(r"[\s'’\-]+"))
      .where((m) => m.length >= 4 && !_motsVides.contains(m))
      .toList();
  return {if (!_motsVides.contains(n)) n, ...mots}.where((m) => m.isNotEmpty).toList();
}

/// Fiches non encore liées dont le nom est cité dans [texte].
List<String> fichesCitees(AnnuaireFiches annuaire, String texte, Iterable<String> dejaLiees) {
  if (texte.trim().isEmpty) return [];
  final t = ' ${sansAccents(texte).replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), ' ')} ';
  final deja = dejaLiees.toSet();
  final sortie = <String>[];
  for (final e in annuaire.fiches.entries) {
    if (deja.contains(e.key)) continue;
    final cles = clesDeNom(e.value.nom).map((c) => c.replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), ' ').trim());
    if (cles.any((c) => c.isNotEmpty && t.contains(' $c '))) sortie.add(e.key);
  }
  sortie.sort((a, b) => annuaire.nom(a).toLowerCase().compareTo(annuaire.nom(b).toLowerCase()));
  return sortie;
}

/// Fenêtre de choix : renvoie les fiches à lier (vide ou null : rien).
Future<List<String>?> choisirFiches(
  BuildContext context, {
  required AnnuaireFiches annuaire,
  required String racine,
  required List<String> liees,
  String texte = '',
}) =>
    showDialog<List<String>>(
      context: context,
      builder: (_) => _ChoixFiches(annuaire: annuaire, racine: racine, liees: liees, texte: texte),
    );

class _ChoixFiches extends StatefulWidget {
  const _ChoixFiches({required this.annuaire, required this.racine, required this.liees, required this.texte});
  final AnnuaireFiches annuaire;
  final String racine;
  final List<String> liees;
  final String texte;

  @override
  State<_ChoixFiches> createState() => _ChoixFichesState();
}

class _ChoixFichesState extends State<_ChoixFiches> {
  final _recherche = TextEditingController();
  late final List<String> _citees = fichesCitees(widget.annuaire, widget.texte, widget.liees);

  /// Date de modification des fiches, pour montrer d'abord les plus récentes.
  late final Map<String, DateTime> _dates = {
    for (final c in widget.annuaire.fiches.keys)
      c: (() {
        try {
          return File('${widget.racine}${Platform.pathSeparator}$c').lastModifiedSync();
        } catch (_) {
          return DateTime(1970);
        }
      })(),
  };

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Widget _ligne(String chemin) {
    final f = widget.annuaire.fiches[chemin]!;
    return ListTile(
      dense: true,
      leading: Icon(AnnuaireFiches.icone(f.typeId)),
      title: Text(f.nom),
      subtitle: Text(f.type),
      onTap: () => Navigator.of(context).pop([chemin]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = sansAccents(_recherche.text.trim());
    final libres = widget.annuaire.fiches.entries
        .where((e) => !widget.liees.contains(e.key))
        .where((e) => q.isEmpty || sansAccents('${e.value.nom} ${e.value.type}').contains(q))
        .toList();
    // Rangées par type, les plus récemment modifiées d'abord.
    final parType = <String, List<String>>{};
    for (final e in libres) {
      (parType[e.value.type] ??= []).add(e.key);
    }
    for (final l in parType.values) {
      l.sort((a, b) => _dates[b]!.compareTo(_dates[a]!));
    }
    final types = parType.keys.toList()..sort();
    final citees = q.isEmpty ? _citees : const <String>[];
    return AlertDialog(
      title: const Text('Lier une fiche'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 480,
        height: 520,
        child: Column(children: [
          TextField(
            controller: _recherche,
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Chercher un nom (personnage, lieu, objet…)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (libres.length == 1) Navigator.of(context).pop([libres.first.key]);
            },
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(children: [
              if (citees.isNotEmpty) ...[
                Row(children: [
                  Expanded(child: Text('Cités dans le texte', style: theme.textTheme.titleSmall)),
                  TextButton.icon(
                    icon: const Icon(Icons.done_all),
                    label: Text(citees.length == 1 ? 'Lier' : 'Lier les ${citees.length}'),
                    onPressed: () => Navigator.of(context).pop(citees),
                  ),
                ]),
                for (final c in citees) _ligne(c),
                const Divider(),
              ],
              for (final t in types) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Text(t, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
                ),
                for (final c in parType[t]!) _ligne(c),
              ],
              if (libres.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(q.isEmpty ? 'Toutes les fiches sont déjà liées.' : 'Aucune fiche ne correspond.'),
                ),
            ]),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer'))],
    );
  }
}
