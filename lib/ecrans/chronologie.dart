// Chronologie du récit : événements libres (dossier chronologie/ du roman),
// scènes datées et dates des fiches, rangés dans l'ordre de l'histoire.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../src/rust/api/chronologie.dart';
import '../src/rust/api/projet.dart';
import '../stockage.dart';
import 'lier_fiches.dart';
import 'saisie.dart';

/// Exemples de dates acceptées, affichés en aide.
const aideDate = 'Texte libre, par exemple 1892-03-14, 14/03/1892 08h30, Jour 3, An 12 ou -52.';

/// Fiches du roman par chemin : nom et type (au singulier).
class AnnuaireFiches {
  AnnuaireFiches(ProjetInfo projet) {
    for (final t in projet.typesFiches) {
      final m = Modele.depuisJson(t.modeleJson);
      for (final f in t.fiches) {
        fiches[f.chemin] = (nom: f.nom, type: m.titreSingulier, typeId: t.id);
      }
    }
  }
  /// Annuaire vide, rempli à la main (essais).
  AnnuaireFiches.vide();
  final Map<String, ({String nom, String type, String typeId})> fiches = {};

  String nom(String chemin) => fiches[chemin]?.nom ?? chemin.split('/').last.replaceAll('.md', '');

  static IconData icone(String typeId) => switch (typeId) {
        'personnages' => Icons.person_outline,
        'lieux' => Icons.place_outlined,
        _ => Icons.badge_outlined,
      };
}

List<String> _liste(Object? v) => switch (v) {
      List l => l.whereType<String>().where((s) => s.isNotEmpty).toList(),
      String s when s.isNotEmpty => [s],
      _ => [],
    };

/// Demande une date libre, avec un calendrier en raccourci.
Future<String?> demanderDate(BuildContext context, {required String titre, String valeur = ''}) {
  final c = TextEditingController(text: valeur);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titre),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Date dans l\'histoire',
            helperText: aideDate,
            helperMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: 'Choisir dans un calendrier',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: DateTime.tryParse(c.text) ?? DateTime.now(),
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999),
                );
                if (d != null) c.text = d.toIso8601String().substring(0, 10);
              },
            ),
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        if (valeur.isNotEmpty) TextButton(onPressed: () => Navigator.of(context).pop(''), child: const Text('Retirer la date')),
        FilledButton(onPressed: () => Navigator.of(context).pop(c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

/// Date et fiches liées (personnages, lieux…) d'une scène ou d'un événement.
/// Modifie directement `meta` (clés `date` et `fiches`) puis appelle `onModifie`.
class BandeauChronologie extends StatelessWidget {
  const BandeauChronologie({super.key, required this.projet, required this.meta, required this.onModifie, this.couleur, this.texte});
  final ProjetInfo projet;

  /// Texte de la scène, pour suggérer les fiches qui y sont citées.
  final String Function()? texte;
  final Map<String, dynamic> meta;
  final VoidCallback onModifie;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final date = (meta['date'] as String?) ?? '';
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: couleur);
    return Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      ActionChip(
        avatar: const Icon(Icons.event_outlined, size: 16),
        label: Text(date.isEmpty ? 'Dater dans l\'histoire' : date, style: style),
        tooltip: 'Date de la scène dans l\'histoire (chronologie)',
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          final d = await demanderDate(context, titre: 'Date dans l\'histoire', valeur: date);
          if (d == null) return;
          d.isEmpty ? meta.remove('date') : meta['date'] = d;
          onModifie();
        },
      ),
      BandeauFiches(projet: projet, meta: meta, onModifie: onModifie, compact: true, texte: texte),
    ]);
  }
}

class EcranChronologie extends StatefulWidget {
  const EcranChronologie({super.key, required this.projet, required this.onOuvrir});
  final ProjetInfo projet;

  /// Ouvre une scène (`scene`) ou une fiche (`fiche`) dans la zone de travail.
  final void Function(String genre, String chemin) onOuvrir;

  @override
  State<EcranChronologie> createState() => _EcranChronologieState();
}

