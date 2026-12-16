import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../reglages.dart';
import '../synchro.dart';
import '../src/rust/api/projet.dart';
import '../src/rust/api/idees.dart' show listerRelations, RelationInfo;
import '../stockage.dart';
import '../types_relations.dart';
import 'chronologie.dart' show AnnuaireFiches;
import 'editeur.dart' show imageDuProjet;

/// Formulaire d'une fiche, généré à partir de son modèle (`modeles/<type>.schema.json`).
class FormulaireFiche extends StatefulWidget {
  const FormulaireFiche({super.key, required this.projet, required this.chemin, required this.onModifie, this.onOuvrirFiche});
  final ProjetInfo projet;
  final String chemin;
  final VoidCallback onModifie;
  final void Function(String chemin)? onOuvrirFiche;

  @override
  State<FormulaireFiche> createState() => _FormulaireFicheState();
}

class _FormulaireFicheState extends State<FormulaireFiche> {
  Map<String, dynamic> _meta = {};
  final _notes = TextEditingController();
  final Map<String, TextEditingController> _champsTexte = {};
  bool _charge = false;
  bool _modifie = false;
  String? _erreur;
  Timer? _minuterie;

  /// Onglet affiché, quand le modèle en définit.
  int _onglet = 0;
  List<RelationInfo> _toutesRelations = [];
  List<TypeRelation> _types = typesRelationsParDefaut();

