// Liste des remarques d'une analyse : regroupées par catégorie, avec le passage
// concerné, et pour chacune « Aller au passage », « Traitée » et « Vers Notes et
// idées ». En tête : exporter, copier, conserver ou non l'analyse.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../analyses.dart';
import '../src/rust/api/idees.dart';
import '../src/rust/api/projet.dart';
import '../stockage.dart';

class VueAnalyse extends StatefulWidget {
  const VueAnalyse({
    super.key,
    required this.analyse,
    required this.projet,
    required this.onOuvrirScene,
    this.entete,
    this.onConservation,
  });

  final Analyse analyse;
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  /// Contenu affiché avant les remarques (chiffres, tableaux…).
  final Widget? entete;

  /// Appelé quand l'analyse est conservée ou retirée de l'historique.
  final VoidCallback? onConservation;

  @override
  State<VueAnalyse> createState() => _VueAnalyseState();
}

class _VueAnalyseState extends State<VueAnalyse> {
  bool _masquerTraitees = false;
  final Map<String, int> _affichees = {};

  Analyse get _a => widget.analyse;
  Historique get _historique => Historique(widget.projet.racine);

  void _message(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _sauverEtat() async {
    if (_a.fichier != null) await _historique.conserver(_a);
  }

  Future<void> _basculerConservation() async {
    if (_a.fichier == null) {
      await _historique.conserver(_a);
      _message('Analyse conservée dans l’historique.');
    } else {
      await _historique.oublier(_a);
      _message('Analyse retirée de l’historique.');
    }
    if (mounted) setState(() {});
    widget.onConservation?.call();
  }

  Future<void> _exporter() async {
    final texte = _a.enMarkdown(widget.projet.titre);
    final d = _a.date;
    String deux(int n) => n.toString().padLeft(2, '0');
    final nom = 'analyse-${d.year}-${deux(d.month)}-${deux(d.day)}-${deux(d.hour)}${deux(d.minute)}.md';
    try {
      String chemin;
      if (Platform.isAndroid || Platform.isIOS) {
        final dossier = Directory('${widget.projet.racine}/exports');
        await dossier.create(recursive: true);
        chemin = '${dossier.path}/$nom';
      } else {
        final ou = await getSaveLocation(
          suggestedName: nom,
          acceptedTypeGroups: const [XTypeGroup(label: 'Markdown', extensions: ['md'])],
        );
        if (ou == null) return;
        chemin = ou.path.toLowerCase().endsWith('.md') ? ou.path : '${ou.path}.md';
      }
      await File(chemin).writeAsString(texte, flush: true);
      _message('Analyse exportée : ${cheminLisible(chemin)}');
    } catch (e) {
      _message('Export impossible : $e');
    }
  }

  Future<void> _versNotes(Remarque r) async {
    final t = DateTime.now();
    String d(int n) => n.toString().padLeft(2, '0');
    final texte = StringBuffer(r.texte);
    if (r.citation.isNotEmpty) texte.write('\n« ${r.citation} »');
    if (r.titreScene.isNotEmpty) texte.write(' (${r.titreScene})');
    texte.write('\n#analyse');
    try {
      await creerIdee(
        racine: widget.projet.racine,
        titre: _a.titre,
        texte: texte.toString(),
        etiquettes: const ['analyse'],
        cree: '${t.year}-${d(t.month)}-${d(t.day)} ${d(t.hour)}:${d(t.minute)}:${d(t.second)}',
      );
      _message('Remarque ajoutée à Notes et idées.');
    } catch (e) {
      _message('Erreur : $e');
    }
  }

  void _allerA(Remarque r) {
    PassageDemande.instance.demander(r.scene!, r.citation);
    widget.onOuvrirScene(r.scene!);
  }

  Widget _remarque(BuildContext context, Remarque r) {
    final theme = Theme.of(context);
    final barre = r.traitee ? TextDecoration.lineThrough : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
          value: r.traitee,
          onChanged: (v) {
            setState(() => r.traitee = v ?? false);
            _sauverEtat();
          },
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.texte, style: theme.textTheme.bodyMedium?.copyWith(decoration: barre)),
              if (r.citation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '« ${r.citation} »${r.titreScene.isEmpty ? '' : '  · ${r.titreScene}'}',
                    style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic, color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
            ]),
          ),
        ),
        if (r.scene != null)
          IconButton(tooltip: 'Aller au passage', icon: const Icon(Icons.my_location), onPressed: () => _allerA(r)),
        IconButton(tooltip: 'Vers Notes et idées', icon: const Icon(Icons.sticky_note_2_outlined), onPressed: () => _versNotes(r)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groupes = <String, List<Remarque>>{};
    for (final r in _a.remarques) {
      if (_masquerTraitees && r.traitee) continue;
      groupes.putIfAbsent(r.categorie, () => []).add(r);
    }
    final traitees = _a.remarques.where((r) => r.traitee).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(
          '${dateLisible(_a.date)} · ${_a.portee}${_a.modele == null ? '' : ' · ${_a.modele}'}',
          style: theme.textTheme.bodySmall,
        ),
        if (_a.remarques.isNotEmpty)
          FilterChip(
            label: Text('Masquer les traitées ($traitees / ${_a.remarques.length})'),
            selected: _masquerTraitees,
            onSelected: (v) => setState(() => _masquerTraitees = v),
          ),
        OutlinedButton.icon(onPressed: _exporter, icon: const Icon(Icons.file_download_outlined), label: const Text('Exporter')),
        OutlinedButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _a.enMarkdown(widget.projet.titre)));
            _message('Analyse copiée.');
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copier'),
        ),
        OutlinedButton.icon(
          onPressed: _basculerConservation,
          icon: Icon(_a.fichier == null ? Icons.bookmark_add_outlined : Icons.bookmark_remove_outlined),
          label: Text(_a.fichier == null ? 'Conserver' : 'Ne pas conserver'),
        ),
      ]),
      if (widget.entete != null) ...[const SizedBox(height: 12), widget.entete!],
      const SizedBox(height: 8),
      if (_a.remarques.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(_a.texte.isNotEmpty ? _a.texte : 'Rien à signaler.', style: theme.textTheme.bodyMedium),
        ),
      for (final e in groupes.entries)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ExpansionTile(
            initiallyExpanded: groupes.length <= 2,
            shape: const Border(),
            title: Text(e.key.isEmpty ? 'Remarques' : e.key),
            trailing: Chip(label: Text('${e.value.length}'), visualDensity: VisualDensity.compact),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            children: [
              for (final r in e.value.take(_affichees[e.key] ?? 100)) _remarque(context, r),
              if (e.value.length > (_affichees[e.key] ?? 100))
                TextButton(
                  onPressed: () => setState(() => _affichees[e.key] = (_affichees[e.key] ?? 100) + 200),
                  child: Text('Voir plus (${e.value.length - (_affichees[e.key] ?? 100)} de plus)'),
                ),
            ],
          ),
        ),
    ]);
  }
}
