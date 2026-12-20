// « Import avec IA » dans un roman existant : un document DOCX, ODT ou Markdown est
// ajouté au manuscrit (nouveaux chapitres, ou nouvelles scènes d'un chapitre). L'IA
// propose le découpage en scènes (si le roman en a) et les fiches des personnages et
// des lieux qu'elle repère ; l'auteur corrige le plan et coche les fiches avant
// de valider.
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart' show AssistantIa;
import '../ia/fiches_ia.dart';
import '../ia/import_ia.dart';
import '../import_manuscrit.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'plan_import.dart';
import 'reglages.dart';
import 'reperage_ia.dart' show typePour;

/// Ouvre l'écran ; renvoie le chemin de la première scène créée (null : abandon).
/// [chapitre] : chapitre qui reçoit des scènes ; sinon de nouveaux chapitres vont dans
/// [parent] (regroupement, ou vide pour la racine du manuscrit).
Future<String?> ouvrirImportIa(BuildContext context, ProjetInfo projet, DocumentLu doc,
        {String? chapitre, String parent = ''}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => EcranImportIa(projet: projet, doc: doc, chapitre: chapitre, parent: parent),
    ));

class EcranImportIa extends StatefulWidget {
  const EcranImportIa({super.key, required this.projet, required this.doc, this.chapitre, this.parent = ''});
  final ProjetInfo projet;
  final DocumentLu doc;
  final String? chapitre;
  final String parent;

  @override
  State<EcranImportIa> createState() => _EcranImportIaState();
}

class _EcranImportIaState extends State<EcranImportIa> {
  late final ManuscritImporte _m = _preparer();
  List<FicheProposee> _fiches = [];
  final Set<int> _acceptees = {};
  bool _nettoyer = true;
  bool _analyse = true;
  bool _creation = false;
  String _etape = 'Préparation…';
  String? _avis;
  String? _erreur;
  late final SuiviIa _suivi = SuiviIa((e) {
    if (mounted) setState(() => _etape = e);
  });

  Niveaux get _niveauxRoman => widget.projet.niveaux ?? Reglages.instance.niveaux;

  /// Le chapitre qui reçoit l'import, s'il y en a un.
  ChapitreInfo? get _chapitre => widget.chapitre == null
      ? null
      : widget.projet.chapitres.where((c) => c.chemin == widget.chapitre).firstOrNull;

  /// Le roman (ou le chapitre visé) se divise-t-il en scènes ?
  bool get _avecScenes => !sansScenes(_niveauxRoman) && !(_chapitre?.horsRecit ?? false);

  /// Structure utilisée pour l'aperçu : chapitres (avec scènes ou non) sans regroupement,
  /// les regroupements du document n'étant pas repris dans un roman existant.
  Niveaux get _structure => structureDe(const [], scenes: _avecScenes);

  ManuscritImporte _preparer() {
    final m = widget.doc.decoupe();
    // Les titres de regroupement (parties…) ne sont pas repris ; leur texte éventuel
    // (épigraphe) devient un chapitre.
    m.sections.removeWhere((s) => s.genre == GenreSection.groupe && s.blocs.isEmpty);
    for (var i = 0; i < m.sections.length; i++) {
      if (m.sections[i].genre == GenreSection.groupe) m.changerGenre(i, GenreSection.chapitre);
      // Import dans un chapitre : tout devient scène de ce chapitre.
      if (widget.chapitre != null && m.sections[i].genre != GenreSection.scene) {
        if (m.sections[i].titre == 'Début') m.sections[i].titre = '';
        m.changerGenre(i, GenreSection.scene);
      }
    }
    if (m.sections.isEmpty) m.sections.add(Section(GenreSection.chapitre, widget.doc.titre));
    return m;
  }

  @override
  void initState() {
    super.initState();
    _analyser();
  }

  @override
  void dispose() {
    if (_analyse) {
      _suivi.arrete = true;
      AssistantIa.instance.arreter();
    }
    super.dispose();
  }

