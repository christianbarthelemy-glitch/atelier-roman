// Lexique du roman : mots inventés, noms propres, termes de l'univers, avec leur
// définition. Ils sont acceptés par le correcteur. Le relevé propose les mots du
// manuscrit que le dictionnaire ne connaît pas.
import 'package:material_ui/material_ui.dart';

import '../orthographe.dart';
import '../src/rust/api/orthographe.dart' show motsInconnus;
import '../src/rust/api/projet.dart';
import 'recherche_manuscrit.dart' show texteDeScene;

class EcranLexique extends StatefulWidget {
  const EcranLexique({super.key, required this.projet});
  final ProjetInfo projet;

  @override
  State<EcranLexique> createState() => _EcranLexiqueState();
}

class _EcranLexiqueState extends State<EcranLexique> {
  List<EntreeLexique>? _mots;
  final _filtre = TextEditingController();

  /// Relevé : mot inconnu → nombre d'occurrences (null tant qu'il n'est pas fait).
  Map<String, int>? _releve;
  bool _releveEnCours = false;
  bool _toutLeReleve = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _filtre.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final m = await lireLexique(widget.projet.racine);
    if (mounted) setState(() => _mots = m);
  }

  Future<void> _enregistrer() async {
    final m = _mots!..sort((a, b) => a.mot.toLowerCase().compareTo(b.mot.toLowerCase()));
    await ecrireLexique(widget.projet.racine, m);
    await Orthographe.instance.preparer(widget.projet);
    if (mounted) setState(() {});
  }

  Future<void> _modifier(EntreeLexique? e, {String mot = ''}) async {
    final r = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _DialogueEntree(mot: e?.mot ?? mot, definition: e?.definition ?? ''),
    );
    if (r == null || r.$1.trim().isEmpty) return;
    final (m, d) = r;
    if (e == null) {
      _mots!.removeWhere((x) => x.mot.toLowerCase() == m.trim().toLowerCase());
      _mots!.add(EntreeLexique(m.trim(), d.trim()));
    } else {
      e
        ..mot = m.trim()
        ..definition = d.trim();
    }
    _releve?.remove(m.trim());
    await _enregistrer();
  }

  Future<void> _retirer(EntreeLexique e) async {
    _mots!.remove(e);
    await _enregistrer();
  }

  /// Relève les mots du manuscrit inconnus du dictionnaire (hors lexique et noms des fiches).
  Future<void> _relever() async {
    setState(() => _releveEnCours = true);
    await Orthographe.instance.preparer(widget.projet);
    final comptes = <String, int>{};
    for (final c in widget.projet.chapitres) {
      for (final s in c.scenes) {
        try {
          final doc = await lireDocument(racine: widget.projet.racine, chemin: s.chemin);
          final texte = texteDeScene(doc.corps);
          for (final m in await motsInconnus(texte: texte)) {
            final mot = texte.substring(m.debut, m.debut + m.longueur);
            comptes[mot] = (comptes[mot] ?? 0) + 1;
          }
        } catch (_) {}
      }
    }
    if (!mounted) return;
    setState(() {
      _releve = comptes;
      _releveEnCours = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mots = _mots;
    if (mots == null) return const Center(child: CircularProgressIndicator());
    final f = _filtre.text.trim().toLowerCase();
    final visibles = mots.where((e) => f.isEmpty || e.mot.toLowerCase().contains(f) || e.definition.toLowerCase().contains(f));
    final deja = {for (final e in mots) e.mot.toLowerCase()};
    final releve = (_releve?.entries.where((e) => !deja.contains(e.key.toLowerCase())).toList() ?? [])
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    final releveVisible = _toutLeReleve ? releve : releve.where((e) => e.value >= 2).toList();

    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Lexique du roman', style: theme.textTheme.headlineSmall),
        FilledButton.icon(onPressed: () => _modifier(null), icon: const Icon(Icons.add), label: const Text('Nouveau mot')),
        OutlinedButton.icon(
          onPressed: _releveEnCours ? null : _relever,
          icon: _releveEnCours
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.manage_search),
          label: const Text('Relever les mots du manuscrit'),
        ),
      ]),
      const SizedBox(height: 6),
      Text(
        "Mots inventés, noms propres, termes de votre univers, avec leur définition. Le correcteur les accepte dans "
        "ce roman. Le relevé cherche les mots que le dictionnaire ne connaît pas (ni le lexique, ni les noms des fiches).",
        style: theme.textTheme.bodySmall,
      ),
      if (_releve != null) ...[
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Relevé : ${releve.length} mot${releve.length > 1 ? 's' : ''} inconnu${releve.length > 1 ? 's' : ''}',
                    style: theme.textTheme.titleSmall)),
                FilterChip(
                  label: const Text('Aussi les mots vus une seule fois'),
                  selected: _toutLeReleve,
                  onSelected: (v) => setState(() => _toutLeReleve = v),
                ),
                IconButton(icon: const Icon(Icons.close), tooltip: 'Fermer le relevé', onPressed: () => setState(() => _releve = null)),
              ]),
              if (releveVisible.isEmpty)
                Text(releve.isEmpty ? 'Aucun mot inconnu.' : 'Les mots inconnus n\'apparaissent qu\'une fois (souvent des fautes de frappe).',
                    style: theme.textTheme.bodySmall)
              else
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final e in releveVisible.take(200))
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text('${e.key} (${e.value})'),
                      tooltip: 'Ajouter au lexique',
                      onPressed: () => _modifier(null, mot: e.key),
                    ),
                ]),
            ]),
          ),
        ),
      ],
      const SizedBox(height: 16),
      if (mots.length > 8)
        TextField(
          controller: _filtre,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Chercher dans le lexique', isDense: true),
          onChanged: (_) => setState(() {}),
        ),
      if (mots.isEmpty)
        const Padding(padding: EdgeInsets.only(top: 24), child: Text('Le lexique est vide.', textAlign: TextAlign.center))
      else
        for (final e in visibles)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.mot, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: e.definition.isEmpty ? null : Text(e.definition),
            onTap: () => _modifier(e),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Retirer du lexique', onPressed: () => _retirer(e)),
          ),
    ]);
  }
}

class _DialogueEntree extends StatefulWidget {
  const _DialogueEntree({required this.mot, required this.definition});
  final String mot;
  final String definition;

  @override
  State<_DialogueEntree> createState() => _DialogueEntreeState();
}

class _DialogueEntreeState extends State<_DialogueEntree> {
  late final _mot = TextEditingController(text: widget.mot);
  late final _definition = TextEditingController(text: widget.definition);

  @override
  void dispose() {
    _mot.dispose();
    _definition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.mot.isEmpty ? 'Nouveau mot' : 'Mot du lexique'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _mot, autofocus: widget.mot.isEmpty, decoration: const InputDecoration(labelText: 'Mot')),
            const SizedBox(height: 12),
            TextField(
              controller: _definition,
              autofocus: widget.mot.isNotEmpty,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Définition (facultative)', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, (_mot.text, _definition.text)), child: const Text('Enregistrer')),
        ],
      );
}
