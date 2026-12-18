// Panneau de gauche, partie « Manuscrit » : regroupements (livres, parties…, à
// autant de niveaux que la structure du roman en prévoit), chapitres et scènes,
// pliables, avec glisser-déposer pour changer l'ordre ou le rangement.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import '../scenes.dart';
import 'fiche_scene.dart';
import '../src/rust/api/projet.dart';
import 'structures.dart';

enum GenreElement { livre, chapitre, scene }

/// Élément qu'on fait glisser.
class Glisse {
  const Glisse(this.genre, this.chemin);
  final GenreElement genre;
  final String chemin;
}

class ArbreManuscrit extends StatefulWidget {
  const ArbreManuscrit({
    super.key,
    required this.projet,
    required this.selection,
    required this.menuAjout,
    required this.onChoisirScene,
    required this.onAjouterAuChapitre,
    required this.onAjouterChapitre,
    required this.onNouveauLivre,
    required this.onDeplacer,
    required this.onRenommer,
    required this.onSupprimer,
    required this.onStructure,
    required this.onElementsSupprimes,
    required this.onHorsRecit,
  });

  final ProjetInfo projet;

  /// Chemin de la scène ouverte (pour la surligner et déplier son chapitre).
  final String? selection;

  /// Entrées du menu « + » (vide, importer un texte, importer depuis une image).
  final List<PopupMenuEntry<String>> Function(String vide) menuAjout;
  final void Function(String chemin) onChoisirScene;
  final void Function(String chapitre, String choix) onAjouterAuChapitre;

  /// `parent` : regroupement qui reçoit le chapitre, ou vide (racine du manuscrit).
  final void Function(String choix, String parent) onAjouterChapitre;

  /// Nouveau regroupement dans `parent` (vide : racine du manuscrit).
  final void Function(String parent) onNouveauLivre;
  final void Function(Glisse element, String parent, int position) onDeplacer;
  final void Function(GenreElement genre, String chemin, String titre) onRenommer;
  final void Function(GenreElement genre, String chemin, String titre) onSupprimer;

  /// Nouvelle structure du roman (`null` : suivre le réglage de l'application).
  final void Function(Niveaux? niveaux) onStructure;

  /// Classe un chapitre « hors récit » (true) ou le remet dans le récit (false).
  final void Function(ChapitreInfo chapitre, bool horsRecit) onHorsRecit;

  /// Ouvre la liste des éléments supprimés (pour les restaurer).
  final VoidCallback onElementsSupprimes;

  @override
  State<ArbreManuscrit> createState() => _ArbreManuscritState();
}

class _ArbreManuscritState extends State<ArbreManuscrit> {
  /// Livres repliés (dépliés par défaut) et chapitres dépliés (repliés par défaut).
  final Set<String> _livresPlies = {};
  final Set<String> _chapitresOuverts = {};

  /// Filtre des scènes (statut et/ou étiquette) ; aucun : tout est affiché.
  StatutScene? _filtreStatut;
  String? _filtreEtiquette;
  bool get _filtre => _filtreStatut != null || _filtreEtiquette != null;

  bool _garde(SceneInfo s) =>
      (_filtreStatut == null || StatutScene.depuis(s.statut, mots: s.mots) == _filtreStatut) &&
      (_filtreEtiquette == null || s.etiquettes.contains(_filtreEtiquette));

  bool get _mobile => Platform.isAndroid || Platform.isIOS;

  /// Structure complète du roman (avec la marque « sans scènes »).
  Niveaux get _structure => widget.projet.niveaux ?? Reglages.instance.niveaux;

  /// Regroupements au-dessus du chapitre.
  Niveaux get _niveaux => regroupements(_structure);

  /// Structure sans scènes : un chapitre montre directement son texte.
  bool get _sansScenes => sansScenes(_structure);

  /// Nom du niveau d'un regroupement selon sa profondeur (« Livre », « Partie »…).
  String _nomNiveau(int profondeur) =>
      profondeur < _niveaux.length ? _niveaux[profondeur] : (_niveaux.lastOrNull ?? 'Regroupement');

  LivreInfo? _livre(String chemin) => widget.projet.livres.where((l) => l.chemin == chemin).firstOrNull;

