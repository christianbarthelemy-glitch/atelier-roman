// Réglages → Assistant IA → Consignes de l'IA : voir et modifier les consignes
// envoyées à l'IA pour chaque action, pour tous les romans ou pour le roman
// ouvert, revenir à celles par défaut, créer ses propres actions, exporter et
// importer ses consignes.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../ia/consignes.dart';
import '../reglages.dart';
import '../stockage.dart';
import 'liste_centree.dart';
import 'options_ia.dart';

bool get _mobile => Platform.isAndroid || Platform.isIOS;

String _nomRoman() {
  final r = Reglages.instance.racineRoman;
  if (r == null) return '';
  return r.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).last;
}

class EcranConsignesIa extends StatefulWidget {
  const EcranConsignesIa({super.key});

  static Future<void> ouvrir(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EcranConsignesIa()));

  @override
  State<EcranConsignesIa> createState() => _EcranConsignesIaState();
}

class _EcranConsignesIaState extends State<EcranConsignesIa> {
  late NiveauConsigne _niveau = NiveauConsigne.application;
  final _consignes = ConsignesIa.instance;

  @override
  void initState() {
    super.initState();
    _consignes.addListener(_change);
    dossierRomans(); // pour connaître le dossier des consignes communes
  }

  @override
  void dispose() {
    _consignes.removeListener(_change);
    super.dispose();
  }

  void _change() {
    if (mounted) setState(() {});
  }