  List<String> get _existants => [
        for (final t in widget.projet.typesFiches)
          for (final f in t.fiches) f.nom,
      ];

  Future<void> _analyser() async {
    try {
      if (!await AssistantIa.instance.pret()) {
        _avis = "Aucun assistant IA n'est prêt : le découpage suit seulement les titres et les séparateurs du document, "
            'et aucune fiche n\'est proposée. Installez un modèle dans Réglages → Assistant IA.';
        return;
      }
      if (AssistantIa.instance.modele == null && !AssistantIa.instance.enLigne) _suivi.etape('Chargement du modèle en mémoire…');
      await AssistantIa.instance.preparer();
      var ajoutees = 0;
      if (_avecScenes) {
        // Chaque chapitre sans scènes (ou chaque scène, pour un import dans un chapitre)
        // est découpé par l'IA ; les scènes déjà marquées dans le document restent.
        for (var i = _m.sections.length - 1; i >= 0 && !_suivi.arrete; i--) {
          final s = _m.sections[i];
          final suivie = i + 1 < _m.sections.length && _m.sections[i + 1].genre == GenreSection.scene;
          final aDecouper = widget.chapitre != null
              ? s.genre == GenreSection.scene
              : s.genre == GenreSection.chapitre && !suivie && !s.horsRecit;
          if (!aDecouper) continue;
          ajoutees += await decouperSectionIa(_m, i, _suivi, nom: s.titre.isEmpty ? widget.doc.titre : s.titre);
        }
      }
      if (_suivi.arrete) return;
      final fiches = await reperageIa(_m, _existants, _suivi);
      if (!mounted) return;
      setState(() {
        _fiches = fiches;
        _acceptees
          ..clear()
          ..addAll(List.generate(fiches.length, (i) => i));
        _avis = [
          if (_avecScenes) ajoutees == 0 ? "L'IA n'a pas proposé de nouvelle coupure de scène." : "L'IA propose $ajoutees coupure${ajoutees > 1 ? 's' : ''} de scène.",
          if (!_avecScenes) 'Ce roman n\'a pas de scènes : seul le repérage des fiches est fait.',
          fiches.isEmpty ? 'Aucun nouveau personnage ni lieu repéré.' : '${fiches.length} fiche${fiches.length > 1 ? 's' : ''} proposée${fiches.length > 1 ? 's' : ''}.',
        ].join(' ');
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _analyse = false);
    }
  }

  void _arreter() {
    _suivi.arrete = true;
    AssistantIa.instance.arreter();
    setState(() => _avis = "Analyse arrêtée : ce que l'IA avait déjà proposé est gardé.");
  }

  Future<void> _importer() async {
    setState(() {
      _creation = true;
      _erreur = null;
    });
    final racine = widget.projet.racine;
    try {
      final medias = await importerImages(racine, _m);
      final chapitres = _m.chapitres(_structure);
      String? premiere;
      if (widget.chapitre != null) {
        final scenes = [for (final c in chapitres) ...c.scenes];
        premiere = (await ajouterScenes(racine, widget.chapitre!, scenes, nettoyer: _nettoyer, medias: medias)).firstOrNull;
      } else {
        premiere = await ajouterAuRoman(racine, chapitres, parent: widget.parent, nettoyer: _nettoyer, medias: medias);
      }
      final echecs = <String>[];
      for (final i in _acceptees.toList()..sort()) {
        final f = _fiches[i];
        final type = typePour(widget.projet, f.type);
        if (type == null) {
          echecs.add('${f.nom} (pas de type de fiche « ${f.type} »)');
          continue;
        }
        try {
          final chemin = await creerFiche(racine: racine, typeFiche: type.id, nom: f.nom);
          if (f.description.isNotEmpty) {
            final d = await lireDocument(racine: racine, chemin: chemin);
            await ecrireDocument(racine: racine, chemin: chemin, metaJson: d.metaJson, corps: '${f.description}\n');
          }
        } catch (e) {
          echecs.add('${f.nom} ($e)');
        }
      }
      if (!mounted) return;
      if (echecs.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Texte importé. Fiches non créées : ${echecs.join(' ; ')}')));
      }
      Navigator.of(context).pop(premiere ?? '');
    } catch (e) {
      if (mounted) {
        setState(() {
          _creation = false;
          _erreur = 'Import impossible : $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cible = widget.chapitre != null
        ? 'Les scènes seront ajoutées à la fin du chapitre « ${_chapitre?.titre ?? ''} ».'
        : 'Les chapitres seront ajoutés à la fin du manuscrit${widget.parent.isEmpty ? '' : ' (dans le dernier regroupement)'}.';
    final options = <Widget>[
      Text(cible, style: theme.textTheme.bodyMedium),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _nettoyer,
        onChanged: _creation ? null : (v) => setState(() => _nettoyer = v),
        title: const Text('Nettoyer la typographie'),
        subtitle: const Text('Corrections automatiques de Réglages → Écriture.'),
      ),
      if (_analyse)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Expanded(child: Text(AssistantIa.instance.chargement ? 'Chargement du modèle en mémoire…' : _etape)),
            TextButton(onPressed: _arreter, child: const Text('Arrêter')),
          ]),
        ),
      if (_avis != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_avis!, style: theme.textTheme.bodySmall)),
      if (_erreur != null) ...[
        const SizedBox(height: 8),
        Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
      ],
      if (!_analyse && (_erreur != null || _avis?.startsWith('Aucun assistant') == true))
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: const Text("Réglages de l'assistant"),
            onPressed: () => EcranReglages.ouvrir(context, onglet: OngletReglages.assistant),
          ),
        ),
      const SizedBox(height: 8),
      Text(resumeImport(_m, _structure), style: theme.textTheme.titleSmall),
      if (_fiches.isNotEmpty) ...[
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text('Fiches à créer', style: theme.textTheme.titleMedium)),
          TextButton(
            onPressed: () => setState(() => _acceptees.length == _fiches.length
                ? _acceptees.clear()
                : _acceptees.addAll(List.generate(_fiches.length, (i) => i))),
            child: Text(_acceptees.length == _fiches.length ? 'Tout décocher' : 'Tout cocher'),
          ),
        ]),
        for (final (i, f) in _fiches.indexed)
          CheckboxListTile(
            value: _acceptees.contains(i),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            secondary: Icon(f.type == 'lieu' ? Icons.place_outlined : Icons.person_outline, size: 20),
            title: Text(f.nom),
            subtitle: f.description.isEmpty ? null : Text(f.description, maxLines: 3, overflow: TextOverflow.ellipsis),
            onChanged: _creation ? null : (v) => setState(() => v == true ? _acceptees.add(i) : _acceptees.remove(i)),
          ),
      ],
    ];
    final plan = _analyse
        ? <Widget>[]
        : lignesPlanImport(context, manuscrit: _m, structure: _structure, onChange: () => setState(() {}));
    final large = MediaQuery.sizeOf(context).width >= 900;
    final occupe = _analyse || _creation;
    return Scaffold(
      appBar: AppBar(
        title: Text('Import avec IA : « ${widget.doc.titre} »'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: occupe ? null : _importer,
              icon: _creation
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: Text(_creation
                  ? 'Import en cours…'
                  : _acceptees.isEmpty
                      ? 'Importer'
                      : 'Importer et créer ${_acceptees.length} fiche${_acceptees.length > 1 ? 's' : ''}'),
            ),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _creation,
        child: large
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 400, child: ListView(padding: const EdgeInsets.all(16), children: options)),
                const VerticalDivider(width: 1),
                Expanded(child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: plan)),
              ])
            : ListView(padding: const EdgeInsets.all(16), children: [...options, const Divider(height: 24), ...plan]),
      ),
    );
  }
}
