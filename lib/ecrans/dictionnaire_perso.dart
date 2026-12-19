// Liste du dictionnaire personnel : le mot, sa définition (facultative) et une case
// pour le mettre à la corbeille.
import 'package:material_ui/material_ui.dart';

import '../orthographe.dart';

class DialogueDictionnairePerso extends StatefulWidget {
  const DialogueDictionnairePerso({super.key});

  /// Ouvre la liste ; renvoie true si quelque chose a changé.
  static Future<bool> ouvrir(BuildContext context) async {
    final etroit = MediaQuery.sizeOf(context).width < 600;
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => etroit
          ? const Dialog.fullscreen(child: DialogueDictionnairePerso())
          : const Dialog(
              child: SizedBox(
                width: 760,
                height: 640,
                child: DialogueDictionnairePerso(),
              ),
            ),
    );
    return r ?? false;
  }

  @override
  State<DialogueDictionnairePerso> createState() => _DialogueDictionnairePersoState();
}

class _Ligne {
  _Ligne(this.mot, String definition) : definition = TextEditingController(text: definition), initiale = definition;
  final String mot;
  final TextEditingController definition;
  final String initiale;
  bool corbeille = false;
}

class _DialogueDictionnairePersoState extends State<DialogueDictionnairePerso> {
  List<_Ligne>? _lignes;
  final _filtre = TextEditingController();
  final _nouveau = TextEditingController();
  final Set<String> _ajoutes = {};

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final e = await Orthographe.instance.lireEntrees();
    if (mounted) setState(() => _lignes = [for (final m in e) _Ligne(m.mot, m.definition)]);
  }

  @override
  void dispose() {
    for (final l in _lignes ?? const <_Ligne>[]) {
      l.definition.dispose();
    }
    _filtre.dispose();
    _nouveau.dispose();
    super.dispose();
  }

  void _ajouter() {
    final mot = _nouveau.text.trim();
    if (mot.isEmpty) return;
    final lignes = _lignes!;
    final deja = lignes.where((l) => l.mot == mot).firstOrNull;
    setState(() {
      if (deja != null) {
        deja.corbeille = false;
      } else {
        lignes.insert(0, _Ligne(mot, ''));
        _ajoutes.add(mot);
      }
      _nouveau.clear();
    });
  }

  Future<void> _enregistrer() async {
    final lignes = _lignes ?? const <_Ligne>[];
    final corbeille = {for (final l in lignes) if (l.corbeille && !_ajoutes.contains(l.mot)) l.mot};
    final definitions = {
      for (final l in lignes)
        if (!l.corbeille && (_ajoutes.contains(l.mot) || l.definition.text.trim() != l.initiale.trim()))
          l.mot: l.definition.text,
    };
    final change = corbeille.isNotEmpty || definitions.isNotEmpty;
    if (change) await Orthographe.instance.modifier(definitions: definitions, corbeille: corbeille);
    if (mounted) Navigator.of(context).pop(change);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lignes = _lignes;
    final q = _filtre.text.trim().toLowerCase();
    final visibles = lignes == null
        ? const <_Ligne>[]
        : [
            for (final l in lignes)
              if (q.isEmpty || l.mot.toLowerCase().contains(q) || l.definition.text.toLowerCase().contains(q)) l
          ];
    final aJeter = lignes?.where((l) => l.corbeille).length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('Dictionnaire personnel${lignes == null ? '' : ' (${lignes.length} mot${lignes.length > 1 ? 's' : ''})'}',
                style: theme.textTheme.titleLarge),
          ),
          IconButton(icon: const Icon(Icons.close), tooltip: 'Fermer sans enregistrer', onPressed: () => Navigator.of(context).pop(false)),
        ]),
        Text('Partagé par tous vos appareils grâce à la synchronisation.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 260,
            child: TextField(
              controller: _filtre,
              decoration: const InputDecoration(
                  isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Chercher', border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
          SizedBox(
            width: 260,
            child: TextField(
              controller: _nouveau,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Ajouter un mot',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(icon: const Icon(Icons.add), tooltip: 'Ajouter', onPressed: _ajouter),
              ),
              onSubmitted: (_) => _ajouter(),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        DefaultTextStyle.merge(
          style: theme.textTheme.labelLarge,
          child: const Row(children: [
            Expanded(flex: 3, child: Text('Mot')),
            Expanded(flex: 5, child: Text('Définition (facultative)')),
            SizedBox(width: 72, child: Text('Corbeille', textAlign: TextAlign.center)),
          ]),
        ),
        const Divider(height: 12),
        Expanded(
          child: lignes == null
              ? const Center(child: CircularProgressIndicator())
              : visibles.isEmpty
                  ? Center(child: Text(lignes.isEmpty ? "Aucun mot ajouté pour l'instant." : 'Aucun mot ne correspond.'))
                  : ListView.separated(
                      itemCount: visibles.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final l = visibles[i];
                        final barre = l.corbeille
                            ? TextStyle(decoration: TextDecoration.lineThrough, color: theme.colorScheme.outline)
                            : null;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            Expanded(flex: 3, child: Text(l.mot, style: barre)),
                            Expanded(
                              flex: 5,
                              child: TextField(
                                controller: l.definition,
                                enabled: !l.corbeille,
                                style: barre,
                                minLines: 1,
                                maxLines: 3,
                                textCapitalization: TextCapitalization.sentences,
                                decoration: const InputDecoration(isDense: true, border: InputBorder.none, hintText: '—'),
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: Checkbox(
                                value: l.corbeille,
                                onChanged: (v) => setState(() => l.corbeille = v ?? false),
                              ),
                            ),
                          ]),
                        );
                      },
                    ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          if (aJeter > 0)
            Expanded(
              child: Text('$aJeter mot${aJeter > 1 ? 's' : ''} à mettre à la corbeille',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
            )
          else
            const Spacer(),
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
          const SizedBox(width: 8),
          FilledButton(onPressed: lignes == null ? null : _enregistrer, child: const Text('Enregistrer')),
        ]),
      ]),
    );
  }
}