  void _message(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _modifier(ActionConsigne a) async {
    final perso = _consignes.actionsPerso.where((p) => p.id == a.id).firstOrNull;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditeurConsigne(
        action: a,
        niveau: perso == null ? _niveau : (_consignes.niveauDeAction(a.id) ?? _niveau),
        perso: perso,
      ),
    ));
  }

  Future<void> _nouvelle() async {
    final a = ActionPerso(
      id: ActionPerso.nouvelId(),
      nom: '',
      consigne: const Consigne(
        systeme: roleAuteur,
        demande: 'Réécris ce passage au présent de l\'indicatif, sans rien changer d\'autre.[[ {format}]] {longueur}'
            '\n\nPassage :\n<<<\n{passage}\n>>>',
      ),
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditeurConsigne(action: a.commeAction, niveau: _niveau, perso: a, nouvelle: true),
    ));
  }

  Future<void> _toutRetablir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rétablir toutes les consignes ?'),
        content: Text(_niveau == NiveauConsigne.application
            ? 'Toutes les consignes reviennent à celles de Graphiarium, pour tous vos romans '
                '(sauf celles modifiées pour un roman en particulier). Vos actions personnelles restent.'
            : 'Les consignes de ce roman reviennent à celles de tous vos romans. Vos actions personnelles restent.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Rétablir')),
        ],
      ),
    );
    if (ok == true) await _consignes.toutRetablir(_niveau);
  }

  Future<void> _exporter() async {
    final texte = _consignes.exporter(_niveau);
    final date = DateTime.now().toIso8601String().substring(0, 10);
    final nom = 'consignes-ia-$date.json';
    try {
      String chemin;
      if (_mobile) {
        final d = Directory('${(await dossierRomans()).path}/${ConsignesIa.nomDossier}');
        await d.create(recursive: true);
        chemin = '${d.path}/$nom';
      } else {
        final ou = await getSaveLocation(
          suggestedName: nom,
          acceptedTypeGroups: const [XTypeGroup(label: 'Consignes (JSON)', extensions: ['json'])],
        );
        if (ou == null) return;
        chemin = ou.path.toLowerCase().endsWith('.json') ? ou.path : '${ou.path}.json';
      }
      await File(chemin).writeAsString(texte, flush: true);
      _message('Consignes exportées dans ${cheminLisible(chemin)}');
    } catch (e) {
      _message("Échec de l'export : $e");
    }
  }

  Future<void> _importer() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Consignes (JSON)', extensions: ['json'], mimeTypes: ['application/json'], uniformTypeIdentifiers: ['public.json']),
    ]);
    if (f == null) return;
    try {
      final n = await _consignes.importer(await f.readAsString(), _niveau);
      _message(n == 0 ? 'Aucune consigne dans ce fichier.' : '$n consigne${n > 1 ? 's' : ''} importée${n > 1 ? 's' : ''}.');
    } catch (e) {
      _message("Import impossible : $e");
    }
  }

  Widget _ligne(ActionConsigne a, {ActionPerso? perso}) {
    final theme = Theme.of(context);
    final ici = perso == null && _consignes.modifiee(a.id, _niveau);
    final ailleurs = perso == null &&
        _niveau == NiveauConsigne.roman &&
        !ici &&
        _consignes.modifiee(a.id, NiveauConsigne.application);
    final niveauPerso = perso == null ? null : _consignes.niveauDeAction(perso.id);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: SizedBox(
        width: 12,
        child: ici
            ? Tooltip(
                message: 'Consigne modifiée',
                child: Icon(Icons.circle, size: 10, color: theme.colorScheme.primary),
              )
            : null,
      ),
      title: Text(a.nom),
      subtitle: Text([
        a.description,
        if (ailleurs) 'Modifiée pour tous les romans',
        if (niveauPerso == NiveauConsigne.roman) 'Pour ce roman seulement',
        if (niveauPerso == NiveauConsigne.application) 'Pour tous les romans',
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (ici)
          IconButton(
            icon: const Icon(Icons.settings_backup_restore),
            tooltip: 'Rétablir la consigne par défaut',
            onPressed: () => _consignes.modifier(a.id, _niveau, null),
          ),
        if (perso != null)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Supprimer cette action',
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text('Supprimer « ${perso.nom} » ?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
                  ],
                ),
              );
              if (ok == true) await _consignes.supprimerAction(perso.id);
            },
          ),
        TextButton(onPressed: () => _modifier(a), child: const Text('Modifier')),
      ]),
      onTap: () => _modifier(a),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roman = Reglages.instance.racineRoman != null;
    if (!roman && _niveau == NiveauConsigne.roman) _niveau = NiveauConsigne.application;
    final perso = _consignes.actionsPerso;
    return Scaffold(
      appBar: AppBar(
        title: const Text("Consignes de l'IA"),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'exporter' => _exporter(),
              'importer' => _importer(),
              'retablir' => _toutRetablir(),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'exporter', child: ListTile(leading: Icon(Icons.upload_file), title: Text('Exporter ces consignes'), dense: true)),
              PopupMenuItem(value: 'importer', child: ListTile(leading: Icon(Icons.download), title: Text('Importer des consignes'), dense: true)),
              PopupMenuDivider(),
              PopupMenuItem(
                  value: 'retablir',
                  child: ListTile(leading: Icon(Icons.settings_backup_restore), title: Text('Tout rétablir'), dense: true)),
            ],
          ),
        ],
      ),
      body: ListeCentree(largeurMax: 760, padding: const EdgeInsets.all(16), children: [
        Text(
          "Chaque action de l'assistant envoie à l'IA une consigne : un rôle (« Tu es un assistant d'écriture… ») et une "
          'demande. Vous pouvez les réécrire. Les mots entre accolades, comme {passage} ou {style}, sont remplacés au moment '
          "de l'envoi par votre texte et vos réglages. Les consignes de Graphiarium restent toujours disponibles : "
          '« Rétablir » y revient.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        SegmentedButton<NiveauConsigne>(
          segments: [
            const ButtonSegment(value: NiveauConsigne.application, icon: Icon(Icons.library_books_outlined), label: Text('Tous mes romans')),
            ButtonSegment(
              value: NiveauConsigne.roman,
              enabled: roman,
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(roman ? 'Ce roman : ${_nomRoman()}' : 'Ce roman (aucun ouvert)', overflow: TextOverflow.ellipsis),
            ),
          ],
          selected: {_niveau},
          onSelectionChanged: (v) => setState(() => _niveau = v.first),
        ),
        const SizedBox(height: 4),
        Text(
          _niveau == NiveauConsigne.application
              ? 'Ces consignes servent dans tous vos romans, sur tous vos appareils (elles sont synchronisées avec vos romans).'
              : 'Ces consignes ne servent que dans ce roman, et passent avant celles de tous vos romans.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Text('Actions de Graphiarium', style: theme.textTheme.titleSmall),
        for (final a in actionsParDefaut) _ligne(a),
        const SizedBox(height: 16),
        Text('Mes actions', style: theme.textTheme.titleSmall),
        Text(
          "Vos propres boutons (« Passer au présent », « Rendre plus oral »…), appliqués au passage choisi dans l'éditeur, "
          'menu « Mes actions ».',
          style: theme.textTheme.bodySmall,
        ),
        for (final p in perso) _ligne(p.commeAction, perso: p),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(icon: const Icon(Icons.add), label: const Text('Nouvelle action'), onPressed: _nouvelle),
        ),
      ]),
    );
  }
}