class _EcranChronologieState extends State<EcranChronologie> {
  List<EvenementInfo>? _elements;
  String? _erreur;
  String? _fiche; // filtre
  final Set<String> _genres = {'evenement', 'scene', 'fiche'};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final v = await listerChronologie(dossier: widget.projet.racine, modelesAppli: await dossierModelesAppli());
      if (mounted) setState(() => _elements = v);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Future<void> _nouvelEvenement() async {
    final t = await demanderTexte(context, titre: 'Nouvel événement', libelle: 'Titre');
    if (t == null || !mounted) return;
    final d = await demanderDate(context, titre: 'Date de « $t »');
    if (d == null) return;
    try {
      final chemin = await creerEvenement(racine: widget.projet.racine, titre: t, date: d);
      if (_fiche != null) {
        final doc = await lireDocument(racine: widget.projet.racine, chemin: chemin);
        final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>()..['fiches'] = [_fiche];
        await ecrireDocument(racine: widget.projet.racine, chemin: chemin, metaJson: jsonEncode(meta), corps: doc.corps);
      }
      await _charger();
      if (mounted) await _modifier(chemin);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  Future<void> _modifier(String chemin) async {
    final change = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogueEvenement(projet: widget.projet, chemin: chemin),
    );
    if (change == true) await _charger();
  }

  void _ouvrir(EvenementInfo e) =>
      e.genre == 'evenement' ? _modifier(e.chemin) : widget.onOuvrir(e.genre, e.chemin);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    final tous = _elements;
    if (tous == null) return const Center(child: CircularProgressIndicator());
    final annuaire = AnnuaireFiches(widget.projet);
    final visibles = tous
        .where((e) => _genres.contains(e.genre) && (_fiche == null || e.fiches.contains(_fiche)))
        .toList();
    final fichesFiltre = annuaire.fiches.entries.toList()
      ..sort((a, b) => a.value.nom.toLowerCase().compareTo(b.value.nom.toLowerCase()));

    Widget filtreGenre(String g, String libelle, IconData icone) => FilterChip(
          avatar: Icon(icone, size: 16),
          label: Text(libelle),
          selected: _genres.contains(g),
          showCheckmark: false,
          onSelected: (oui) => setState(() => oui ? _genres.add(g) : _genres.remove(g)),
        );

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Chronologie', style: theme.textTheme.headlineSmall),
          const SizedBox(width: 8),
          DropdownButton<String?>(
            value: _fiche,
            hint: const Text('Tous les personnages et lieux'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Tous les personnages et lieux')),
              for (final e in fichesFiltre)
                DropdownMenuItem(
                  value: e.key,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(AnnuaireFiches.icone(e.value.typeId), size: 18),
                    const SizedBox(width: 6),
                    Text(e.value.nom),
                  ]),
                ),
            ],
            onChanged: (v) => setState(() => _fiche = v),
          ),
          filtreGenre('evenement', 'Événements', Icons.flag_outlined),
          filtreGenre('scene', 'Scènes', Icons.article_outlined),
          filtreGenre('fiche', 'Dates des fiches', Icons.badge_outlined),
          FilledButton.icon(
            onPressed: _nouvelEvenement,
            icon: const Icon(Icons.add),
            label: const Text('Nouvel événement'),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: visibles.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    tous.isEmpty
                        ? 'La chronologie est vide.\n\nAjoutez un événement, ou donnez une date à une scène '
                            '(bouton « Dater dans l\'histoire » sous son titre).'
                        : 'Rien ne correspond aux filtres.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 24, 48),
                itemCount: visibles.length,
                itemBuilder: (context, i) => _Jalon(
                  element: visibles[i],
                  annuaire: annuaire,
                  premier: i == 0,
                  dernier: i == visibles.length - 1,
                  onTap: () => _ouvrir(visibles[i]),
                  onFiche: (f) => widget.onOuvrir('fiche', f),
                ),
              ),
      ),
    ]);
  }
}

