// Assistant IA du roman : résumés des chapitres, moments clés et audit de
// cohérence (d'après la description et les objectifs de chaque chapitre).
// Les résumés et moments clés sont enregistrés dans _chapitre.md.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


import '../export/livre.dart';
import '../ia/assistant.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'reglages.dart';
import 'reglages_ia.dart' show SuiviTelechargementsIa;
import 'icone_ia.dart';

class _Chapitre {
  _Chapitre(this.info, this.numero);
  final ChapitreInfo info;
  final int numero;
  Map<String, dynamic> meta = {};
  String corps = '';
  String texte = '';

  String get description => (meta['description'] as String?) ?? '';
  String get objectifs => (meta['objectifs'] as String?) ?? '';
  String get resume => (meta['resume'] as String?) ?? '';
  List<String> get moments => [for (final m in (meta['moments'] as List? ?? const [])) '$m'];
  String get fichier => '${info.chemin}/_chapitre.md';
}

class EcranAssistantIa extends StatefulWidget {
  const EcranAssistantIa({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final ValueChanged<String> onOuvrirScene;

  @override
  State<EcranAssistantIa> createState() => _EcranAssistantIaState();
}

class _EcranAssistantIaState extends State<EcranAssistantIa> {
  List<_Chapitre>? _chapitres;
  String? _travail; // description de l'opération en cours
  bool _arret = false;
  String? _erreur;
  String _audit = '';
  String _presentation = '';
  bool _pret = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    if (_travail != null) {
      _arret = true;
      AssistantIa.instance.arreter();
    }
    super.dispose();
  }

  File get _fichierAudit => File('${widget.projet.racine}/analyse/audit-coherence.md');
  File get _fichierPresentation => File('${widget.projet.racine}/analyse/presentation.md');

  Future<void> _charger() async {
    final liste = <_Chapitre>[];
    for (final (i, ch) in widget.projet.chapitres.indexed) {
      final c = _Chapitre(ch, i + 1);
      try {
        final d = await lireDocument(racine: widget.projet.racine, chemin: c.fichier);
        c.meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
        c.corps = d.corps;
      } catch (_) {
        c.meta = {'titre': ch.titre};
      }
      final scenes = <String>[];
      for (final sc in ch.scenes) {
        try {
          scenes.add((await lireDocument(racine: widget.projet.racine, chemin: sc.chemin)).corps);
        } catch (_) {}
      }
      c.texte = chapitreDepuisScenes(c.numero, ch.titre, scenes)
          .blocs
          .map((b) => b.nature == NatureBloc.separateur ? '* * *' : b.nature == NatureBloc.image ? '' : b.texte)
          .where((t) => t.isNotEmpty)
          .join('\n\n');
      liste.add(c);
    }
    var audit = '';
    try {
      if (await _fichierAudit.exists()) audit = await _fichierAudit.readAsString();
    } catch (_) {}
    var presentation = '';
    try {
      if (await _fichierPresentation.exists()) presentation = await _fichierPresentation.readAsString();
    } catch (_) {}
    final pret = await AssistantIa.instance.pret();
    if (mounted) {
      setState(() {
        _chapitres = liste;
        _audit = audit;
        _presentation = presentation;
        _pret = pret;
      });
    }
  }

  Future<void> _enregistrer(_Chapitre c) =>
      ecrireDocument(racine: widget.projet.racine, chemin: c.fichier, metaJson: jsonEncode(c.meta), corps: c.corps);

  /// Résumé d'un texte éventuellement trop long : par morceaux, puis résumé des résumés.
  Future<String> _resumer(String titre, String texte, int mots) async {
    final place = AssistantIa.instance.placePourTexte(reponse: mots * 3);
    final morceaux = decouper(texte, place);
    if (morceaux.length == 1) {
      return AssistantIa.instance.completer(consigneResumer(titre, texte, mots), maxJetons: mots * 3, temperature: 0.3);
    }
    final partiels = <String>[];
    for (final (i, m) in morceaux.indexed) {
      if (_arret) return '';
      _etape('Chapitre « $titre » : partie ${i + 1} sur ${morceaux.length}');
      partiels.add(await AssistantIa.instance.completer(consigneResumer('$titre (partie ${i + 1})', m, mots), maxJetons: mots * 3, temperature: 0.3));
    }
    return AssistantIa.instance.completer(consigneResumer(titre, partiels.join('\n\n'), mots), maxJetons: mots * 3, temperature: 0.3);
  }

  void _etape(String t) {
    if (mounted) setState(() => _travail = t);
  }

  Future<void> _executer(String titre, Future<void> Function() action) async {
    setState(() {
      _travail = titre;
      _arret = false;
      _erreur = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _travail = null);
    }
  }

  Future<void> _resumes({_Chapitre? seul}) => _executer('Résumés des chapitres', () async {
        final mots = Reglages.instance.iaResumeMots;
        for (final c in seul == null ? _chapitres! : [seul]) {
          if (_arret) break;
          if (c.texte.trim().isEmpty) continue;
          _etape('Résumé du chapitre ${c.numero} : ${c.info.titre}');
          final r = await _resumer(c.info.titre, c.texte, mots);
          if (_arret || r.isEmpty) break;
          c.meta['resume'] = r;
          await _enregistrer(c);
          if (mounted) setState(() {});
        }
      });

  Future<void> _moments({_Chapitre? seul}) => _executer('Moments clés', () async {
        final n = Reglages.instance.iaMomentsCles;
        for (final c in seul == null ? _chapitres! : [seul]) {
          if (_arret) break;
          if (c.texte.trim().isEmpty) continue;
          _etape('Moments clés du chapitre ${c.numero} : ${c.info.titre}');
          final place = AssistantIa.instance.placePourTexte(reponse: n * 60);
          final morceaux = decouper(c.texte, place);
          // Chapitre trop long : on travaille sur son résumé détaillé.
          final texte = morceaux.length == 1 ? c.texte : await _resumer(c.info.titre, c.texte, 400);
          if (_arret) break;
          final r = await AssistantIa.instance.completer(consigneMomentsCles(c.info.titre, texte, n), maxJetons: n * 80, temperature: 0.3);
          final lignes = r
              .split('\n')
              .map((l) => l.replaceFirst(RegExp(r'^\s*(?:[-•*]|\d+[.)])\s*'), '').trim())
              .where((l) => l.isNotEmpty)
              .take(n)
              .toList();
          if (_arret || lignes.isEmpty) break;
          c.meta['moments'] = lignes;
          await _enregistrer(c);
          if (mounted) setState(() {});
        }
      });

  Future<void> _auditer() => _executer('Audit de cohérence', () async {
        final rapport = StringBuffer('# Audit de cohérence\n\n');
        final place = AssistantIa.instance.placePourTexte(reponse: 700);
        for (final c in _chapitres!) {
          if (_arret) return;
          if (c.texte.trim().isEmpty) continue;
          _etape('Relecture du chapitre ${c.numero} : ${c.info.titre}');
          final morceaux = decouper(c.texte, place - jetonsEstimes(c.description + c.objectifs));
          final texte = morceaux.length == 1 ? c.texte : (c.resume.isNotEmpty ? c.resume : await _resumer(c.info.titre, c.texte, 400));
          if (_arret) return;
          final r = await AssistantIa.instance
              .completer(consigneAuditChapitre(c.info.titre, c.description, c.objectifs, texte), maxJetons: 700, temperature: 0.2);
          rapport.writeln('## Chapitre ${c.numero} : ${c.info.titre}\n\n$r\n');
          if (mounted) setState(() => _audit = rapport.toString());
        }
        // Vue d'ensemble : d'un chapitre à l'autre.
        if (_chapitres!.length > 1 && !_arret) {
          _etape("Vue d'ensemble du roman");
          final plan = StringBuffer();
          for (final c in _chapitres!) {
            plan.writeln('Chapitre ${c.numero} « ${c.info.titre} »');
            if (c.description.isNotEmpty) plan.writeln('  Prévu : ${c.description}');
            if (c.objectifs.isNotEmpty) plan.writeln('  Objectifs : ${c.objectifs}');
            if (c.resume.isNotEmpty) plan.writeln('  Écrit : ${c.resume}');
            if (c.moments.isNotEmpty) plan.writeln('  Moments clés : ${c.moments.join(' ; ')}');
          }
          final r = await AssistantIa.instance.completer(consigneAuditGlobal(plan.toString()), maxJetons: 900, temperature: 0.2);
          rapport.writeln("## D'un chapitre à l'autre\n\n$r\n");
        }
        _audit = rapport.toString();
        await _fichierAudit.parent.create(recursive: true);
        await _fichierAudit.writeAsString(_audit);
        if (mounted) setState(() {});
      });

  /// Synopsis, pitchs et quatrièmes de couverture, d'après les résumés des chapitres
  /// (les résumés manquants sont faits d'abord).
  Future<void> _presenter() => _executer('Présentation du roman', () async {
        final mots = Reglages.instance.iaResumeMots;
        for (final c in _chapitres!) {
          if (_arret) return;
          if (c.texte.trim().isEmpty || c.resume.isNotEmpty) continue;
          _etape('Résumé du chapitre ${c.numero} : ${c.info.titre}');
          final r = await _resumer(c.info.titre, c.texte, mots);
          if (_arret || r.isEmpty) return;
          c.meta['resume'] = r;
          await _enregistrer(c);
        }
        final plan = StringBuffer();
        for (final c in _chapitres!) {
          if (c.resume.isEmpty) continue;
          plan.writeln('Chapitre ${c.numero} « ${c.info.titre} » : ${c.resume}');
        }
        if (plan.isEmpty) throw IaException('Le roman est encore vide : rien à présenter.');
        final sortie = StringBuffer('# Présentation du roman « ${widget.projet.titre} »\n\n');
        for (final p in Presentation.values) {
          if (_arret) return;
          _etape(p.titre);
          final r = await AssistantIa.instance
              .completer(consignePresentation(p, widget.projet.titre, plan.toString()), maxJetons: p.jetons, temperature: 0.7);
          sortie.writeln('## ${p.titre}\n\n${r.trim()}\n');
          if (mounted) setState(() => _presentation = sortie.toString());
        }
        _presentation = sortie.toString();
        await _fichierPresentation.parent.create(recursive: true);
        await _fichierPresentation.writeAsString(_presentation);
        if (mounted) setState(() {});
      });

  Widget _rapport(ThemeData theme, String titre, String texte, String fichier) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Card(
          elevation: 0,
          color: theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(titre, style: theme.textTheme.titleMedium)),
                IconButton(
                  tooltip: 'Copier',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => Clipboard.setData(ClipboardData(text: texte)),
                ),
              ]),
              SelectableText(texte.replaceAll(RegExp(r'^#+ ', multiLine: true), ''), style: theme.textTheme.bodyMedium),
              const SizedBox(height: 4),
              Text('Enregistré dans $fichier, dans le dossier du roman.', style: theme.textTheme.bodySmall),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chapitres = _chapitres;
    if (chapitres == null) return const Center(child: CircularProgressIndicator());
    final occupe = _travail != null;
    final r = Reglages.instance;
    final sansResume = chapitres.where((c) => c.resume.isEmpty).length;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        IconeIa(color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text('Assistant IA', style: theme.textTheme.headlineSmall)),
        IconButton(
          tooltip: "Réglages de l'assistant",
          icon: const Icon(Icons.tune),
          onPressed: () async {
            await EcranReglages.ouvrir(context, projet: widget.projet, onglet: OngletReglages.assistant);
            final p = await AssistantIa.instance.pret();
            if (mounted) setState(() => _pret = p);
          },
        ),
      ]),
      Text(
        "Résumés, moments clés, relecture de cohérence, synopsis, pitch et 4e de couverture, calculés ${AssistantIa.instance.enLigne ? 'par ${AssistantIa.instance.nomModele} (en ligne)' : 'sur cet appareil'}. "
        "La relecture compare chaque chapitre à sa description et à ses objectifs (au-dessus du texte dans l'éditeur).",
        style: theme.textTheme.bodySmall,
      ),
      const SuiviTelechargementsIa(marge: EdgeInsets.only(top: 12)),
      const SizedBox(height: 12),
      if (!_pret)
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(AssistantIa.instance.enLigne ? "Service d'IA en ligne à configurer" : "Aucun modèle d'IA installé"),
            subtitle: Text(AssistantIa.instance.enLigne
                ? "Indiquez la clé d'accès et le modèle dans Réglages → Assistant IA."
                : "Téléchargez un modèle dans Réglages → Assistant IA (une seule fois ; ensuite tout fonctionne sans Internet)."),
            trailing: FilledButton(
              onPressed: () async {
                await EcranReglages.ouvrir(context, projet: widget.projet, onglet: OngletReglages.assistant);
                final p = await AssistantIa.instance.pret();
                if (mounted) setState(() => _pret = p);
              },
              child: Text(AssistantIa.instance.enLigne ? 'Configurer' : 'Installer'),
            ),
          ),
        ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(
          icon: const Icon(Icons.short_text),
          label: Text('Générer les résumés (${r.iaResumeMots} mots max.)'),
          onPressed: occupe || !_pret ? null : _resumes,
        ),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.flag_outlined),
          label: Text('Identifier les moments clés (${r.iaMomentsCles} par chapitre)'),
          onPressed: occupe || !_pret ? null : _moments,
        ),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Audit de cohérence'),
          onPressed: occupe || !_pret ? null : _auditer,
        ),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.campaign_outlined),
          label: const Text('Synopsis, pitch et 4e de couverture'),
          onPressed: occupe || !_pret ? null : _presenter,
        ),
      ]),
      if (sansResume > 0 && sansResume < chapitres.length)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text("$sansResume chapitre${sansResume > 1 ? 's' : ''} sans résumé.", style: theme.textTheme.bodySmall),
        ),
      if (occupe) ...[
        const SizedBox(height: 12),
        Row(children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text(AssistantIa.instance.chargement ? 'Chargement du modèle en mémoire…' : _travail!)),
          TextButton(
            onPressed: () {
              _arret = true;
              AssistantIa.instance.arreter();
            },
            child: const Text('Arrêter'),
          ),
        ]),
      ],
      if (_erreur != null) ...[
        const SizedBox(height: 8),
        Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
      ],
      if (_presentation.isNotEmpty) _rapport(theme, 'Présentation du roman', _presentation, 'analyse/presentation.md'),
      if (_audit.isNotEmpty) ...[
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Rapport de cohérence', style: theme.textTheme.titleMedium)),
                IconButton(
                  tooltip: 'Copier',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => Clipboard.setData(ClipboardData(text: _audit)),
                ),
              ]),
              SelectableText(_audit.replaceAll(RegExp(r'^#+ ', multiLine: true), ''), style: theme.textTheme.bodyMedium),
              const SizedBox(height: 4),
              Text('Enregistré dans analyse/audit-coherence.md, dans le dossier du roman.', style: theme.textTheme.bodySmall),
            ]),
          ),
        ),
      ],
      const SizedBox(height: 16),
      for (final c in chapitres)
        Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Chapitre ${c.numero}. ${c.info.titre}', style: theme.textTheme.titleSmall)),
                Text('${c.info.scenes.fold<int>(0, (n, s) => n + s.mots)} mots', style: theme.textTheme.bodySmall),
                PopupMenuButton<String>(
                  enabled: !occupe && _pret,
                  tooltip: 'Pour ce chapitre',
                  onSelected: (v) => v == 'resume' ? _resumes(seul: c) : _moments(seul: c),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'resume', child: Text('Refaire le résumé')),
                    PopupMenuItem(value: 'moments', child: Text('Refaire les moments clés')),
                  ],
                ),
              ]),
              if (c.description.isNotEmpty) _Ligne('Prévu', c.description),
              if (c.objectifs.isNotEmpty) _Ligne('Objectifs', c.objectifs),
              if (c.resume.isNotEmpty) _Ligne('Résumé', c.resume),
              if (c.moments.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Moments clés', style: theme.textTheme.labelMedium),
                for (final m in c.moments) Text('•  $m', style: theme.textTheme.bodyMedium),
              ],
              if (c.description.isEmpty && c.objectifs.isEmpty && c.resume.isEmpty && c.moments.isEmpty)
                Text('Pas encore de résumé.', style: theme.textTheme.bodySmall),
              if (c.info.scenes.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => widget.onOuvrirScene(c.info.scenes.first.chemin), child: const Text('Ouvrir')),
                ),
            ]),
          ),
        ),
    ]);
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.titre, this.texte);
  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: '$titre : ', style: theme.textTheme.labelMedium),
        TextSpan(text: texte, style: theme.textTheme.bodyMedium),
      ])),
    );
  }
}