/// Texte d'essai de l'aperçu.
const _passageEssai = "Marthe poussa la porte de la boutique. La cloche tinta, comme chaque matin depuis trente ans, "
    "mais cette fois personne ne l'attendait derrière le comptoir. Sur le bois ciré, une enveloppe sans timbre portait "
    'son nom, écrit d\'une main qu\'elle aurait reconnue entre mille.';

/// Modifier la consigne d'une action (ou une action personnelle).
class EditeurConsigne extends StatefulWidget {
  const EditeurConsigne({super.key, required this.action, required this.niveau, this.perso, this.nouvelle = false});
  final ActionConsigne action;
  final NiveauConsigne niveau;
  final ActionPerso? perso;
  final bool nouvelle;

  @override
  State<EditeurConsigne> createState() => _EditeurConsigneState();
}

class _EditeurConsigneState extends State<EditeurConsigne> {
  final _consignes = ConsignesIa.instance;
  late final Consigne _depart =
      widget.perso?.consigne ?? _consignes.effective(widget.action.id, n: widget.niveau) ?? widget.action.defaut;
  late final _systeme = TextEditingController(text: _depart.systeme);
  late final _demande = TextEditingController(text: _depart.demande);
  late final _nom = TextEditingController(text: widget.perso?.nom ?? '');
  final _essai = TextEditingController(text: _passageEssai);
  late bool _reglages = widget.perso?.reglages ?? widget.action.reglages;
  late NiveauConsigne _niveau = widget.niveau;
  OptionsIa _options = OptionsIa.depuisReglages();
  TextEditingController? _dernier;

  bool get _perso => widget.perso != null;

  Consigne get _actuelle => Consigne(systeme: _systeme.text, demande: _demande.text);

  /// Ce que « Rétablir » redonne : la consigne de Graphiarium, ou celle de tous les romans.
  Consigne get _reference =>
      _perso ? widget.perso!.consigne : (_consignes.reference(widget.action.id, _niveau) ?? widget.action.defaut);

