import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


import '../conflits.dart';
import '../journal.dart';
import '../lecture.dart';
import '../modele.dart';
import '../recit.dart';
import '../scenes.dart' show Statuts;
import '../reglages.dart';
import '../romans.dart' show mettreDeCote;
import '../src/rust/api/projet.dart';
import 'analyse.dart';
import 'apercu.dart';
import 'arbre_manuscrit.dart';
import 'chronologie.dart';
import 'conflits.dart';
import 'idees.dart';
import 'objectifs.dart';
import 'elements_supprimes.dart';
import 'panneau_parties.dart';
import 'plan.dart';
import 'structure.dart';
import 'cartes.dart';
import 'lexique.dart';
import 'aide.dart';
import 'relations.dart';
import 'editeur.dart';
import 'assistant_ia.dart';
import 'export.dart';
import 'import_texte.dart';
import 'import_ia.dart';
import '../import_manuscrit.dart' show DocumentLu, extensionsManuscrit, lireDocumentManuscrit, typesIosManuscrit;
import 'fiche.dart';
import 'reglages.dart';
import '../stockage.dart';
import '../synchro.dart';
import '../analyses.dart' show PassageDemande;
import '../modifications.dart';
import '../positions.dart';
import 'recherche_manuscrit.dart';
import 'saisie.dart';
import 'univers.dart';
import 'icone_ia.dart';

