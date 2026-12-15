import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../src/rust/api/projet.dart';
import 'editeur.dart' show imageDuProjet;

/// Formulaire d'une fiche, généré à partir de son modèle (`modeles/<type>.schema.json`).
class FormulaireFiche extends StatefulWidget {
  const FormulaireFiche({super.key, required this.projet, required this.chemin, required this.onModifie});
  final ProjetInfo projet;
  final String chemin;
  final VoidCallback onModifie;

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
    _minuterie?.cancel();
    _minuterie = Timer(const Duration(milliseconds: 600), _enregistrer);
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
    if (_modifie) _enregistrer();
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
    if (champ.choix != null) {
      return DropdownButtonFormField<String>(
        initialValue: champ.choix!.contains(valeur) ? valeur as String : null,
        decoration: InputDecoration(labelText: champ.titre, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final c in champ.choix!) DropdownMenuItem(value: c, child: Text(c)),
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
        decoration: InputDecoration(labelText: champ.titre, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final f in fiches) DropdownMenuItem(value: f.chemin, child: Text(f.nom)),
        ],
        onChanged: (v) => _changer(champ.cle, v),
      );
    }
    return TextField(
      controller: _controleurTexte(champ.cle),
      decoration: InputDecoration(labelText: champ.titre, border: const OutlineInputBorder()),
      keyboardType: champ.estNombre ? TextInputType.number : TextInputType.multiline,
      minLines: champ.estTexteLong ? 3 : 1,
      maxLines: champ.estTexteLong ? 8 : 1,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (t) => _changer(champ.cle, champ.estNombre ? num.tryParse(t.replaceAll(',', '.')) : t),
    );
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
            Text((modele?.titreSingulier ?? 'Fiche').toUpperCase(), style: theme.textTheme.labelMedium),
            const SizedBox(height: 16),
            if (modele != null)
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
              'Les champs viennent du modèle modeles/${_type?.id}.schema.json : modifiez-le pour en ajouter ou en retirer.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
