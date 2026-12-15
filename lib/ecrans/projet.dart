import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../src/rust/api/projet.dart';
import 'analyse.dart';
import 'chronologie.dart';
import 'idees.dart';
import 'aide.dart';
import 'relations.dart';
import 'editeur.dart';
import 'fiche.dart';
import 'reglages.dart';
import '../stockage.dart';
import '../synchro.dart';
import 'saisie.dart';

enum Genre { scene, fiche, analyse, chronologie, idees, relations }

class Selection {
  const Selection(this.genre, this.chemin);
  final Genre genre;
  final String chemin;
}

/// Écran d'un roman : arborescence (chapitres, scènes, fiches) et zone de travail.
/// Sur grand écran l'arborescence reste à gauche ; sur téléphone, elle est dans un tiroir.
class EcranProjet extends StatefulWidget {
  const EcranProjet({super.key, required this.projetInitial});
  final ProjetInfo projetInitial;

  @override
  State<EcranProjet> createState() => _EcranProjetState();
}

class _EcranProjetState extends State<EcranProjet> {
  late ProjetInfo _projet = widget.projetInitial;
  Selection? _selection;
  final _cleScaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    final premiere = _projet.chapitres.expand((c) => c.scenes).firstOrNull;
    if (premiere != null) _selection = Selection(Genre.scene, premiere.chemin);
  }

  Future<void> _recharger() async {
    try {
      final p = await ouvrirRoman(_projet.racine);
      if (mounted) setState(() => _projet = p);
    } catch (e) {
      _erreur(e);
    }
  }

  void _erreur(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
  }

  void _choisir(Selection s) {
    setState(() => _selection = s);
    if (_cleScaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
  }

  Future<void> _nouveauChapitre() async {
    final t = await demanderTexte(context, titre: 'Nouveau chapitre', libelle: 'Titre', valeur: 'Nouveau chapitre');
    if (t == null) return;
    try {
      await creerChapitre(racine: _projet.racine, titre: t);
      await _recharger();
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _nouvelleScene(String chapitre) async {
    final t = await demanderTexte(context, titre: 'Nouvelle scène', libelle: 'Titre', valeur: 'Nouvelle scène');
    if (t == null) return;
    try {
      final c = await creerScene(racine: _projet.racine, chapitre: chapitre, titre: t);
      await _recharger();
      _choisir(Selection(Genre.scene, c));
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _nouvelleFiche(TypeFicheInfo type) async {
    final m = Modele.depuisJson(type.modeleJson);
    final t = await demanderTexte(context, titre: 'Nouvelle fiche : ${m.titreSingulier}', libelle: 'Nom');
    if (t == null) return;
    try {
      final c = await creerFiche(racine: _projet.racine, typeFiche: type.id, nom: t);
      await _recharger();
      _choisir(Selection(Genre.fiche, c));
    } catch (e) {
      _erreur(e);
    }
  }

  Widget _arborescence(BuildContext context) {
    final theme = Theme.of(context);
    final total = _projet.chapitres.expand((c) => c.scenes).fold<int>(0, (n, s) => n + s.mots);
    Widget entete(String texte, VoidCallback ajouter, String aide) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
          child: Row(children: [
            Expanded(child: Text(texte.toUpperCase(), style: theme.textTheme.labelSmall)),
            IconButton(icon: const Icon(Icons.add, size: 18), tooltip: aide, onPressed: ajouter),
          ]),
        );
    return ListView(
      children: [
        ListTile(
          title: Text(_projet.titre, style: theme.textTheme.titleMedium),
          subtitle: Text('$total mots'),
        ),
        entete('Manuscrit', _nouveauChapitre, 'Nouveau chapitre'),
        for (final chap in _projet.chapitres) ...[
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 4),
            child: Row(children: [
              Expanded(child: Text(chap.titre, style: theme.textTheme.titleSmall)),
              IconButton(icon: const Icon(Icons.add, size: 18), tooltip: 'Nouvelle scène', onPressed: () => _nouvelleScene(chap.chemin)),
            ]),
          ),
          for (final sc in chap.scenes)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 32, right: 16),
              selected: _selection?.chemin == sc.chemin,
              title: Text(sc.titre),
              trailing: Text('${sc.mots}', style: theme.textTheme.bodySmall),
              onTap: () => _choisir(Selection(Genre.scene, sc.chemin)),
            ),
        ],
        for (final type in _projet.typesFiches) ...[
          entete(Modele.depuisJson(type.modeleJson).titre, () => _nouvelleFiche(type), 'Nouvelle fiche'),
          for (final f in type.fiches)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 32, right: 16),
              selected: _selection?.chemin == f.chemin,
              title: Text(f.nom),
              onTap: () => _choisir(Selection(Genre.fiche, f.chemin)),
            ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _reglages([OngletReglages onglet = OngletReglages.apparence]) async {
    if (_cleScaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
    await EcranReglages.ouvrir(context, projet: _projet, onglet: onglet);
    await _recharger(); // les modèles de fiches ont pu changer
  }

  /// Bouton engrenage, en bas du panneau de gauche.
  Widget _piedPanneau(BuildContext context) => ListTileTheme(
      data: const ListTileThemeData(dense: true, visualDensity: VisualDensity(vertical: -2)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.lightbulb_outline),
          title: const Text('Boîte à idées'),
          selected: _selection?.genre == Genre.idees,
          onTap: () => _choisir(const Selection(Genre.idees, '')),
        ),
        ListTile(
          leading: const Icon(Icons.hub_outlined),
          title: const Text('Relations'),
          selected: _selection?.genre == Genre.relations,
          onTap: () => _choisir(const Selection(Genre.relations, '')),
        ),
        ListTile(
          leading: const Icon(Icons.view_timeline_outlined),
          title: const Text('Chronologie'),
          selected: _selection?.genre == Genre.chronologie,
          onTap: () => _choisir(const Selection(Genre.chronologie, '')),
        ),
        ListTile(
          leading: const Icon(Icons.insights_outlined),
          title: const Text('Analyse du manuscrit'),
          selected: _selection?.genre == Genre.analyse,
          onTap: () => _choisir(const Selection(Genre.analyse, '')),
        ),
        ListenableBuilder(
          listenable: Synchro.instance,
          builder: (context, _) {
            final s = Synchro.instance;
            if (!s.configuree) return const SizedBox.shrink();
            return ListTile(
              leading: s.etat == EtatSynchro.enCours
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(s.etat == EtatSynchro.erreur ? Icons.cloud_off_outlined : Icons.sync),
              title: const Text('Synchroniser'),
              subtitle: Text(s.resume, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: s.etat == EtatSynchro.enCours ? null : _synchroniser,
            );
          },
        ),
        Row(children: [
          Expanded(
            child: ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Réglages'),
              onTap: _reglages,
            ),
          ),
          IconButton(
            tooltip: 'Aide : guide utilisateur et version',
            icon: const Icon(Icons.help_outline),
            onPressed: () {
              if (_cleScaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
              EcranAide.ouvrir(context);
            },
          ),
          const SizedBox(width: 8),
        ]),
      ]));

  /// Ferme l'éditeur (ce qui l'enregistre), synchronise, puis relit le roman.
  Future<void> _synchroniser() async {
    final avant = _selection;
    setState(() => _selection = null);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await synchroniserAvecMessage(context);
    await _recharger();
    if (mounted && avant != null) setState(() => _selection = avant);
  }

  Widget _contenu() {
    final s = _selection;
    if (s == null) return const Center(child: Text('Choisissez une scène ou une fiche.'));
    final chapitres = _projet.chapitres;
    final iChapitre = chapitres.indexWhere((c) => c.scenes.any((sc) => sc.chemin == s.chemin));
    return switch (s.genre) {
      Genre.scene when iChapitre < 0 => const Center(child: Text('Scène introuvable.')),
      Genre.scene => EditeurScene(
          key: ValueKey(s.chemin),
          projet: _projet,
          chapitre: chapitres[iChapitre],
          numeroChapitre: iChapitre + 1,
          onTypographie: () => _reglages(OngletReglages.ecriture),
          chemin: s.chemin,
          onModifie: _recharger,
          onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
        ),
      Genre.analyse => EcranAnalyse(
          key: ValueKey(_projet),
          projet: _projet,
          onOuvrirScene: (c) => _choisir(Selection(Genre.scene, c)),
        ),
      Genre.idees => EcranIdees(
          key: ValueKey(_projet.racine),
          projet: _projet,
          onModifie: _recharger,
          onOuvrirScene: (c) => _choisir(Selection(Genre.scene, c)),
        ),
      Genre.relations => EcranRelations(
          key: ValueKey(_projet),
          projet: _projet,
          onModifie: _recharger,
          onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
        ),
      Genre.chronologie => EcranChronologie(
          key: ValueKey(_projet),
          projet: _projet,
          onOuvrir: (genre, c) => _choisir(Selection(genre == 'scene' ? Genre.scene : Genre.fiche, c)),
        ),
      Genre.fiche => FormulaireFiche(
          key: ValueKey(s.chemin),
          projet: _projet,
          chemin: s.chemin,
          onModifie: _recharger,
          onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).width >= 840;
    return Scaffold(
      key: _cleScaffold,
      appBar: large ? null : AppBar(title: Text(_projet.titre)),
      drawer: large
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(children: [
                  Expanded(child: _arborescence(context)),
                  const Divider(height: 1),
                  _piedPanneau(context),
                ]),
              ),
            ),
      body: SafeArea(
        child: large
            ? Row(children: [
                SizedBox(
                  width: 280,
                  child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: Column(children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back),
                          tooltip: 'Mes romans',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      Expanded(child: _arborescence(context)),
                      const Divider(height: 1),
                      _piedPanneau(context),
                    ]),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _contenu()),
              ])
            : _contenu(),
      ),
    );
  }
}