enum Genre { scene, fiche, analyse, chronologie, idees, relations, univers, assistant, objectifs, plan, cartes, lexique, structure }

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

  /// Section « Univers » du panneau dépliée, et types de fiches dépliés (fermés par défaut).
  bool _universOuvert = true;

  /// Mode concentration : l'éditeur seul, sans panneau ni barre de titre.
  bool _concentration = false;
  final Set<String> _typesOuverts = {};
  final _cleScaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_touche);
    _selection = _selectionInitiale();
    _chargerConflits();
    Synchro.instance.addListener(_apresSynchro);
    Statuts.instance.addListener(_statutsChanges);
    Reglages.instance.ouvrirRoman(_projet.racine);
    JournalEcriture.instance.ouvrir(_projet.racine);
    JournalEcriture.instance.onFinSprint = _finSprint;
    _fixerStructure();
  }

  /// En rouvrant le roman : l'élément qu'on avait quitté (scène, fiche, plan…), sinon la première scène.
  Selection? _selectionInitiale() {
    final scenes = _projet.chapitres.expand((c) => c.scenes).map((s) => s.chemin).toList();
    final p = Positions.instance.de(_projet.racine);
    if (p != null && scenes.contains(p.scene)) _derniereScene = p.scene;
    final genre = Genre.values.where((g) => g.name == p?.genre).firstOrNull;
    final chemin = p?.chemin ?? '';
    if (genre != null) {
      final existe = switch (genre) {
        Genre.scene => scenes.contains(chemin),
        Genre.fiche => _projet.typesFiches.any((t) => t.fiches.any((f) => f.chemin == chemin)),
        _ => true,
      };
      if (existe) return Selection(genre, chemin);
    }
    final premiere = _derniereScene ?? scenes.firstOrNull;
    return premiere == null ? null : Selection(Genre.scene, premiere);
  }

  /// Roman d'avant 0.28 qui suivait la structure des réglages de l'application : elle
  /// est inscrite dans le roman, pour être la même sur tous les appareils synchronisés.
  Future<void> _fixerStructure() async {
    if (_projet.niveaux != null) return;
    final n = [...Reglages.instance.niveaux];
    try {
      await definirNiveaux(racine: _projet.racine, propres: n, avant: regroupements(n), apres: regroupements(n));
      await _recharger();
    } catch (_) {}
  }

  /// Copies créées par des conflits de synchronisation (tous romans confondus).
  List<Conflit> _conflits = const [];

  Future<void> _chargerConflits() async {
    try {
      final l = await listerConflits(await _dossierConflits());
      if (mounted) setState(() => _conflits = l);
    } catch (_) {}
  }

  /// Le dossier des romans (synchronisé), ou le roman seul s'il est rangé ailleurs.
  Future<String> _dossierConflits() async {
    final romans = (await dossierRomans()).path;
    return _projet.racine.startsWith(romans) ? romans : _projet.racine;
  }

  /// Statuts des scènes modifiés dans les réglages : pastilles et listes à jour.
  void _statutsChanges() {
    if (mounted) setState(() {});
  }

  void _apresSynchro() {
    if (Synchro.instance.etat == EtatSynchro.enCours) return;
    _chargerConflits();
    // Réglages d'impression, objectifs et journal peut-être modifiés sur un autre appareil.
    Reglages.instance.ouvrirRoman(_projet.racine);
    JournalEcriture.instance.relire();
  }

  void _finSprint(int mots, Duration duree) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.timer_outlined),
        title: const Text('Sprint terminé'),
        content: Text('${mots >= 0 ? '+' : ''}$mots mot${mots.abs() > 1 ? 's' : ''} en ${dureeLisible(duree.inSeconds)}.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
  }

  /// Ouvre l'écran des conflits (l'éditeur est fermé avant, pour enregistrer), puis relit le roman.
  Future<void> _ouvrirConflits({String? premier}) async {
    if (_tiroirOuvert) Navigator.of(context).pop();
    final avant = _selection;
    setState(() => _selection = null);
    final dossier = await _dossierConflits();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await EcranConflits.ouvrir(context, dossier: dossier, premier: premier);
    await _recharger();
    await _chargerConflits();
    if (!mounted) return;
    // La scène ouverte a pu disparaître (copie de conflit écartée ou renommée) : on revient à son original.
    final existe = avant != null && await File('${_projet.racine}${Platform.pathSeparator}${avant.chemin}').exists();
    if (!mounted) return;
    setState(() {
      if (existe) {
        _selection = avant;
      } else if (avant != null && estCopieConflit(avant.chemin)) {
        _selection = Selection(avant.genre, originalDe(avant.chemin));
      }
    });
  }

  @override
  void dispose() {
    final s = _selection ?? (_derniereScene == null ? null : Selection(Genre.scene, _derniereScene!));
    if (s != null) Positions.instance.retenirElement(_projet.racine, s.genre.name, s.chemin);
    HardwareKeyboard.instance.removeHandler(_touche);
    Synchro.instance.removeListener(_apresSynchro);
    Statuts.instance.removeListener(_statutsChanges);
    Reglages.instance.fermerRoman(_projet.racine);
    if (JournalEcriture.instance.onFinSprint == _finSprint) JournalEcriture.instance.onFinSprint = null;
    JournalEcriture.instance.fermer();
    LectureVoix.instance.liberer();
    super.dispose();
  }

  /// Raccourcis valables partout dans le roman : Échap quitte le mode
  /// concentration ; Ctrl + N nouvelle scène (nouveau chapitre sans scènes) ; Ctrl + P aperçu du livre ;
  /// Ctrl + plus / moins / 0 taille du texte.
  bool _touche(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey;
    if (_concentration && k == LogicalKeyboardKey.escape) {
      setState(() => _concentration = false);
      return true;
    }
    final clavier = HardwareKeyboard.instance;
    if (!clavier.isControlPressed || clavier.isAltPressed || clavier.isMetaPressed) return false;
    if (k == LogicalKeyboardKey.keyN && !clavier.isShiftPressed) {
      final sel = _selection;
      final chapitres = _projet.chapitres;
      if (chapitres.isEmpty) return false;
      final chap = sel?.genre == Genre.scene
          ? chapitres.firstWhere((c) => c.scenes.any((sc) => sc.chemin == sel!.chemin), orElse: () => chapitres.last)
          : chapitres.last;
      sansScenes(_niveaux) ? _nouveauChapitre(chap.livre ?? '') : _nouvelleScene(chap.chemin);
      return true;
    }
    if (k == LogicalKeyboardKey.keyP && !clavier.isShiftPressed) {
      final sel = _selection;
      EcranApercu.ouvrir(context, _projet, sceneDepart: sel?.genre == Genre.scene ? sel!.chemin : null);
      return true;
    }
    final plus = k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd;
    final moins = k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract;
    final zero = k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.numpad0 || k == const LogicalKeyboardKey(0xe0);
    if (plus || moins || zero) {
      Reglages.instance.modifier((r) {
        double regler(double t) => zero ? 18 : (t + (plus ? 1 : -1)).clamp(12, 40).toDouble();
        if (_concentration) {
          r.tailleConcentration = zero ? 20 : regler(r.tailleConcentration);
        } else {
          r.tailleTexte = regler(r.tailleTexte);
        }
      });
      return true;
    }
    return false;
  }

  /// Nombre de mots d'une scène en cours de frappe : affiché tout de suite dans l'arbre,
  /// sans attendre l'enregistrement.
  void _motsEnDirect(String chemin, int mots) {
    if (!mounted) return;
    for (final ch in _projet.chapitres) {
      final i = ch.scenes.indexWhere((s) => s.chemin == chemin);
      if (i < 0) continue;
      final s = ch.scenes[i];
      if (s.mots == mots) return;
      try {
        ch.scenes[i] = SceneInfo(chemin: s.chemin, titre: s.titre, statut: s.statut, etiquettes: s.etiquettes, mots: mots);
      } on UnsupportedError {
        return;
      }
      setState(() {});
      return;
    }
  }

  Future<void> _recharger() async {
    try {
      final p = await ouvrirRoman(_projet.racine);
      if (mounted) setState(() => _projet = p);
      _chargerConflits();
    } catch (e) {
      _erreur(e);
    }
  }

  void _erreur(Object e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
  }

  /// Un des panneaux coulissants (manuscrit à gauche, menu à droite) est ouvert.
  bool get _tiroirOuvert =>
      (_cleScaffold.currentState?.isDrawerOpen ?? false) || (_cleScaffold.currentState?.isEndDrawerOpen ?? false);

  /// Dernière scène ouverte (bouton « Écrire » de l'interface compacte).
  String? _derniereScene;

  /// Revient à l'écriture : la dernière scène ouverte, sinon la première.
  void _ecrire() {
    final scenes = _projet.chapitres.expand((c) => c.scenes).map((s) => s.chemin).toList();
    final c = scenes.contains(_derniereScene) ? _derniereScene : scenes.firstOrNull;
    if (c != null) _choisir(Selection(Genre.scene, c));
  }

  void _choisir(Selection s) {
    if (s.genre == Genre.scene) _derniereScene = s.chemin;
    setState(() {
      _selection = s;
      if (s.genre == Genre.fiche) {
        final type = _projet.typesFiches.where((t) => t.fiches.any((f) => f.chemin == s.chemin)).firstOrNull;
        if (type != null) {
          _typesOuverts.add(type.id);
          _universOuvert = true;
        }
      }
    });
    if (_tiroirOuvert) Navigator.of(context).pop();
  }

  Future<void> _nouveauChapitre([String parent = '']) async {
    final t = await demanderTexte(context, titre: 'Nouveau chapitre', libelle: 'Titre', valeur: 'Nouveau chapitre');
    if (t == null) return;
    try {
      final ch = await creerChapitreDans(racine: _projet.racine, parent: parent, titre: t);
      await _recharger();
      final premiere = _projet.chapitres.where((c) => c.chemin == ch).firstOrNull?.scenes.firstOrNull;
      if (premiere != null) {
        _choisir(Selection(Genre.scene, premiere.chemin));
      } else if (sansScenes(_niveaux)) {
        await _ajouterAuChapitre(ch, 'auto');
      }
    } catch (e) {
      _erreur(e);
    }
  }

  /// Crée une scène avec un texte importé (fichier ou image lue par l'IA).
  Future<void> _sceneImportee(String chapitre, TexteImporte t) async {
    try {
      final c = await creerScene(racine: _projet.racine, chapitre: chapitre, titre: t.titre);
      final doc = await lireDocument(racine: _projet.racine, chemin: c);
      await ecrireDocument(racine: _projet.racine, chemin: c, metaJson: doc.metaJson, corps: t.texte);
      await _recharger();
      _choisir(Selection(Genre.scene, c));
    } catch (e) {
      _erreur(e);
    }
  }

  /// Menu « + » d'un chapitre : scène vide, texte importé, ou image lue par l'IA.
  Future<void> _ajouterAuChapitre(String chapitre, String choix) async {
    switch (choix) {
      case 'auto':
        // Structure sans scènes : le texte du chapitre, créé à la première ouverture.
        try {
          final titre = _projet.chapitres.where((c) => c.chemin == chapitre).firstOrNull?.titre ?? 'Texte';
          final c = await creerScene(racine: _projet.racine, chapitre: chapitre, titre: titre);
          await _recharger();
          _choisir(Selection(Genre.scene, c));
        } catch (e) {
          _erreur(e);
        }
      case 'vide':
        await _nouvelleScene(chapitre);
      case 'ia':
        await _importAvecIa(chapitre: chapitre);
      default:
        final t = await _texteAImporter(choix);
        if (t != null) await _sceneImportee(chapitre, t);
    }
  }

  /// « Import avec IA » : un manuscrit (DOCX, ODT, Markdown) ajouté au roman, découpé en
  /// scènes par l'IA, avec les fiches des personnages et lieux repérés.
  Future<void> _importAvecIa({String? chapitre, String parent = ''}) async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Manuscrits (Word, LibreOffice, Markdown)', extensions: extensionsManuscrit, uniformTypeIdentifiers: typesIosManuscrit),
    ]);
    if (f == null || !mounted) return;
    DocumentLu doc;
    try {
      doc = await lireDocumentManuscrit(f.path);
    } catch (e) {
      _erreur('lecture impossible : $e');
      return;
    }
    if (!mounted) return;
    await Modifications.instance.toutEnregistrer();
    await enregistrementsTermines();
    if (!mounted) return;
    final premiere = await ouvrirImportIa(context, _projet, doc, chapitre: chapitre, parent: parent);
    if (premiere == null) return;
    await _recharger();
    if (premiere.isNotEmpty) _choisir(Selection(Genre.scene, premiere));
  }

  /// Texte à importer selon l'entrée choisie dans un menu « + ».
  Future<TexteImporte?> _texteAImporter(String choix) async {
    final TexteImporte? t;
    if (choix == 'texte' || choix == 'texte-corrige') {
      t = await importerFichierTexte(corriger: choix == 'texte-corrige');
    } else if (choix == 'coller') {
      t = await collerAvecCorrections(context);
    } else {
      t = await importerDepuisImages(context);
    }
    final n = t?.corrections;
    if (n != null && mounted) {
      final actives = Reglages.instance.typoCorriger.values.any((v) => v);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(!actives
            ? 'Aucune correction automatique n\'est activée (Réglages → Écriture) : texte importé tel quel.'
            : n == 0
                ? 'Texte importé : aucune correction typographique nécessaire.'
                : 'Texte importé : $n caractère${n > 1 ? 's' : ''} corrigé${n > 1 ? 's' : ''}.'),
      ));
    }
    return t;
  }

  /// Menu « + » du manuscrit : chapitre vide, ou chapitre créé depuis un texte (fichier ou
  /// presse-papiers, corrigé ou non) ou une image.
  Future<void> _ajouterChapitre(String choix, [String parent = '']) async {
    if (choix == 'vide') return _nouveauChapitre(parent);
    if (choix == 'ia') return _importAvecIa(parent: parent);
    final t = await _texteAImporter(choix);
    if (t == null) return;
    try {
      final ch = await creerChapitreDans(racine: _projet.racine, parent: parent, titre: t.titre);
      await _recharger();
      // Le chapitre neuf contient une première scène vide : on y met le texte.
      final chap = _projet.chapitres.where((c) => c.chemin == ch).firstOrNull;
      final premiere = chap?.scenes.firstOrNull;
      if (premiere != null) {
        final doc = await lireDocument(racine: _projet.racine, chemin: premiere.chemin);
        await ecrireDocument(racine: _projet.racine, chemin: premiere.chemin, metaJson: doc.metaJson, corps: t.texte);
        await _recharger();
        _choisir(Selection(Genre.scene, premiere.chemin));
      } else {
        await _sceneImportee(ch, t);
      }
    } catch (e) {
      _erreur(e);
    }
  }

  /// Niveaux qui s'appliquent à ce roman (les siens, ou ceux de l'application).
  Niveaux get _niveaux => _projet.niveaux ?? Reglages.instance.niveaux;

  /// Nouveau regroupement (livre, partie…) dans `parent` (vide : racine du manuscrit).
  Future<void> _nouveauLivre(String parent) async {
    final profondeur = parent.isEmpty ? 0 : (_projet.livres.where((l) => l.chemin == parent).firstOrNull?.niveau ?? -1) + 1;
    final groupes = regroupements(_niveaux);
    final nom = profondeur < groupes.length ? groupes[profondeur] : (groupes.lastOrNull ?? 'Livre');
    final n = _projet.livres.where((l) => (l.parent ?? '') == parent).length + 1;
    final t = await demanderTexte(context, titre: 'Nouveau : $nom', libelle: 'Titre', valeur: '$nom ${_romain(n)}');
    if (t == null) return;
    try {
      await creerLivreDans(racine: _projet.racine, parent: parent, titre: t);
      await _recharger();
    } catch (e) {
      _erreur(e);
    }
  }

  static String _romain(int n) {
    const valeurs = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
    const lettres = ['M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I'];
    final s = StringBuffer();
    for (var i = 0; i < valeurs.length; i++) {
      while (n >= valeurs[i]) {
        s.write(lettres[i]);
        n -= valeurs[i];
      }
    }
    return s.toString();
  }

  /// Modifie la structure du manuscrit (déplacer, renommer, supprimer) : l'éditeur est
  /// fermé avant (ce qui l'enregistre), puis la sélection suit les fichiers renommés.
  Future<void> _modifierStructure(Future<List<(String, String)>> Function() action) async {
    final avant = _selection;
    setState(() => _selection = null);
    await WidgetsBinding.instance.endOfFrame;
    var sel = avant;
    try {
      final renommes = await action();
      if (sel != null) {
        var c = sel.chemin;
        for (final (a, b) in renommes) {
          if (c == a) {
            c = b;
          } else if (c.startsWith('$a/')) {
            c = b + c.substring(a.length);
          }
        }
        sel = Selection(sel.genre, c);
      }
    } catch (e) {
      _erreur(e);
    }
    await _recharger();
    if (!mounted) return;
    // Écran sans fichier (plan, analyse…) : on y reste.
    final existe = sel != null &&
        (sel.chemin.isEmpty || await File('${_projet.racine}${Platform.pathSeparator}${sel.chemin}').exists());
    if (!mounted) return;
    setState(() => _selection = existe ? sel : _projet.chapitres.expand((c) => c.scenes).map((s) => Selection(Genre.scene, s.chemin)).firstOrNull);
  }

  static const _noms = {GenreElement.livre: 'cet élément', GenreElement.chapitre: 'le chapitre', GenreElement.scene: 'la scène'};

  /// Classe un chapitre « hors récit » : un seul texte (ses scènes sont réunies), ni
  /// numéroté, ni compté, ni analysé. En-tête `hors_recit: true` de `_chapitre.md`.
  Future<void> _classerHorsRecit(ChapitreInfo chap, bool horsRecit) async {
    if (horsRecit && chap.scenes.length > 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('« ${chap.titre} » hors récit'),
          content: SizedBox(
            width: 460,
            child: Text('Une page hors récit n\'a qu\'un seul texte : les ${chap.scenes.length} scènes de ce chapitre '
                'seront réunies, dans l\'ordre, dans la première. Les autres sont rangées dans les éléments supprimés.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Réunir et classer')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await Modifications.instance.toutEnregistrer();
    await enregistrementsTermines();
    try {
      final racine = _projet.racine;
      if (horsRecit && chap.scenes.length > 1) {
        final premiere = chap.scenes.first;
        final doc = await lireDocument(racine: racine, chemin: premiere.chemin);
        final textes = [doc.corps.trim()];
        for (final sc in chap.scenes.skip(1)) {
          textes.add((await lireDocument(racine: racine, chemin: sc.chemin)).corps.trim());
        }
        await ecrireDocument(
            racine: racine, chemin: premiere.chemin, metaJson: doc.metaJson, corps: '${textes.where((t) => t.isNotEmpty).join('\n\n')}\n');
        for (final sc in chap.scenes.skip(1)) {
          await mettreDeCote(racine, sc.chemin);
        }
      } else if (horsRecit && chap.scenes.isEmpty) {
        await creerScene(racine: racine, chapitre: chap.chemin, titre: chap.titre);
      }
      final fichier = '${chap.chemin}/_chapitre.md';
      var meta = <String, dynamic>{'titre': chap.titre};
      var corps = '';
      try {
        final d = await lireDocument(racine: racine, chemin: fichier);
        meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
        corps = d.corps;
      } catch (_) {}
      if (horsRecit) {
        meta['hors_recit'] = true;
      } else {
        meta.remove('hors_recit');
      }
      await ecrireDocument(racine: racine, chemin: fichier, metaJson: jsonEncode(meta), corps: corps);
      final avant = _selection;
      setState(() => _selection = null);
      await _recharger();
      if (mounted) setState(() => _selection = avant != null && _projet.chapitres.any((c) => c.scenes.any((s) => s.chemin == avant.chemin)) ? avant : null);
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _renommerElement(GenreElement genre, String chemin, String titre) async {
    final t = await demanderTexte(context, titre: 'Renommer ${_noms[genre]}', libelle: 'Titre', valeur: titre);
    if (t == null || t.trim().isEmpty || t == titre) return;
    await _modifierStructure(() async {
      final n = await renommerElement(racine: _projet.racine, element: chemin, titre: t.trim());
      return [(chemin, n)];
    });
  }

  Future<void> _supprimerElement(GenreElement genre, String chemin, String titre) async {
    final contenu = switch (genre) {
      GenreElement.livre => ' et tout ce qu\'il contient',
      GenreElement.chapitre => ' et toutes ses scènes',
      GenreElement.scene => '',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Supprimer « $titre » ?'),
        content: SizedBox(
          width: 460,
          child: Text('${_noms[genre]![0].toUpperCase()}${_noms[genre]!.substring(1)}$contenu '
              "quitte le roman. Une copie est rangée dans le dossier de l'application (elements-supprimes), "
              'au cas où.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await _modifierStructure(() async {
      await mettreDeCote(_projet.racine, chemin);
      return const [];
    });
  }

  /// Change la structure du roman (`propres` nul : suivre les réglages de l'application).
  Future<void> _changerStructure(Niveaux? propres) async {
    final structure = propres ?? Reglages.instance.niveaux;
    final avant = regroupements(_niveaux);
    final apres = regroupements(structure);
    String cle(String n) => n.toLowerCase();
    final retires = [for (final n in avant) if (!apres.map(cle).contains(cle(n))) n];
    final ajoutes = [for (final n in apres) if (!avant.map(cle).contains(cle(n))) n];
    final aRetirer = retires.isNotEmpty && _projet.livres.isNotEmpty;
    // Passage à « Chapitre » seul alors que des chapitres ont plusieurs scènes.
    final plusieurs = sansScenes(structure) && !sansScenes(_niveaux) && _projet.chapitres.any((c) => c.scenes.length > 1);
    if (aRetirer || plusieurs || (ajoutes.isNotEmpty && _projet.chapitres.isNotEmpty)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Passer à « ${nomStructure(structure)} » ?'),
          content: SizedBox(
            width: 460,
            child: Text([
              if (aRetirer)
                'Niveau${retires.length > 1 ? 'x' : ''} retiré${retires.length > 1 ? 's' : ''} : ${retires.join(', ')}. '
                    'Leur contenu prend leur place, dans le même ordre.',
              if (ajoutes.isNotEmpty)
                'Niveau${ajoutes.length > 1 ? 'x' : ''} ajouté${ajoutes.length > 1 ? 's' : ''} : ${ajoutes.join(', ')}. '
                    'Le contenu existant est rangé dans un premier élément (« ${ajoutes.first} I »), que vous pourrez renommer.',
              if (plusieurs)
                'Les chapitres qui ont déjà plusieurs scènes les gardent et les affichent ; '
                    'les autres montrent directement leur texte.',
              'Les textes ne changent pas.',
            ].join('\n\n')),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continuer')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _modifierStructure(() async {
      final p1 = await ouvrirRoman(_projet.racine);
      await definirNiveaux(racine: _projet.racine, propres: propres, avant: avant, apres: apres);
      final p2 = await ouvrirRoman(_projet.racine);
      // Correspondance des scènes : même ordre de lecture avant et après.
      final a = p1.chapitres.expand((c) => c.scenes).map((s) => s.chemin).toList();
      final b = p2.chapitres.expand((c) => c.scenes).map((s) => s.chemin).toList();
      return [for (var i = 0; i < a.length && i < b.length; i++) (a[i], b[i])];
    });
  }

  List<PopupMenuEntry<String>> _menuAjout(String vide) => [
    PopupMenuItem(
      value: 'vide',
      child: ListTile(leading: const Icon(Icons.add), title: Text(vide), dense: true),
    ),
    const PopupMenuItem(
      value: 'texte',
      child: ListTile(leading: Icon(Icons.description_outlined), title: Text('Importer un texte'), dense: true),
    ),
    const PopupMenuItem(
      value: 'texte-corrige',
      child: ListTile(leading: Icon(Icons.auto_fix_high), title: Text('Importer avec corrections'), dense: true),
    ),
    const PopupMenuItem(
      value: 'coller',
      child: ListTile(leading: Icon(Icons.content_paste_go), title: Text('Coller avec corrections'), dense: true),
    ),
    const PopupMenuItem(
      value: 'ia',
      child: ListTile(
        leading: Icon(Icons.auto_awesome_outlined),
        title: Text('Import avec IA'),
        subtitle: Text('Word, LibreOffice ou Markdown : scènes et fiches proposées'),
        dense: true,
      ),
    ),
    const PopupMenuItem(
      value: 'image',
      child: ListTile(
        leading: Icon(Icons.document_scanner_outlined),
        title: Text('Importer depuis une image'),
        dense: true,
      ),
    ),
  ];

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

  Widget _arborescence(BuildContext context) => ListView(children: [..._partieManuscrit(context), ..._partieUnivers(context)]);

  /// Panneau de gauche sur grand écran et dans le tiroir : trois parties redimensionnables.
  Widget _panneau(BuildContext context) {
    Widget colonne(List<Widget> enfants) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: enfants);
    return PanneauParties(parties: [
      colonne(_partieManuscrit(context)),
      colonne(_partieUnivers(context)),
      _piedPanneau(context),
    ]);
  }

  List<Widget> _partieManuscrit(BuildContext context) {
    final theme = Theme.of(context);
    final total = _projet.motsDuRecit;
    return [
        ListTile(
          title: Text(_projet.titre, style: theme.textTheme.titleMedium),
          subtitle: Text('$total mots'),
        ),
        ArbreManuscrit(
          projet: _projet,
          selection: _selection?.genre == Genre.scene ? _selection!.chemin : null,
          menuAjout: _menuAjout,
          onChoisirScene: (c) => _choisir(Selection(Genre.scene, c)),
          onAjouterAuChapitre: _ajouterAuChapitre,
          onAjouterChapitre: _ajouterChapitre,
          onNouveauLivre: _nouveauLivre,
          onDeplacer: (g, parent, position) => _modifierStructure(
              () => deplacerElement(racine: _projet.racine, element: g.chemin, parent: parent, position: position)
                  .then((d) => [for (var i = 0; i < d.anciens.length; i++) (d.anciens[i], d.nouveaux[i])])),
          onRenommer: _renommerElement,
          onSupprimer: _supprimerElement,
          onStructure: _changerStructure,
          onHorsRecit: _classerHorsRecit,
          onElementsSupprimes: () async {
            if (await ouvrirElementsSupprimes(context, _projet.racine)) await _recharger();
          },
        ),
    ];
  }

  List<Widget> _partieUnivers(BuildContext context) {
    final theme = Theme.of(context);
    return [
        // Univers : les fiches, rangées par type, chaque type fermé par défaut.
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Row(
            children: [
              IconButton(
                icon: Icon(_universOuvert ? Icons.expand_more : Icons.chevron_right, size: 20),
                tooltip: _universOuvert ? 'Replier' : 'Déplier',
                onPressed: () => setState(() => _universOuvert = !_universOuvert),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => _choisir(const Selection(Genre.univers, '')),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'UNIVERS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _selection?.genre == Genre.univers ? theme.colorScheme.primary : null,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.grid_view, size: 18),
                tooltip: 'Toutes les fiches en cartes',
                onPressed: () => _choisir(const Selection(Genre.univers, '')),
              ),
            ],
          ),
        ),
        if (_universOuvert)
          for (final type in _projet.typesFiches) ...[
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 16, right: 4),
              leading: Icon(_typesOuverts.contains(type.id) ? Icons.expand_more : Icons.chevron_right, size: 20),
              minLeadingWidth: 20,
              title: Text(Modele.depuisJson(type.modeleJson).titre, style: theme.textTheme.titleSmall),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${type.fiches.length}', style: theme.textTheme.bodySmall),
                  IconButton(
                    icon: const Icon(Icons.add, size: 18),
                    tooltip: 'Nouvelle fiche',
                    onPressed: () => _nouvelleFiche(type),
                  ),
                ],
              ),
              onTap: () => setState(
                () => _typesOuverts.contains(type.id) ? _typesOuverts.remove(type.id) : _typesOuverts.add(type.id),
              ),
            ),
            if (_typesOuverts.contains(type.id))
              for (final f in type.fiches)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 52, right: 16),
                  selected: _selection?.chemin == f.chemin,
                  title: Text(f.nom),
                  onTap: () => _choisir(Selection(Genre.fiche, f.chemin)),
                ),
          ],
        const SizedBox(height: 24),
    ];
  }

  Future<void> _reglages([OngletReglages onglet = OngletReglages.roman]) async {
    if (_tiroirOuvert) Navigator.of(context).pop();
    await EcranReglages.ouvrir(context, projet: _projet, onglet: onglet, onStructure: _changerStructure);
    await _recharger(); // les modèles de fiches ont pu changer
  }

  /// Recherche (et remplacement) dans toutes les scènes du roman.
  Future<void> _rechercheManuscrit([RequeteRecherche? requete]) => _rechercherDansManuscrit(requete ?? RequeteRecherche());

  /// Recherche dans le manuscrit demandée par l'éditeur (Ctrl+F…). Renvoie la requête si
  /// l'auteur a choisi « Scène » dans la fenêtre : l'éditeur rouvre alors sa barre.
  Future<RequeteRecherche?> _rechercheDepuisEditeur(RequeteRecherche requete) =>
      _rechercherDansManuscrit(requete, depuisScene: true);

  Future<RequeteRecherche?> _rechercherDansManuscrit(RequeteRecherche requete, {bool depuisScene = false}) async {
    if (_tiroirOuvert) Navigator.of(context).pop();
    await Modifications.instance.toutEnregistrer();
    await enregistrementsTermines();
    if (!mounted) return null;
    final r = await rechercherDansManuscrit(context,
        projet: _projet, requete: requete, sansScenes: sansScenes(_niveaux), depuisScene: depuisScene);
    if (!mounted) return null;
    if (!r.modifie && r.scene == null) return r.versScene ? requete : null;
    final avant = _selection;
    // L'éditeur est refermé puis rouvert : il relit la scène modifiée et cherche le passage.
    setState(() => _selection = null);
    await WidgetsBinding.instance.endOfFrame;
    if (r.modifie) await _recharger();
    if (!mounted) return null;
    if (r.scene != null) {
      PassageDemande.instance.demander(r.scene!, r.texte ?? '');
      setState(() => _selection = Selection(Genre.scene, r.scene!));
    } else {
      // Retour à la scène après un remplacement : l'éditeur rouvert affiche sa barre de recherche.
      if (r.versScene && avant != null && avant.genre == Genre.scene && requete.texte.trim().isNotEmpty) {
        PassageDemande.instance.demander(avant.chemin, requete.texte);
      }
      setState(() => _selection = avant);
    }
    return null;
  }

  /// Ouvre une scène et y sélectionne un passage (l'éditeur est rouvert s'il l'affichait déjà).
  Future<void> _ouvrirPassage(String scene, String passage) async {
    setState(() => _selection = null);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    PassageDemande.instance.demander(scene, passage);
    setState(() => _selection = Selection(Genre.scene, scene));
  }

  Future<void> _exporter() async {
    if (_tiroirOuvert) Navigator.of(context).pop();
    await DialogueExport.ouvrir(context, _projet, onReglages: () => _reglages(OngletReglages.impression));
  }

  /// Bouton engrenage, en bas du panneau de gauche.
  Widget _piedPanneau(BuildContext context) => ListTileTheme(
    data: const ListTileThemeData(dense: true, visualDensity: VisualDensity(vertical: -2)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.dashboard_outlined),
          title: const Text('Plan du roman'),
          selected: _selection?.genre == Genre.plan,
          onTap: () => _choisir(const Selection(Genre.plan, '')),
        ),
        ListTile(
          leading: const Icon(Icons.account_tree_outlined),
          title: const Text('Structure narrative'),
          selected: _selection?.genre == Genre.structure,
          onTap: () => _choisir(const Selection(Genre.structure, '')),
        ),
        ListTile(
          leading: const Icon(Icons.sticky_note_2_outlined),
          title: const Text('Notes et idées'),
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
          leading: const Icon(Icons.map_outlined),
          title: const Text('Cartes'),
          selected: _selection?.genre == Genre.cartes,
          onTap: () => _choisir(const Selection(Genre.cartes, '')),
        ),
        ListTile(
          leading: const Icon(Icons.menu_book_outlined),
          title: const Text('Lexique'),
          selected: _selection?.genre == Genre.lexique,
          onTap: () => _choisir(const Selection(Genre.lexique, '')),
        ),
        ListTile(
          leading: const Icon(Icons.view_timeline_outlined),
          title: const Text('Chronologie'),
          selected: _selection?.genre == Genre.chronologie,
          onTap: () => _choisir(const Selection(Genre.chronologie, '')),
        ),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Objectifs et statistiques'),
          selected: _selection?.genre == Genre.objectifs,
          onTap: () => _choisir(const Selection(Genre.objectifs, '')),
        ),
        ListTile(
          leading: const Icon(Icons.bar_chart),
          title: const Text('Analyse'),
          selected: _selection?.genre == Genre.analyse,
          onTap: () => _choisir(const Selection(Genre.analyse, '')),
        ),
        ListTile(
          leading: const IconeIa(),
          title: const Text('Assistant IA'),
          selected: _selection?.genre == Genre.assistant,
          onTap: () => _choisir(const Selection(Genre.assistant, '')),
        ),
        ListTile(
          leading: const Icon(Icons.auto_stories_outlined),
          title: const Text('Aperçu du livre'),
          onTap: () {
            if (_tiroirOuvert) Navigator.of(context).pop();
            final sel = _selection;
            EcranApercu.ouvrir(context, _projet, sceneDepart: sel?.genre == Genre.scene ? sel!.chemin : null);
          },
        ),
        ListTile(leading: const Icon(Icons.ios_share), title: const Text('Exporter le livre'), onTap: _exporter),
        if (_conflits.isNotEmpty)
          ListTile(
            leading: Icon(Icons.call_split, color: Theme.of(context).colorScheme.error),
            title: Text('Conflits à régler (${_conflits.length})'),
            subtitle: const Text('Comparer les versions et choisir', maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: _ouvrirConflits,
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
        Row(
          children: [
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
                if (_tiroirOuvert) Navigator.of(context).pop();
                EcranAide.ouvrir(context);
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
      ],
    ),
  );

  /// Ferme l'éditeur (ce qui l'enregistre), synchronise, puis relit le roman.
  Future<void> _synchroniser() async {
    final avant = _selection;
    setState(() {
      _selection = null;
      _synchroEnCours = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    try {
      final messager = ScaffoldMessenger.of(context);
      if (await synchroniserAvecMessage(context, onRegler: _ouvrirConflits, complete: true)) {
        messager.showSnackBar(SnackBar(content: Text('Synchronisation terminée : ${Synchro.instance.resume}')));
      }
      await _recharger();
    } finally {
      if (mounted) {
        setState(() {
          _synchroEnCours = false;
          if (avant != null) _selection = avant;
        });
      }
    }
  }

  /// Pendant la synchronisation, l'éditeur est fermé (pour enregistrer et relire la scène ensuite).
  bool _synchroEnCours = false;

  Widget _contenu() {
    final s = _selection;
    if (_synchroEnCours) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Synchronisation en cours…', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text('La scène ouverte revient dès que la synchronisation est finie.'),
          ],
        ),
      );
    }
    if (s == null) return const Center(child: Text('Choisissez une scène ou une fiche.'));
    final vue = _vue(s);
    if (!estCopieConflit(s.chemin)) return vue;
    // Copie créée par un conflit de synchronisation : on le signale au-dessus.
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: theme.colorScheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.call_split, color: theme.colorScheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Copie mise de côté lors d\'une synchronisation (conflit du ${dateDuConflit(s.chemin)}). '
                    'Comparez-la avec l\'original pour choisir la version à garder.',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => _ouvrirConflits(premier: '${_projet.racine}${Platform.pathSeparator}${s.chemin}'),
                  child: const Text('Comparer et choisir'),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: vue),
      ],
    );
  }

  Widget _vue(Selection s) {
    final chapitres = _projet.chapitres;
    final iChapitre = chapitres.indexWhere((c) => c.scenes.any((sc) => sc.chemin == s.chemin));
    return switch (s.genre) {
      Genre.scene when iChapitre < 0 => const Center(child: Text('Scène introuvable.')),
      Genre.scene => EditeurScene(
        key: ValueKey(s.chemin),
        projet: _projet,
        chapitre: chapitres[iChapitre],
        numeroChapitre: _projet.numeroDe(chapitres[iChapitre]),
        sansTitreScene: (sansScenes(_niveaux) || chapitres[iChapitre].horsRecit) && chapitres[iChapitre].scenes.length <= 1,
        compacte: interfaceCompacte(context),
        onTypographie: () => _reglages(OngletReglages.apparence),
        concentration: _concentration,
        onConcentration: () => setState(() => _concentration = !_concentration),
        onRechercheManuscrit: _rechercheDepuisEditeur,
        onOuvrirPassage: _ouvrirPassage,
        chemin: s.chemin,
        onModifie: _recharger,
        onMots: _motsEnDirect,
        onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
      ),
      Genre.analyse => EcranAnalyse(
        key: ValueKey(_projet),
        projet: projetDuRecit(_projet),
        onOuvrirScene: (c) => _choisir(Selection(Genre.scene, c)),
      ),
      Genre.assistant => EcranAssistantIa(
        key: ValueKey(_projet),
        projet: projetDuRecit(_projet),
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
      Genre.univers => EcranUnivers(
        key: ValueKey(_projet),
        projet: _projet,
        onNouvelleFiche: _nouvelleFiche,
        onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
      ),
      Genre.objectifs => EcranObjectifs(key: ValueKey(_projet), projet: projetDuRecit(_projet)),
      Genre.cartes => EcranCartes(
        key: ValueKey(_projet.racine),
        projet: _projet,
        onOuvrirFiche: (c) => _choisir(Selection(Genre.fiche, c)),
      ),
      Genre.lexique => EcranLexique(key: ValueKey(_projet.racine), projet: _projet),
      Genre.plan => EcranPlan(
        key: const ValueKey('plan'),
        projet: _projet,
        sansScenes: sansScenes(_niveaux),
        onOuvrirScene: (c) => _choisir(Selection(Genre.scene, c)),
        onDeplacer: (element, parent, position) => _modifierStructure(
            () => deplacerElement(racine: _projet.racine, element: element, parent: parent, position: position)
                .then((d) => [for (var i = 0; i < d.anciens.length; i++) (d.anciens[i], d.nouveaux[i])])),
      ),
      Genre.structure => EcranStructure(
        key: ValueKey(_projet),
        projet: _projet,
        onOuvrirScene: (c) => _choisir(Selection(Genre.scene, c)),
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
        onRenommerPartout: (ancien, nouveau) =>
            _rechercheManuscrit(RequeteRecherche(texte: ancien, remplacement: nouveau, casse: true, motEntier: true)),
        onFicheCreee: (c) async {
          await _recharger();
          _choisir(Selection(Genre.fiche, c));
        },
        onSupprimer: (c) => _modifierStructure(() async {
          await mettreDeCote(_projet.racine, c);
          return const [];
        }),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final concentration = _concentration && _selection?.genre == Genre.scene;
    final large = MediaQuery.sizeOf(context).width >= 840;
    if (interfaceCompacte(context)) return _ecranCompact(context, concentration);
    return Scaffold(
      key: _cleScaffold,
      appBar: large || concentration ? null : AppBar(title: Text(_projet.titre)),
      drawer: large || concentration
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(
                  children: [
                    Expanded(child: _panneau(context)),
                  ],
                ),
              ),
            ),
      body: SafeArea(
        child: large
            ? Row(
                children: [
                  if (!concentration) ...[
                    SizedBox(
                      width: 280,
                      child: Material(
                        color: Theme.of(context).colorScheme.surfaceContainerLow,
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                icon: const Icon(Icons.arrow_back),
                                tooltip: 'Mes romans',
                                onPressed: () => Navigator.of(context).maybePop(),
                              ),
                            ),
                            Expanded(child: _panneau(context)),
                          ],
                        ),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                  ],
                  Expanded(key: const ValueKey('contenu'), child: _contenu()),
                ],
              )
            : _contenu(),
      ),
    );
  }

  /// Interface compacte (téléphone) : une barre en haut avec le titre et des icônes ;
  /// le manuscrit et les fiches glissent depuis la gauche, le reste du menu depuis la droite.
  Widget _ecranCompact(BuildContext context, bool concentration) {
    final enScene = _selection?.genre == Genre.scene;
    // Clavier ouvert sur une scène : la barre du haut laisse sa place au texte.
    final clavier = enScene && MediaQuery.viewInsetsOf(context).bottom > 80;
    return Scaffold(
      key: _cleScaffold,
      appBar: concentration || clavier
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Mes romans',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              titleSpacing: 0,
              title: Text(_projet.titre, overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  icon: const Icon(Icons.folder_outlined),
                  tooltip: 'Manuscrit et fiches',
                  onPressed: () => _cleScaffold.currentState?.openDrawer(),
                ),
                if (enScene)
                  IconButton.filledTonal(icon: const Icon(Icons.edit_note), tooltip: 'Écrire', onPressed: () {})
                else
                  IconButton(icon: const Icon(Icons.edit_note), tooltip: 'Écrire', onPressed: _ecrire),
                IconButton(
                  icon: const Icon(Icons.auto_stories_outlined),
                  tooltip: 'Aperçu du livre',
                  onPressed: () {
                    final sel = _selection;
                    EcranApercu.ouvrir(context, _projet, sceneDepart: sel?.genre == Genre.scene ? sel!.chemin : null);
                  },
                ),
                IconButton(icon: const Icon(Icons.settings_outlined), tooltip: 'Réglages', onPressed: _reglages),
                IconButton(
                  icon: const Icon(Icons.menu),
                  tooltip: 'Notes, chronologie, analyse, export…',
                  onPressed: () => _cleScaffold.currentState?.openEndDrawer(),
                ),
              ],
            ),
      drawer: concentration ? null : Drawer(child: SafeArea(child: _arborescence(context))),
      endDrawer: concentration
          ? null
          : Drawer(child: SafeArea(child: SingleChildScrollView(child: _piedPanneau(context)))),
      body: SafeArea(child: _contenu()),
    );
  }
}