  @override
  void initState() {
    super.initState();
    _dernier = _demande;
    for (final c in [_systeme, _demande, _essai, _nom]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_systeme, _demande, _essai, _nom]) {
      c.dispose();
    }
    super.dispose();
  }

  void _inserer(String balise) {
    final c = _dernier ?? _demande;
    final sel = c.selection;
    final texte = c.text;
    final debut = sel.isValid ? sel.start : texte.length;
    final fin = sel.isValid ? sel.end : texte.length;
    c.value = TextEditingValue(
      text: texte.replaceRange(debut, fin, balise),
      selection: TextSelection.collapsed(offset: debut + balise.length),
    );
  }

  List<String> get _manquantes => [
        for (final v in widget.action.obligatoires)
          if (!'${_systeme.text}\n${_demande.text}'.contains('{$v}')) v,
      ];

  List<String> get _inconnues => [
        for (final v in variablesDe(_actuelle))
          if (!variablesIa.containsKey(v)) v,
      ];

  Future<void> _enregistrer() async {
    if (_perso) {
      final nom = _nom.text.trim();
      if (nom.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Donnez un nom à l'action.")));
        return;
      }
      final a = widget.perso!;
      if (!widget.nouvelle && _niveau != widget.niveau) await _consignes.supprimerAction(a.id);
      await _consignes.enregistrerAction(
        ActionPerso(id: a.id, nom: nom, consigne: _actuelle, reglages: _reglages),
        _niveau,
      );
    } else {
      await _consignes.modifier(widget.action.id, _niveau, _actuelle);
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _retablir() {
    final r = _perso ? widget.action.defaut : (_consignes.reference(widget.action.id, _niveau) ?? widget.action.defaut);
    _systeme.text = r.systeme;
    _demande.text = r.demande;
  }

  Future<void> _comparer() async {
    final ref = _perso ? widget.perso!.consigne : (actionParDefaut(widget.action.id)?.defaut ?? widget.action.defaut);
    await showDialog<void>(
      context: context,
      builder: (c) {
        final theme = Theme.of(c);
        Widget bloc(String titre, String avant, String apres) {
          final d = differences(avant, apres);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titre, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(border: Border.all(color: theme.dividerColor), borderRadius: BorderRadius.circular(6)),
              child: SelectableText.rich(TextSpan(style: theme.textTheme.bodySmall, children: [
                for (final (t, g) in d)
                  TextSpan(
                    text: t,
                    style: switch (g) {
                      -1 => TextStyle(
                          color: theme.colorScheme.error,
                          decoration: TextDecoration.lineThrough,
                          backgroundColor: theme.colorScheme.errorContainer.withValues(alpha: 0.4)),
                      1 => TextStyle(
                          color: Colors.green.shade800, backgroundColor: Colors.green.shade100.withValues(alpha: 0.6)),
                      _ => null,
                    },
                  ),
              ])),
            ),
            const SizedBox(height: 12),
          ]);
        }

        final pareil = ref == _actuelle;
        return AlertDialog(
          title: Text(_perso ? 'Comparer à la version enregistrée' : 'Comparer à la consigne de Graphiarium'),
          content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (pareil)
                  const Text('Aucune différence.')
                else ...[
                  Text('Barré en rouge : retiré. Surligné en vert : ajouté.', style: theme.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  bloc("Rôle donné à l'IA", ref.systeme, _systeme.text),
                  bloc('Demande', ref.demande, _demande.text),
                ],
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
        );
      },
    );
  }

  Widget _champ(String titre, String aide, TextEditingController c, {int minLignes = 3}) => Focus(
        onFocusChange: (f) {
          if (f) _dernier = c;
        },
        child: TextField(
          controller: c,
          minLines: minLignes,
          maxLines: null,
          style: const TextStyle(fontSize: 14, height: 1.4),
          decoration: InputDecoration(labelText: titre, helperText: aide, helperMaxLines: 2, border: const OutlineInputBorder()),
        ),
      );

  Widget _apercu(ThemeData theme) {
    final valeurs = valeursExemple(_options, _essai.text);
    final messages = messagesDe(_actuelle, valeurs);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Aperçu', style: theme.textTheme.titleSmall),
      Text(
        "Ce que l'IA recevra, rempli avec le passage d'essai ci-dessous et les réglages choisis "
        "(rien n'est envoyé).",
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      if (widget.action.variables.contains('passage'))
        TextField(
          controller: _essai,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(labelText: "Passage d'essai (collez un paragraphe de votre roman)", border: OutlineInputBorder()),
        ),
      if (widget.action.variables.contains('style') && _reglages) ...[
        const SizedBox(height: 8),
        ReglagesRedactionIa(options: _options, compact: true, onChanged: (o) => setState(() => _options = o)),
      ],
      const SizedBox(height: 8),
      for (final m in messages)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: m.role == 'system' ? theme.colorScheme.surfaceContainerHighest : theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.role == 'system' ? "Rôle donné à l'IA" : 'Demande', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            SelectableText(m.contenu, style: theme.textTheme.bodySmall),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final manquantes = _manquantes;
    final inconnues = _inconnues;
    final modifiee = _actuelle != _reference;
    final variables = _reglages || !_perso ? widget.action.variables : widget.action.variables.where((v) => v == 'passage' || v == 'contexte');
    return Scaffold(
      appBar: AppBar(
        title: Text(_perso ? (widget.nouvelle ? 'Nouvelle action' : widget.perso!.nom) : widget.action.nom),
        actions: [
          IconButton(icon: const Icon(Icons.compare_arrows), tooltip: 'Comparer', onPressed: _comparer),
          IconButton(
            icon: const Icon(Icons.settings_backup_restore),
            tooltip: _perso ? 'Revenir au modèle de départ' : 'Rétablir la consigne par défaut',
            onPressed: _retablir,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FilledButton(onPressed: manquantes.isEmpty || _perso ? _enregistrer : null, child: const Text('Enregistrer')),
          ),
        ],
      ),
      body: ListeCentree(largeurMax: 860, padding: const EdgeInsets.all(16), children: [
        if (!_perso) Text(widget.action.description, style: theme.textTheme.bodySmall),
        if (_perso) ...[
          TextField(
            controller: _nom,
            autofocus: widget.nouvelle,
            decoration: const InputDecoration(labelText: "Nom de l'action", hintText: 'Par exemple : Passer au présent', border: OutlineInputBorder()),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Proposer les cinq réglages avant de lancer'),
            subtitle: const Text('Style, ton, format, longueur, imiter mon style'),
            value: _reglages,
            onChanged: (v) => setState(() => _reglages = v),
          ),
        ],
        const SizedBox(height: 8),
        SegmentedButton<NiveauConsigne>(
          segments: [
            const ButtonSegment(value: NiveauConsigne.application, label: Text('Pour tous mes romans')),
            ButtonSegment(
              value: NiveauConsigne.roman,
              enabled: Reglages.instance.racineRoman != null,
              label: Text(Reglages.instance.racineRoman != null ? 'Pour ce roman : ${_nomRoman()}' : 'Pour ce roman'),
            ),
          ],
          selected: {_niveau},
          onSelectionChanged: (v) => setState(() => _niveau = v.first),
        ),
        if (!_perso && _niveau != widget.niveau)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('La consigne sera enregistrée à ce niveau ; l\'autre niveau ne change pas.', style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 16),
        Text('Variables (touchez pour insérer à la position du curseur)', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in variables)
            Tooltip(
              message: variablesIa[v]?.description ?? '',
              child: ActionChip(
                label: Text('{$v}'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _inserer('{$v}'),
              ),
            ),
          Tooltip(
            message: 'Partie facultative : disparaît si une variable qu\'elle contient est vide. '
                '[[ A || B ]] donne A si ses variables ont une valeur, sinon B.',
            child: ActionChip(
              label: const Text('[[ … ]]'),
              visualDensity: VisualDensity.compact,
              onPressed: () => _inserer('[[  ]]'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        _champ("Rôle donné à l'IA (facultatif)", "Envoyé en premier, comme consigne générale (message « système »).", _systeme),
        const SizedBox(height: 12),
        _champ('Demande', 'Ce que l\'IA doit faire. Mettez {passage} là où doit aller le texte à traiter.', _demande, minLignes: 5),
        if (manquantes.isNotEmpty)
          _Alerte(
            icone: Icons.error_outline,
            couleur: theme.colorScheme.error,
            texte: 'Il manque ${manquantes.map((v) => '{$v}').join(', ')} : l\'IA ne recevrait pas le texte à traiter.',
          ),
        if (inconnues.isNotEmpty)
          _Alerte(
            icone: Icons.warning_amber,
            couleur: Colors.orange.shade800,
            texte: 'Variable inconnue : ${inconnues.map((v) => '{$v}').join(', ')}. Elle sera envoyée telle quelle.',
          ),
        if (widget.action.avertissement != null)
          _Alerte(icone: Icons.info_outline, couleur: theme.colorScheme.primary, texte: widget.action.avertissement!),
        if (modifiee && !_perso)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(Icons.circle, size: 10, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text('Modifiée (non enregistrée tant que vous n\'appuyez pas sur Enregistrer)', style: theme.textTheme.bodySmall),
            ]),
          ),
        const Divider(height: 32),
        _apercu(theme),
      ]),
    );
  }
}

class _Alerte extends StatelessWidget {
  const _Alerte({required this.icone, required this.couleur, required this.texte});
  final IconData icone;
  final Color couleur;
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 18, color: couleur),
          const SizedBox(width: 6),
          Expanded(child: Text(texte, style: TextStyle(color: couleur))),
        ]),
      );
}