  @override
  void initState() {
    super.initState();
    _ouvrirSelection();
  }

  @override
  void didUpdateWidget(ArbreManuscrit ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.selection != widget.selection) _ouvrirSelection();
  }

  /// Le chapitre (et le livre) de la scène ouverte sont dépliés.
  void _ouvrirSelection() {
    final s = widget.selection;
    if (s == null) return;
    final chap = widget.projet.chapitres.where((c) => c.scenes.any((sc) => sc.chemin == s)).firstOrNull;
    if (chap == null) return;
    _chapitresOuverts.add(chap.chemin);
    for (var l = chap.livre; l != null; l = _livre(l)?.parent) {
      _livresPlies.remove(l);
    }
  }

  /// Chapitres contenus dans un regroupement, à toute profondeur.
  Iterable<ChapitreInfo> _chapitresDe(String livre) =>
      widget.projet.chapitres.where((c) => c.chemin.startsWith('$livre/'));

  int _mots(Iterable<ChapitreInfo> chapitres) =>
      chapitres.where((c) => !c.horsRecit).expand((c) => c.scenes).fold<int>(0, (n, s) => n + s.mots);

  /// Contenu direct d'un conteneur (vide : racine du manuscrit), dans l'ordre :
  /// regroupements et chapitres mêlés.
  List<(GenreElement, String)> _contenu(String parent) {
    final p = parent.isEmpty ? null : parent;
    final l = [
      for (final b in widget.projet.livres.where((b) => b.parent == p)) (GenreElement.livre, b.chemin),
      for (final c in widget.projet.chapitres.where((c) => c.livre == p)) (GenreElement.chapitre, c.chemin),
    ];
    l.sort((a, b) => a.$2.compareTo(b.$2));
    return l;
  }

  /// Chemins des éléments qu'un parent contient (pour calculer une position).
  List<String> _freres(GenreElement genre, String parent) {
    if (genre == GenreElement.scene) {
      return widget.projet.chapitres.where((c) => c.chemin == parent).firstOrNull?.scenes.map((s) => s.chemin).toList() ?? [];
    }
    return _contenu(parent).map((e) => e.$2).toList();
  }

  /// Un regroupement ne peut pas aller dans lui-même ni dans ce qu'il contient.
  bool _peutAllerDans(Glisse g, String parent) =>
      g.genre != GenreElement.livre || (parent != g.chemin && !parent.startsWith('${g.chemin}/'));

  /// Dépose `g` dans `parent`, juste avant `avant` (ou à la fin si `avant` est nul).
  void _deposer(Glisse g, String parent, {String? avant}) {
    final freres = _freres(g.genre, parent)..remove(g.chemin);
    final i = avant == null ? freres.length : freres.indexOf(avant);
    widget.onDeplacer(g, parent, i < 0 ? freres.length : i);
  }

  Widget _glissable(Glisse g, String titre, Widget enfant) {
    final retour = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(titre, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
    final enCours = Opacity(opacity: 0.4, child: enfant);
    return _mobile
        ? LongPressDraggable<Glisse>(data: g, feedback: retour, childWhenDragging: enCours, child: enfant)
        : Draggable<Glisse>(data: g, feedback: retour, childWhenDragging: enCours, child: enfant);
  }

  /// Zone de dépôt : surlignée quand un élément accepté la survole.
  Widget _cible({required bool Function(Glisse g) accepte, required void Function(Glisse g) depose, required Widget child}) {
    final theme = Theme.of(context);
    return DragTarget<Glisse>(
      onWillAcceptWithDetails: (d) => accepte(d.data),
      onAcceptWithDetails: (d) => depose(d.data),
      builder: (context, candidats, _) => DecoratedBox(
        decoration: BoxDecoration(
          border: candidats.isEmpty ? null : Border(top: BorderSide(color: theme.colorScheme.primary, width: 2)),
          color: candidats.isEmpty ? null : theme.colorScheme.primary.withValues(alpha: 0.08),
        ),
        child: child,
      ),
    );
  }

  Future<void> _menuElement(Offset position, GenreElement genre, String chemin, String titre) async {
    final chapitre = genre == GenreElement.chapitre ? widget.projet.chapitres.where((c) => c.chemin == chemin).firstOrNull : null;
    final choix = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, position.dy),
      items: [
        const PopupMenuItem(value: 'renommer', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Renommer…'), dense: true)),
        if (chapitre != null)
          PopupMenuItem(
            value: 'recit',
            child: ListTile(
              leading: Icon(chapitre.horsRecit ? Icons.auto_stories_outlined : Icons.article_outlined),
              title: Text(chapitre.horsRecit ? 'Remettre dans le récit' : 'Classer hors récit'),
              subtitle: Text(chapitre.horsRecit ? 'Numéroté, compté et analysé' : 'Avertissement, remerciements…'),
              dense: true,
            ),
          ),
        const PopupMenuItem(value: 'supprimer', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Supprimer…'), dense: true)),
      ],
    );
    if (choix == 'recit' && chapitre != null) widget.onHorsRecit(chapitre, !chapitre.horsRecit);
    if (choix == 'renommer') widget.onRenommer(genre, chemin, titre);
    if (choix == 'supprimer') widget.onSupprimer(genre, chemin, titre);
  }

  Widget _boutonMenu(GenreElement genre, String chemin, String titre) => Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.more_vert, size: 18),
          tooltip: genre == GenreElement.chapitre ? 'Renommer, hors récit, supprimer' : 'Renommer, supprimer',
          visualDensity: VisualDensity.compact,
          onPressed: () {
            final boite = context.findRenderObject() as RenderBox;
            _menuElement(boite.localToGlobal(boite.size.bottomLeft(Offset.zero)), genre, chemin, titre);
          },
        ),
      );

  // ------------------------------------------------------------------ lignes

  Widget _ligneLivre(LivreInfo livre) {
    final theme = Theme.of(context);
    final plie = _livresPlies.contains(livre.chemin);
    final contenu = _contenu(livre.chemin);
    final parent = livre.parent ?? '';
    final retrait = 20.0 * livre.niveau;
    final sousNiveau = livre.niveau + 1 < _niveaux.length ? _niveaux[livre.niveau + 1] : null;
    final ligne = _cible(
      // Un chapitre ou un regroupement de niveau inférieur va dedans ; un regroupement
      // de même niveau (ou plus haut) se place juste avant.
      accepte: (g) =>
          g.chemin != livre.chemin &&
          g.genre != GenreElement.scene &&
          _peutAllerDans(g, livre.chemin),
      depose: (g) {
        final niveauGlisse = g.genre == GenreElement.livre ? (_livre(g.chemin)?.niveau ?? 0) : 1 << 20;
        niveauGlisse > livre.niveau ? _deposer(g, livre.chemin) : _deposer(g, parent, avant: livre.chemin);
      },
      child: InkWell(
        onTap: () => setState(() => plie ? _livresPlies.remove(livre.chemin) : _livresPlies.add(livre.chemin)),
        onSecondaryTapDown: (d) => _menuElement(d.globalPosition, GenreElement.livre, livre.chemin, livre.titre),
        child: Padding(
          padding: EdgeInsets.only(left: 4 + retrait, right: 4),
          child: Row(children: [
            Icon(plie ? Icons.chevron_right : Icons.expand_more, size: 20),
            const SizedBox(width: 4),
            Tooltip(
              message: _nomNiveau(livre.niveau),
              child: Icon(Icons.collections_bookmark_outlined, size: 18, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(livre.titre, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600))),
            Text('${_mots(_chapitresDe(livre.chemin))}', style: theme.textTheme.bodySmall),
            PopupMenuButton<String>(
              icon: const Icon(Icons.add, size: 18),
              tooltip: sousNiveau == null ? 'Nouveau chapitre ici' : 'Ajouter : $sousNiveau ou chapitre',
              onSelected: (v) => v == 'groupe' ? widget.onNouveauLivre(livre.chemin) : widget.onAjouterChapitre(v, livre.chemin),
              itemBuilder: (_) => [
                if (sousNiveau != null) ...[
                  PopupMenuItem(
                    value: 'groupe',
                    child: ListTile(leading: const Icon(Icons.collections_bookmark_outlined), title: Text('Ajouter : $sousNiveau'), dense: true),
                  ),
                  const PopupMenuDivider(),
                ],
                ...widget.menuAjout('Nouveau chapitre vide'),
              ],
            ),
            _boutonMenu(GenreElement.livre, livre.chemin, livre.titre),
          ]),
        ),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _glissable(Glisse(GenreElement.livre, livre.chemin), livre.titre, ligne),
      if (!plie) ..._elements(contenu),
      if (!plie && contenu.isEmpty)
        _cible(
          accepte: (g) => g.genre != GenreElement.scene && _peutAllerDans(g, livre.chemin),
          depose: (g) => _deposer(g, livre.chemin),
          child: Padding(
            padding: EdgeInsets.fromLTRB(48 + retrait, 4, 16, 8),
            child: Text('Vide : + pour y créer ${sousNiveau == null ? 'un chapitre' : 'un élément'}, ou glissez-en un ici.',
                style: theme.textTheme.bodySmall),
          ),
        ),
    ]);
  }

  List<Widget> _elements(List<(GenreElement, String)> contenu) => [
        for (final (genre, chemin) in contenu)
          if (genre == GenreElement.livre)
            _ligneLivre(_livre(chemin)!)
          else
            _blocChapitre(widget.projet.chapitres.firstWhere((c) => c.chemin == chemin)),
      ];

  /// Chapitre d'une structure sans scènes : une seule ligne, qui ouvre son texte.
  Widget _chapitreSimple(ChapitreInfo chap, double retrait) {
    final theme = Theme.of(context);
    final parent = chap.livre ?? '';
    final texte = chap.scenes.firstOrNull;
    if (_filtre && (texte == null || !_garde(texte))) return const SizedBox.shrink();
    final ligne = _cible(
      accepte: (g) => g.chemin != chap.chemin && g.genre != GenreElement.scene && _peutAllerDans(g, parent),
      depose: (g) => _deposer(g, parent, avant: chap.chemin),
      child: GestureDetector(
        onSecondaryTapDown: (d) => _menuElement(d.globalPosition, GenreElement.chapitre, chap.chemin, chap.titre),
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 16 + retrait, right: 4),
          selected: texte != null && widget.selection == texte.chemin,
          leading: chap.horsRecit
              ? Tooltip(message: 'Hors récit : ni numéroté, ni compté, ni analysé', child: Icon(Icons.article_outlined, size: 16, color: theme.colorScheme.outline))
              : texte == null ? null : PastilleStatut(StatutScene.depuis(texte.statut, mots: texte.mots), taille: 8),
          minLeadingWidth: 8,
          title: Text(chap.titre,
              style: theme.textTheme.titleSmall?.copyWith(
                color: texte != null && widget.selection == texte.chemin ? theme.colorScheme.primary : null,
                fontStyle: chap.horsRecit ? FontStyle.italic : null,
              )),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (!chap.horsRecit) Text('${_mots([chap])}', style: theme.textTheme.bodySmall),
            _boutonMenu(GenreElement.chapitre, chap.chemin, chap.titre),
          ]),
          onTap: () => texte != null ? widget.onChoisirScene(texte.chemin) : widget.onAjouterAuChapitre(chap.chemin, 'auto'),
        ),
      ),
    );
    return _glissable(Glisse(GenreElement.chapitre, chap.chemin), chap.titre, ligne);
  }

  Widget _blocChapitre(ChapitreInfo chap) {
    final theme = Theme.of(context);
    final retrait = chap.livre == null ? 0.0 : 20.0 * ((_livre(chap.livre!)?.niveau ?? 0) + 1);
    // Sans scènes, un chapitre qui en a déjà plusieurs (roman d'avant le changement) les garde.
    if ((_sansScenes || chap.horsRecit) && chap.scenes.length <= 1) return _chapitreSimple(chap, retrait);
    final scenes = [for (final s in chap.scenes) if (_garde(s)) s];
    if (_filtre && scenes.isEmpty) return const SizedBox.shrink();
    final ouvert = _filtre || _chapitresOuverts.contains(chap.chemin);
    final parent = chap.livre ?? '';
    final ligne = _cible(
      accepte: (g) => g.chemin != chap.chemin && _peutAllerDans(g, parent),
      depose: (g) => g.genre == GenreElement.scene
          ? _deposer(g, chap.chemin)
          : _deposer(g, parent, avant: chap.chemin),
      child: InkWell(
        onTap: () => setState(() => ouvert ? _chapitresOuverts.remove(chap.chemin) : _chapitresOuverts.add(chap.chemin)),
        onSecondaryTapDown: (d) => _menuElement(d.globalPosition, GenreElement.chapitre, chap.chemin, chap.titre),
        child: Padding(
          padding: EdgeInsets.only(left: 4 + retrait, right: 4),
          child: Row(children: [
            Icon(ouvert ? Icons.expand_more : Icons.chevron_right, size: 20),
            const SizedBox(width: 4),
            Expanded(
                child: Text(chap.titre,
                    style: theme.textTheme.titleSmall?.copyWith(fontStyle: chap.horsRecit ? FontStyle.italic : null))),
            if (!chap.horsRecit) Text('${_mots([chap])}', style: theme.textTheme.bodySmall),
            if (!chap.horsRecit) PopupMenuButton<String>(
              icon: const Icon(Icons.add, size: 18),
              tooltip: 'Nouvelle scène',
              onSelected: (v) {
                setState(() => _chapitresOuverts.add(chap.chemin));
                widget.onAjouterAuChapitre(chap.chemin, v);
              },
              itemBuilder: (_) => widget.menuAjout('Nouvelle scène vide'),
            ),
            _boutonMenu(GenreElement.chapitre, chap.chemin, chap.titre),
          ]),
        ),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _glissable(Glisse(GenreElement.chapitre, chap.chemin), chap.titre, ligne),
      if (ouvert)
        for (final sc in scenes)
          _cible(
            accepte: (g) => g.genre == GenreElement.scene && g.chemin != sc.chemin,
            depose: (g) => _deposer(g, chap.chemin, avant: sc.chemin),
            child: _glissable(
              Glisse(GenreElement.scene, sc.chemin),
              sc.titre,
              GestureDetector(
                onSecondaryTapDown: (d) => _menuElement(d.globalPosition, GenreElement.scene, sc.chemin, sc.titre),
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.only(left: 40 + retrait, right: 16),
                  selected: widget.selection == sc.chemin,
                  leading: PastilleStatut(StatutScene.depuis(sc.statut, mots: sc.mots), taille: 8),
                  minLeadingWidth: 8,
                  title: Text(sc.titre),
                  trailing: Text('${sc.mots}', style: theme.textTheme.bodySmall),
                  onTap: () => widget.onChoisirScene(sc.chemin),
                ),
              ),
            ),
          ),
      if (ouvert && chap.scenes.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(44 + retrait, 2, 16, 6),
          child: Text('Aucune scène', style: theme.textTheme.bodySmall),
        ),
    ]);
  }

  String _resumeFiltre() {
    final toutes = widget.projet.chapitres.expand((c) => c.scenes).toList();
    final n = toutes.where(_garde).length;
    final quoi = [if (_filtreStatut != null) _filtreStatut!.libelle, if (_filtreEtiquette != null) '#$_filtreEtiquette'].join(', ');
    return '$quoi : $n ${_sansScenes ? 'chapitre' : 'scène'}${n > 1 ? 's' : ''} sur ${toutes.length}';
  }

  Widget _boutonFiltre() {
    final scenes = widget.projet.chapitres.expand((c) => c.scenes).toList();
    final etiquettes = etiquettesDuRoman(widget.projet);
    int nombre(StatutScene st) => scenes.where((s) => StatutScene.depuis(s.statut, mots: s.mots) == st).length;
    return PopupMenuButton<Object>(
      icon: Icon(_filtre ? Icons.filter_alt : Icons.filter_alt_outlined, size: 18),
      tooltip: 'Filtrer par statut ou étiquette',
      constraints: const BoxConstraints(minWidth: 240),
      onSelected: (v) => setState(() {
        if (v is StatutScene) _filtreStatut = _filtreStatut == v ? null : v;
        if (v is String) _filtreEtiquette = _filtreEtiquette == v ? null : v;
      }),
      itemBuilder: (_) => [
        const PopupMenuItem(enabled: false, child: Text('Statut')),
        for (final st in StatutScene.values)
          CheckedPopupMenuItem<Object>(
            value: st,
            checked: _filtreStatut == st,
            child: Row(children: [PastilleStatut(st), const SizedBox(width: 8), Expanded(child: Text(st.libelle)), Text('${nombre(st)}')]),
          ),
        if (etiquettes.isNotEmpty) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(enabled: false, child: Text('Étiquette')),
          for (final e in etiquettes)
            CheckedPopupMenuItem<Object>(value: e, checked: _filtreEtiquette == e, child: Text('#$e')),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.projet;
    final propres = p.niveaux;
    final niveaux = _niveaux;
    final structure = _structure;
    // Un nouveau chapitre créé depuis l'en-tête va dans le dernier regroupement du niveau le plus bas.
    final dernier = p.livres.where((l) => l.niveau == niveaux.length - 1).lastOrNull?.chemin ??
        p.livres.lastOrNull?.chemin ??
        '';
    final structures = [
      for (final s in Reglages.instance.structures) s,
      if (propres != null && !Reglages.instance.structures.any((s) => memesNiveaux(s, propres))) propres,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cible(
        accepte: (g) => g.genre != GenreElement.scene,
        depose: (g) => _deposer(g, ''),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
          child: Row(children: [
            Expanded(child: Text('MANUSCRIT', style: theme.textTheme.labelSmall)),
            _boutonFiltre(),
            PopupMenuButton<String>(
              icon: const Icon(Icons.add, size: 18),
              tooltip: niveaux.isEmpty ? 'Nouveau chapitre' : 'Ajouter : ${niveaux.first} ou chapitre',
              onSelected: (v) => v == 'groupe' ? widget.onNouveauLivre('') : widget.onAjouterChapitre(v, dernier),
              itemBuilder: (_) => [
                if (niveaux.isNotEmpty) ...[
                  PopupMenuItem(
                    value: 'groupe',
                    child: ListTile(leading: const Icon(Icons.collections_bookmark_outlined), title: Text('Ajouter : ${niveaux.first}'), dense: true),
                  ),
                  const PopupMenuDivider(),
                ],
                ...widget.menuAjout(dernier.isNotEmpty ? 'Nouveau chapitre (à la fin)' : 'Nouveau chapitre vide'),
              ],
            ),
            PopupMenuButton<int>(
              icon: const Icon(Icons.more_vert, size: 18),
              tooltip: 'Structure, éléments supprimés',
              onSelected: (i) async {
                if (i == -3) return widget.onElementsSupprimes();
                if (i == -2) {
                  final n = await demanderStructure(context, initiale: structure);
                  if (n == null) return;
                  retenirStructure(n);
                  return widget.onStructure(n);
                }
                widget.onStructure([...structures[i]]);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(enabled: false, child: Text('Structure de ce roman')),
                for (final (i, s) in structures.indexed)
                  CheckedPopupMenuItem(value: i, checked: propres != null && memesNiveaux(propres, s), child: Text(nomStructure(s))),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: -2,
                  child: ListTile(leading: Icon(Icons.add), title: Text('Nouvelle structure…'), dense: true),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: -3,
                  child: ListTile(leading: Icon(Icons.restore_from_trash_outlined), title: Text('Éléments supprimés…'), dense: true),
                ),
              ],
            ),
          ]),
        ),
      ),
      if (_filtre)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(children: [
            Expanded(child: Text(_resumeFiltre(), style: theme.textTheme.bodySmall)),
            TextButton(
              onPressed: () => setState(() {
                _filtreStatut = null;
                _filtreEtiquette = null;
              }),
              child: const Text('Tout afficher'),
            ),
          ]),
        ),
      ..._elements(_contenu('')),
      if (!_mobile && p.chapitres.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(_sansScenes ? 'Glissez un chapitre ou un regroupement pour le déplacer.' : 'Glissez une scène, un chapitre ou un regroupement pour le déplacer.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
        ),
    ]);
  }
}
