// Notes et idées d'un roman : notes rapides (dossier idees/ du roman),
// avec étiquettes, recherche, et transformation d'une idée en scène.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dictee.dart';
import '../src/rust/api/idees.dart';
import '../src/rust/api/projet.dart';

String _maintenant() {
  final t = DateTime.now();
  String d(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${d(t.month)}-${d(t.day)} ${d(t.hour)}:${d(t.minute)}:${d(t.second)}';
}

/// Les mots précédés de # dans le texte deviennent des étiquettes.
final _diese = RegExp(r'#([\p{L}\p{N}_-]+)', unicode: true);

/// Note une idée sans quitter l'écran en cours (bouton ampoule de l'interface compacte).
Future<void> noterIdeeRapide(BuildContext context, String racine) async {
  final saisie = TextEditingController();
  final texte = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Une note, une idée', style: Theme.of(c).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: saisie,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Un mot précédé de # devient une étiquette (#intrigue)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Noter'),
            onPressed: () => Navigator.pop(c, saisie.text.trim()),
          ),
        ),
      ]),
    ),
  );
  saisie.dispose();
  if (texte == null || texte.isEmpty) return;
  await creerIdee(racine: racine, titre: '', texte: texte, etiquettes: etiquettesDe(texte), cree: _maintenant());
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Idée notée dans « Notes et idées ».')));
  }
}

List<String> etiquettesDe(String texte) => {for (final m in _diese.allMatches(texte)) m.group(1)!.toLowerCase()}.toList();

class EcranIdees extends StatefulWidget {
  const EcranIdees({super.key, required this.projet, required this.onOuvrirScene, required this.onModifie});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;
  final Future<void> Function() onModifie;

  @override
  State<EcranIdees> createState() => _EcranIdeesState();
}

class _EcranIdeesState extends State<EcranIdees> {
  List<IdeeInfo>? _idees;
  String? _erreur;
  final _saisie = TextEditingController();
  final _recherche = TextEditingController();
  String? _etiquette;

  late final Dictee _dictee = Dictee(
    onTexte: (t) {
      final avant = _saisie.text;
      _saisie.text = avant.isEmpty || avant.endsWith(' ') || avant.endsWith('\n') ? '$avant$t' : '$avant $t';
      _saisie.selection = TextSelection.collapsed(offset: _saisie.text.length);
    },
    onProvisoire: (_) {},
    onEtat: (active, erreur) {
      if (!mounted) return;
      setState(() => _dicteeActive = active);
      if (erreur != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(erreur)));
    },
  );
  bool _dicteeActive = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    if (_dicteeActive) _dictee.arreter();
    _saisie.dispose();
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final v = await listerIdees(racine: widget.projet.racine);
      if (mounted) setState(() => _idees = v);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Future<void> _noter() async {
    final texte = _saisie.text.trim();
    if (texte.isEmpty) return;
    if (_dicteeActive) await _dictee.arreter();
    try {
      await creerIdee(
        racine: widget.projet.racine,
        titre: '',
        texte: texte,
        etiquettes: {...etiquettesDe(texte), ?_etiquette}.toList(),
        cree: _maintenant(),
      );
      _saisie.clear();
      await _charger();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  Future<void> _ouvrir(IdeeInfo idee) async {
    final r = await showDialog<Object>(
      context: context,
      builder: (_) => _DialogueIdee(projet: widget.projet, idee: idee),
    );
    if (r == null) return;
    await _charger();
    if (r is String) {
      await widget.onModifie();
      widget.onOuvrirScene(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    final idees = _idees;
    if (idees == null) return const Center(child: CircularProgressIndicator());
    final toutes = {for (final i in idees) ...i.etiquettes}.toList()..sort();
    final q = _recherche.text.trim().toLowerCase();
    final visibles = idees
        .where((i) => _etiquette == null || i.etiquettes.contains(_etiquette))
        .where((i) => q.isEmpty || '${i.titre}\n${i.texte}\n${i.etiquettes.join(' ')}'.toLowerCase().contains(q))
        .toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Text('Notes et idées', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Notez une idée ou une note en vrac. Un mot précédé de # devient une étiquette (#intrigue, #alice). '
            'Touchez une idée pour la compléter ou en faire une scène.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter, control: true): _noter,
            },
            child: TextField(
              controller: _saisie,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Une note, une idée ? Tapez-la ici…',
                border: const OutlineInputBorder(),
                suffixIcon: Dictee.disponibleSurCettePlateforme
                    ? IconButton(
                        tooltip: 'Dicter',
                        icon: Icon(_dicteeActive ? Icons.mic : Icons.mic_none, color: _dicteeActive ? theme.colorScheme.error : null),
                        onPressed: _dictee.basculer,
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _recherche,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Rechercher',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _noter,
              icon: const Icon(Icons.lightbulb_outline),
              label: Text(Platform.isAndroid ? 'Noter' : 'Noter (Ctrl+Entrée)'),
            ),
          ]),
          if (toutes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in toutes)
                FilterChip(
                  label: Text('#$e'),
                  selected: _etiquette == e,
                  showCheckmark: false,
                  onSelected: (oui) => setState(() => _etiquette = oui ? e : null),
                ),
            ]),
          ],
          const SizedBox(height: 16),
          if (visibles.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(idees.isEmpty ? 'Aucune note pour l\'instant.' : 'Aucune idée ne correspond.', textAlign: TextAlign.center),
            ),
          LayoutBuilder(builder: (context, c) {
            final colonnes = (c.maxWidth / 300).floor().clamp(1, 3);
            final largeur = (c.maxWidth - (colonnes - 1) * 12) / colonnes;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              for (final i in visibles) SizedBox(width: largeur, child: _CarteIdee(idee: i, onTap: () => _ouvrir(i))),
            ]);
          }),
        ]),
      ),
    );
  }
}