  TypeFicheInfo? get _type =>
      widget.projet.typesFiches.where((t) => widget.chemin.startsWith('fiches/${t.id}/')).firstOrNull;
  late final Modele? _modele = _type == null ? null : Modele.depuisJson(_type!.modeleJson);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final d = await lireDocument(racine: widget.projet.racine, chemin: widget.chemin);
      _meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
      _notes.text = d.corps;
      setState(() => _charge = true);
      final r = await listerRelations(dossier: widget.projet.racine, modelesAppli: await dossierModelesAppli());
      final types = await typesRelations(widget.projet.racine);
      if (mounted) {
        setState(() {
          _toutesRelations = r;
          _types = types;
        });
      }
    } catch (e) {
      setState(() => _erreur = '$e');
    }
  }

  TextEditingController _controleurTexte(String cle) => _champsTexte.putIfAbsent(
        cle,
        () => TextEditingController(text: _meta[cle] == null ? '' : '${_meta[cle]}'),
      );

  void _changer(String cle, Object? valeur) {
    setState(() {
      if (valeur == null || valeur == '') {
        _meta.remove(cle);
      } else {
        _meta[cle] = valeur;
      }
    });
    _planifier();
  }

  void _planifier() {
    _modifie = true;
    if (Reglages.instance.intervalleSauvegarde <= 0) _minuterie?.cancel();
    if (!Reglages.instance.sauvegardeAuto) return;
    if (Reglages.instance.intervalleSauvegarde > 0 && (_minuterie?.isActive ?? false)) return;
    _minuterie = Timer(Reglages.instance.delaiSauvegarde, _enregistrer);
  }

  Future<void> _enregistrer() async {
    _minuterie?.cancel();
    if (!_modifie) return;
    _modifie = false;
    try {
      await ecrireDocument(
        racine: widget.projet.racine,
        chemin: widget.chemin,
        metaJson: jsonEncode(_meta),
        corps: _notes.text,
      );
      widget.onModifie();
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  @override
  void dispose() {
    if (_modifie) suivreEnregistrement(_enregistrer());
    _minuterie?.cancel();
    _notes.dispose();
    for (final c in _champsTexte.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choisirImage(String cle) async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp']),
    ]);
    if (f == null) return;
    try {
      _changer(cle, await importerMedia(racine: widget.projet.racine, source: f.path));
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Widget _champ(Champ champ) {
    final valeur = _meta[champ.cle];
    if (champ.estImage) {
      final src = valeur is String && valeur.isNotEmpty ? valeur : null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(champ.titre, style: Theme.of(context).textTheme.labelLarge),
        if (champ.description.isNotEmpty) Text(champ.description, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
          if (src != null)
            FutureBuilder(
              future: imageDuProjet(widget.projet.racine, src),
              builder: (context, s) => s.hasData
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(s.data!, height: 200, fit: BoxFit.cover),
                    )
                  : const SizedBox(width: 120, height: 120),
            ),
          OutlinedButton(onPressed: () => _choisirImage(champ.cle), child: Text(src == null ? 'Choisir une image…' : 'Changer…')),
          if (src != null) TextButton(onPressed: () => _changer(champ.cle, null), child: const Text('Retirer')),
        ]),
      ]);
    }
    final aide = champ.description.isEmpty ? null : champ.description;
    if (champ.estCase) {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(champ.titre),
        subtitle: aide == null ? null : Text(aide),
        value: valeur == true,
        onChanged: (v) => _changer(champ.cle, v == true ? true : null),
      );
    }
    if (champ.estDate) {
      final date = valeur is String ? DateTime.tryParse(valeur) : null;
      return InputDecorator(
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        child: Row(children: [
          Expanded(
            child: Text(date == null
                ? (valeur is String && valeur.isNotEmpty ? valeur : '—')
                : MaterialLocalizations.of(context).formatFullDate(date)),
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'Choisir une date',
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: date ?? DateTime.now(),
                firstDate: DateTime(1),
                lastDate: DateTime(9999),
              );
              if (d != null) {
                _changer(champ.cle, '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
              }
            },
          ),
          if (valeur != null)
            IconButton(icon: const Icon(Icons.clear), tooltip: 'Effacer', onPressed: () => _changer(champ.cle, null)),
        ]),
      );
    }
    if (champ.estChoix) {
      return DropdownButtonFormField<String>(
        initialValue: champ.choix.contains(valeur) ? valeur as String : null,
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final c in champ.choix) DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) => _changer(champ.cle, v),
      );
    }
    if (champ.estLienFiche) {
      final fiches = widget.projet.typesFiches
          .where((t) => champ.typeFicheLiee == null || t.id == champ.typeFicheLiee)
          .expand((t) => t.fiches)
          .toList();
      return DropdownButtonFormField<String>(
        initialValue: fiches.any((f) => f.chemin == valeur) ? valeur as String : null,
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final f in fiches) DropdownMenuItem(value: f.chemin, child: Text(f.nom)),
        ],
        onChanged: (v) => _changer(champ.cle, v),
      );
    }
    return TextField(
      controller: _controleurTexte(champ.cle),
      decoration: InputDecoration(labelText: champ.titre, helperText: aide, helperMaxLines: 3, border: const OutlineInputBorder()),
      keyboardType: champ.estNombre ? TextInputType.number : TextInputType.multiline,
      minLines: champ.estTexteLong ? 3 : 1,
      maxLines: champ.estTexteLong ? 8 : 1,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (t) => _changer(champ.cle, champ.estNombre ? num.tryParse(t.replaceAll(',', '.')) : t),
    );
  }

  /// Relations écrites dans cette fiche : `relations: [{fiche, type, note}]`.
  List<Map<String, dynamic>> get _relations => [
        for (final r in (_meta['relations'] as List?) ?? const [])
          if (r is Map) r.cast<String, dynamic>(),
      ];

  void _ecrireRelations(List<Map<String, dynamic>> v) => _changer('relations', v.isEmpty ? null : v);

  Future<void> _editerRelation([int? indice]) async {
    final liste = _relations;
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => DialogueRelation(
        projet: widget.projet,
        depuis: widget.chemin,
        initiale: indice == null ? null : liste[indice],
        natures: {
          for (final t in _types) t.nom,
          for (final r in _toutesRelations) r.nature,
          for (final r in liste) '${r['type'] ?? ''}',
        }.where((n) => n.isNotEmpty).toList(),
      ),
    );
    if (r == null) return;
    indice == null ? liste.add(r) : liste[indice] = r;
    _ecrireRelations(liste);
  }

  Widget _sectionRelations(ThemeData theme) {
    final annuaire = AnnuaireFiches(widget.projet);
    final liste = _relations;
    final entrantes = _toutesRelations.where((r) => r.vers == widget.chemin && r.de != widget.chemin).toList();
    final nomIci = (_meta['nom'] as String?) ?? 'cette fiche';
    Widget lien(String chemin) => InkWell(
          onTap: widget.onOuvrirFiche == null ? null : () => widget.onOuvrirFiche!(chemin),
          child: Text(annuaire.nom(chemin), style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Relations', style: theme.textTheme.titleMedium)),
        TextButton.icon(onPressed: () => _editerRelation(), icon: const Icon(Icons.add_link), label: const Text('Ajouter une relation')),
      ]),
      if (liste.isEmpty && entrantes.isEmpty)
        Text('Aucune relation. Exemple : « sœur de » Jean, « habite à » Le port.', style: theme.textTheme.bodySmall),
      for (final (i, r) in liste.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(AnnuaireFiches.icone(annuaire.fiches['${r['fiche']}']?.typeId ?? '')),
          title: Wrap(spacing: 6, children: [Text('${r['type'] ?? ''}'), lien('${r['fiche']}')]),
          subtitle: '${r['note'] ?? ''}'.isEmpty ? null : Text('${r['note']}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit_outlined), onPressed: () => _editerRelation(i)),
            IconButton(
              tooltip: 'Retirer',
              icon: const Icon(Icons.link_off),
              onPressed: () => _ecrireRelations(liste..removeAt(i)),
            ),
          ]),
        ),
      if (entrantes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Indiquées dans d\'autres fiches', style: theme.textTheme.labelLarge),
        for (final r in entrantes)
          if (inverseDe(r.nature, _types) case final inverse?)
            // Inverse connu : « enfant de Jean » plutôt que « Jean parent de Alice ».
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(AnnuaireFiches.icone(annuaire.fiches[r.de]?.typeId ?? '')),
              title: Wrap(spacing: 6, children: [Text(inverse), lien(r.de)]),
              subtitle: Text([if (r.note.isNotEmpty) r.note, 'indiqué dans la fiche de ${annuaire.nom(r.de)}'].join(' · ')),
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(AnnuaireFiches.icone(annuaire.fiches[r.de]?.typeId ?? '')),
              title: Wrap(spacing: 6, children: [lien(r.de), Text(r.nature), Text(nomIci)]),
              subtitle: r.note.isEmpty ? null : Text(r.note),
            ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    if (!_charge) return const Center(child: CircularProgressIndicator());
    final modele = _modele;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(children: [
              Expanded(child: Text((modele?.titreSingulier ?? 'Fiche').toUpperCase(), style: theme.textTheme.labelMedium)),
              if (!Reglages.instance.sauvegardeAuto)
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await _enregistrer();
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Enregistrer'),
                ),
            ]),
            const SizedBox(height: 16),
            // Les relations d'abord : elles se voient sans faire défiler la fiche.
            Card.outlined(
              margin: EdgeInsets.zero,
              child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 8), child: _sectionRelations(theme)),
            ),
            const SizedBox(height: 20),
            if (modele != null && modele.onglets.isNotEmpty) ...[
              DefaultTabController(
                length: modele.onglets.length,
                initialIndex: _onglet.clamp(0, modele.onglets.length - 1),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  onTap: (i) => setState(() => _onglet = i),
                  tabs: [for (final o in modele.onglets) Tab(text: o)],
                ),
              ),
              const SizedBox(height: 20),
              for (final champ in modele.champsDe(modele.onglets[_onglet.clamp(0, modele.onglets.length - 1)])) ...[
                _champ(champ),
                const SizedBox(height: 16),
              ],
            ] else if (modele != null)
              for (final champ in modele.champs) ...[_champ(champ), const SizedBox(height: 16)],
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes libres', border: OutlineInputBorder(), alignLabelWithHint: true),
              minLines: 6,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _planifier(),
            ),
            const SizedBox(height: 16),
            Text(
              _type?.source == 'roman'
                  ? 'Les champs viennent du modèle propre à ce roman. Pour les changer : bouton ⚙ Réglages, onglet « Modèles de fiches ».'
                  : "Les champs viennent du modèle de l'application. Pour les changer : bouton ⚙ Réglages, onglet « Modèles de fiches ».",
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Fenêtre d'une relation. Sans [depuis], on choisit aussi la fiche de départ ;
/// elle est alors renvoyée sous la clé `de`.
class DialogueRelation extends StatefulWidget {
  const DialogueRelation({super.key, required this.projet, this.depuis, required this.natures, this.initiale});
  final ProjetInfo projet;
  final String? depuis;
  final List<String> natures;
  final Map<String, dynamic>? initiale;

  @override
  State<DialogueRelation> createState() => DialogueRelationState();
}

class DialogueRelationState extends State<DialogueRelation> {
  late String? _fiche = widget.initiale?['fiche'] as String?;
  late String? _de = widget.depuis ?? widget.initiale?['de'] as String?;
  late final _nature = TextEditingController(text: '${widget.initiale?['type'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.initiale?['note'] ?? ''}');

  void _valider() {
    if (_de == null || _fiche == null || _fiche == _de || _nature.text.trim().isEmpty) return;
    Navigator.of(context).pop(<String, dynamic>{
      if (widget.depuis == null) 'de': _de,
      'fiche': _fiche,
      'type': _nature.text.trim(),
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final annuaire = AnnuaireFiches(widget.projet);
    final toutes = annuaire.fiches.entries.toList()
      ..sort((a, b) => a.value.nom.toLowerCase().compareTo(b.value.nom.toLowerCase()));
    final fiches = toutes.where((e) => e.key != _de).toList();
    DropdownMenuItem<String> entree(MapEntry<String, ({String nom, String type, String typeId})> e) => DropdownMenuItem(
          value: e.key,
          child: Row(children: [
            Icon(AnnuaireFiches.icone(e.value.typeId), size: 18),
            const SizedBox(width: 8),
            Text(e.value.nom),
            const SizedBox(width: 6),
            Text('(${e.value.type})', style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
    return AlertDialog(
      title: Text(widget.initiale == null ? 'Nouvelle relation' : 'Relation'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.depuis == null) ...[
            DropdownButtonFormField<String>(
              initialValue: _de,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Qui (ou quoi)'),
              items: [for (final e in toutes) entree(e)],
              onChanged: (v) => setState(() => _de = v),
            ),
            const SizedBox(height: 12),
          ],
          Autocomplete<String>(
            initialValue: _nature.value,
            optionsBuilder: (v) {
              final q = simplifierTexte(v.text.trim());
              return widget.natures.where((n) => simplifierTexte(n).contains(q));
            },
            onSelected: (v) => _nature.text = v,
            fieldViewBuilder: (context, c, focus, _) => TextField(
              controller: c,
              focusNode: focus,
              autofocus: true,
              onChanged: (v) => _nature.text = v,
              decoration: const InputDecoration(labelText: 'Nature du lien', helperText: 'Par exemple : sœur de, habite à, rival de'),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: fiches.any((e) => e.key == _fiche) ? _fiche : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Avec'),
            items: [for (final e in fiches) entree(e)],
            onChanged: (v) => setState(() => _fiche = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'Précision (facultatif)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _valider, child: const Text('Valider')),
      ],
    );
  }
}

/// Minuscules sans accents, pour chercher « soeur » et trouver « sœur ».
String simplifierTexte(String s) {
  const de = 'àâäáãéèêëíìîïóòôöõúùûüçÿñ';
  const vers = 'aaaaaeeeeiiiiooooouuuucyn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(c == 'œ' ? 'oe' : c == 'æ' ? 'ae' : i >= 0 ? vers[i] : c);
  }
  return b.toString();
}