/// Un élément de la frise : date à gauche, point sur la ligne, carte à droite.
class _Jalon extends StatelessWidget {
  const _Jalon({
    required this.element,
    required this.annuaire,
    required this.premier,
    required this.dernier,
    required this.onTap,
    required this.onFiche,
  });
  final EvenementInfo element;
  final AnnuaireFiches annuaire;
  final bool premier, dernier;
  final VoidCallback onTap;
  final void Function(String) onFiche;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final e = element;
    final (icone, couleur, genre) = switch (e.genre) {
      'scene' => (Icons.article_outlined, cs.primary, 'Scène'),
      'fiche' => (Icons.badge_outlined, cs.tertiary, 'Fiche'),
      _ => (Icons.flag_outlined, cs.secondary, 'Événement'),
    };
    final etroit = MediaQuery.sizeOf(context).width < 600;
    final date = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(e.date.isEmpty ? 'Sans date' : e.date,
          textAlign: TextAlign.right,
          style: theme.textTheme.labelLarge?.copyWith(color: e.date.isEmpty ? cs.outline : null)),
      if (e.fin != null) Text('→ ${e.fin}', textAlign: TextAlign.right, style: theme.textTheme.bodySmall),
    ]);
    final carte = Card(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (etroit) Padding(padding: const EdgeInsets.only(bottom: 4), child: date),
            Row(children: [
              Icon(icone, size: 18, color: couleur),
              const SizedBox(width: 6),
              Expanded(child: Text(e.titre, style: theme.textTheme.titleMedium)),
              Text(genre, style: theme.textTheme.labelSmall?.copyWith(color: couleur)),
            ]),
            if (e.detail.isNotEmpty && e.genre == 'scene')
              Padding(padding: const EdgeInsets.only(top: 2), child: Text(e.detail, style: theme.textTheme.bodySmall)),
            if (e.resume.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.resume, style: theme.textTheme.bodyMedium)),
            if (e.fiches.isNotEmpty && e.genre != 'fiche')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final f in e.fiches)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(AnnuaireFiches.icone(annuaire.fiches[f]?.typeId ?? ''), size: 16),
                      label: Text(annuaire.nom(f)),
                      onPressed: () => onFiche(f),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!etroit) SizedBox(width: 150, child: Padding(padding: const EdgeInsets.only(top: 12), child: date)),
        SizedBox(
          width: 36,
          child: Stack(alignment: Alignment.topCenter, children: [
            Positioned(
              top: premier ? 16 : 0,
              bottom: dernier ? null : 0,
              height: dernier ? 16 : null,
              child: Container(width: 2, color: cs.outlineVariant),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: couleur, shape: BoxShape.circle, border: Border.all(color: cs.surface, width: 2)),
              ),
            ),
          ]),
        ),
        Expanded(child: carte),
      ]),
    );
  }
}

/// Modifier un événement : titre, dates, personnages et lieux, description.
class _DialogueEvenement extends StatefulWidget {
  const _DialogueEvenement({required this.projet, required this.chemin});
  final ProjetInfo projet;
  final String chemin;

  @override
  State<_DialogueEvenement> createState() => _DialogueEvenementState();
}

class _DialogueEvenementState extends State<_DialogueEvenement> {
  Map<String, dynamic>? _meta;
  final _titre = TextEditingController();
  final _date = TextEditingController();
  final _fin = TextEditingController();
  final _texte = TextEditingController();

  @override
  void initState() {
    super.initState();
    lireDocument(racine: widget.projet.racine, chemin: widget.chemin).then((d) {
      final m = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
      _titre.text = (m['titre'] as String?) ?? '';
      _date.text = '${m['date'] ?? ''}';
      _fin.text = '${m['fin'] ?? ''}';
      _texte.text = d.corps.trim();
      if (mounted) setState(() => _meta = m);
    });
  }

  Future<void> _enregistrer() async {
    final m = _meta!;
    m['titre'] = _titre.text.trim().isEmpty ? 'Sans titre' : _titre.text.trim();
    m['date'] = _date.text.trim();
    _fin.text.trim().isEmpty ? m.remove('fin') : m['fin'] = _fin.text.trim();
    m['fiches'] = _liste(m['fiches']);
    await ecrireDocument(
      racine: widget.projet.racine,
      chemin: widget.chemin,
      metaJson: jsonEncode(m),
      corps: _texte.text.trim().isEmpty ? '' : '${_texte.text.trim()}\n',
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _supprimer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cet événement ?'),
        content: Text('« ${_titre.text} » sera supprimé de la chronologie.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await File('${widget.projet.racine}${Platform.pathSeparator}${widget.chemin.replaceAll('/', Platform.pathSeparator)}').delete();
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget _champDate(TextEditingController c, String libelle) => TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: libelle,
          suffixIcon: IconButton(
            tooltip: 'Choisir dans un calendrier',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: DateTime.tryParse(c.text) ?? DateTime.now(),
                firstDate: DateTime(1),
                lastDate: DateTime(9999),
              );
              if (d != null) c.text = d.toIso8601String().substring(0, 10);
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final m = _meta;
    return AlertDialog(
      title: const Text('Événement'),
      content: SizedBox(
        width: 560,
        child: m == null
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TextField(controller: _titre, decoration: const InputDecoration(labelText: 'Titre')),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _champDate(_date, 'Date')),
                    const SizedBox(width: 12),
                    Expanded(child: _champDate(_fin, 'Fin (facultatif)')),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    child: Text(aideDate, style: Theme.of(context).textTheme.bodySmall),
                  ),
                  Text('Personnages et lieux', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  BandeauFiches(projet: widget.projet, meta: m, onModifie: () => setState(() {})),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _texte,
                    minLines: 3,
                    maxLines: 8,
                    decoration: const InputDecoration(labelText: 'Ce qui se passe', alignLabelWithHint: true),
                  ),
                ]),
              ),
      ),
      actions: [
        TextButton.icon(onPressed: m == null ? null : _supprimer, icon: const Icon(Icons.delete_outline), label: const Text('Supprimer')),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annuler')),
        FilledButton(onPressed: m == null ? null : _enregistrer, child: const Text('Enregistrer')),
      ],
    );
  }
}