class _CarteIdee extends StatelessWidget {
  const _CarteIdee({required this.idee, required this.onTap});
  final IdeeInfo idee;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.55),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (idee.titre.isNotEmpty)
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(idee.titre, style: theme.textTheme.titleMedium)),
            Text(idee.texte, maxLines: 8, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final e in idee.etiquettes)
                Text('#$e', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary)),
              Text(idee.cree.length > 16 ? idee.cree.substring(0, 16) : idee.cree, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.outline)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Compléter une idée, la supprimer ou en faire une scène.
/// Renvoie true si l'idée a changé, ou le chemin de la scène créée.
class _DialogueIdee extends StatefulWidget {
  const _DialogueIdee({required this.projet, required this.idee});
  final ProjetInfo projet;
  final IdeeInfo idee;

  @override
  State<_DialogueIdee> createState() => _DialogueIdeeState();
}

class _DialogueIdeeState extends State<_DialogueIdee> {
  late final _titre = TextEditingController(text: widget.idee.titre);
  late final _etiquettes = TextEditingController(text: widget.idee.etiquettes.join(', '));
  late final _texte = TextEditingController(text: widget.idee.texte);
  late String? _chapitre = widget.projet.chapitres.firstOrNull?.chemin;

  String get _fichier =>
      '${widget.projet.racine}${Platform.pathSeparator}${widget.idee.chemin.replaceAll('/', Platform.pathSeparator)}';

  List<String> get _listeEtiquettes => {
        ..._etiquettes.text.split(',').map((e) => e.trim().replaceFirst('#', '').toLowerCase()).where((e) => e.isNotEmpty),
        ...etiquettesDe(_texte.text),
      }.toList();

  Future<void> _enregistrer() async {
    final d = await lireDocument(racine: widget.projet.racine, chemin: widget.idee.chemin);
    final meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>()
      ..['titre'] = _titre.text.trim()
      ..['etiquettes'] = _listeEtiquettes;
    await ecrireDocument(
      racine: widget.projet.racine,
      chemin: widget.idee.chemin,
      metaJson: jsonEncode(meta),
      corps: _texte.text.trim().isEmpty ? '' : '${_texte.text.trim()}\n',
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _supprimer() async {
    await File(_fichier).delete();
    if (mounted) Navigator.of(context).pop(true);
  }

  /// Crée une scène à la fin du chapitre choisi, avec le texte de l'idée, et retire l'idée.
  Future<void> _versScene() async {
    final chap = _chapitre;
    if (chap == null) return;
    final titre = _titre.text.trim().isNotEmpty
        ? _titre.text.trim()
        : _texte.text.trim().split(RegExp(r'\s+')).take(6).join(' ');
    final scene = await creerScene(racine: widget.projet.racine, chapitre: chap, titre: titre.isEmpty ? 'Nouvelle scène' : titre);
    final d = await lireDocument(racine: widget.projet.racine, chemin: scene);
    final texte = _texte.text.trim().replaceAll(_diese, '').replaceAll(RegExp(r'[ \t]+'), ' ').trim();
    await ecrireDocument(racine: widget.projet.racine, chemin: scene, metaJson: d.metaJson, corps: texte.isEmpty ? '' : '$texte\n');
    await File(_fichier).delete();
    if (mounted) Navigator.of(context).pop(scene);
  }

  @override
  Widget build(BuildContext context) {
    final chapitres = widget.projet.chapitres;
    return AlertDialog(
      title: const Text('Idée'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _titre, decoration: const InputDecoration(labelText: 'Titre (facultatif)')),
            const SizedBox(height: 8),
            TextField(
              controller: _texte,
              minLines: 4,
              maxLines: 12,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Idée', alignLabelWithHint: true),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _etiquettes,
              decoration: const InputDecoration(labelText: 'Étiquettes', helperText: 'Séparées par des virgules : intrigue, alice'),
            ),
            if (chapitres.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(children: [
                const Text('En faire une scène dans '),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _chapitre,
                    items: [
                      for (final (i, c) in chapitres.indexed) DropdownMenuItem(value: c.chemin, child: Text('${i + 1}. ${c.titre}')),
                    ],
                    onChanged: (v) => setState(() => _chapitre = v),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(onPressed: _versScene, icon: const Icon(Icons.post_add), label: const Text('Créer la scène')),
              ]),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton.icon(onPressed: _supprimer, icon: const Icon(Icons.delete_outline), label: const Text('Supprimer')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _enregistrer, child: const Text('Enregistrer')),
      ],
    );
  }
}