/// Fiches liées (personnages, lieux…) : clé `fiches` de l'en-tête.
/// En mode compact (éditeur), plusieurs fiches liées sont rangées dans une liste déroulante.
class BandeauFiches extends StatelessWidget {
  const BandeauFiches({
    super.key,
    required this.projet,
    required this.meta,
    required this.onModifie,
    this.compact = false,
    this.texte,
  });
  final ProjetInfo projet;
  final bool compact;
  final Map<String, dynamic> meta;
  final VoidCallback onModifie;

  /// Texte de la scène, pour suggérer les fiches qui y sont citées.
  final String Function()? texte;

  @override
  Widget build(BuildContext context) {
    final annuaire = AnnuaireFiches(projet);
    final liees = _liste(meta['fiches']);
    final libres = annuaire.fiches.keys.where((c) => !liees.contains(c)).length;
    final citees = texte == null ? 0 : fichesCitees(annuaire, texte!(), liees).length;

    void retirer(String f) {
      meta['fiches'] = liees.where((x) => x != f).toList();
      onModifie();
    }

    Future<void> lier() async {
      final choix = await choisirFiches(
        context,
        annuaire: annuaire,
        racine: projet.racine,
        liees: liees,
        texte: texte?.call() ?? '',
      );
      if (choix == null || choix.isEmpty) return;
      meta['fiches'] = [...liees, ...choix.where((c) => !liees.contains(c))];
      onModifie();
    }

    final deroulante = compact && liees.length >= 2;
    return Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (deroulante)
        PopupMenuButton<String>(
          tooltip: 'Fiches liées à cette scène',
          itemBuilder: (_) => [
            for (final f in liees)
              PopupMenuItem<String>(
                enabled: false,
                padding: EdgeInsets.zero,
                child: ListTile(
                  dense: true,
                  leading: Icon(AnnuaireFiches.icone(annuaire.fiches[f]?.typeId ?? '')),
                  title: Text(annuaire.nom(f), style: Theme.of(context).textTheme.bodyMedium),
                  subtitle: Text(annuaire.fiches[f]?.type ?? ''),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Retirer',
                    onPressed: () {
                      Navigator.of(context).pop();
                      retirer(f);
                    },
                  ),
                ),
              ),
          ],
          child: Chip(
            avatar: const Icon(Icons.people_outline, size: 16),
            label: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${liees.length} fiches'),
              const Icon(Icons.arrow_drop_down, size: 18),
            ]),
            visualDensity: VisualDensity.compact,
          ),
        )
      else
        for (final f in liees)
          InputChip(
            avatar: Icon(AnnuaireFiches.icone(annuaire.fiches[f]?.typeId ?? ''), size: 16),
            label: Text(annuaire.nom(f)),
            visualDensity: compact ? VisualDensity.compact : null,
            deleteButtonTooltipMessage: 'Retirer',
            onDeleted: () => retirer(f),
          ),
      if (libres > 0)
        IconButton(
          tooltip: citees > 0
              ? 'Lier une fiche : $citees citée${citees > 1 ? 's' : ''} dans le texte'
              : 'Lier un personnage, un lieu…',
          icon: Badge(
            isLabelVisible: citees > 0,
            label: Text('$citees'),
            child: const Icon(Icons.person_add_alt, size: 20),
          ),
          onPressed: lier,
        ),
      if (!compact && liees.isEmpty && libres == 0) const Text('Aucune fiche dans ce roman.'),
    ]);
  }
}
