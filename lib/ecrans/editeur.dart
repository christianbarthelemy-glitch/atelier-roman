import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart' show Delta;
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../analyse_style.dart' show plagesStyle;
import '../analyses.dart';
import '../dictee.dart';
import '../ia/assistant.dart';
import '../ia/consignes.dart';
import '../markdown.dart';
import '../modele.dart';
import '../orthographe.dart';
import '../src/rust/api/grammaire.dart' show FauteGrammaire, verifierGrammaire;
import '../src/rust/api/orthographe.dart' show motsInconnus, suggestions;
import '../modifications.dart';
import '../recit.dart';
import '../reglages.dart';
import '../synchro.dart';
import '../typographie.dart';
import '../positions.dart';
import '../regles_editeur.dart';
import '../instantanes.dart';
import '../commentaires.dart';
import '../journal.dart';
import '../lecture.dart';
import 'caracteres_speciaux.dart';
import 'chronologie.dart';
import 'commentaires.dart';
import 'fiche_scene.dart';
import 'instantanes.dart';
import 'sprint.dart';
import 'icone_ia.dart';
import 'idees.dart' show noterIdeeRapide;
import 'reperage_ia.dart';
import 'dialogue_ia.dart';
import 'dialogue_synonymes.dart';
import '../src/rust/api/projet.dart';
import 'recherche_manuscrit.dart';

const _typesImages = XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'], uniformTypeIdentifiers: ['public.image']);

/// Images du projet, chargées une fois.
final Map<String, Future<Uint8List>> _cacheImages = {};
Future<Uint8List> imageDuProjet(String racine, String chemin) =>
    _cacheImages.putIfAbsent('$racine::$chemin', () => lireMedia(racine: racine, chemin: chemin));

/// Éditeur d'une scène : titre, texte riche, images liées aux fiches, dictée.
class EditeurScene extends StatefulWidget {
  const EditeurScene({
    super.key,
    required this.projet,
    required this.chemin,
    required this.onModifie,
    required this.onOuvrirFiche,
    required this.chapitre,
    required this.numeroChapitre,
    this.onTypographie,
    this.concentration = false,
    this.onConcentration,
    this.onRechercheManuscrit,
    this.sansTitreScene = false,
    this.compacte = false,
    this.onOuvrirPassage,
    this.onMots,
  });

  /// Ouvre une scène (peut-être celle-ci) et y sélectionne un passage.
  final void Function(String scene, String passage)? onOuvrirPassage;

  /// Nombre de mots de la scène, signalé peu après chaque modification (avant l'enregistrement).
  final void Function(String chemin, int mots)? onMots;

  final ProjetInfo projet;

  /// Structure sans scènes : le titre de la scène (celui du chapitre) n'est pas affiché.
  final bool sansTitreScene;

  /// Interface compacte (téléphone) : mise en forme sur une ligne pleine largeur,
  /// page sans marges, et en bas le nombre de mots, la dictée et une idée à noter.
  final bool compacte;
  final String chemin;
  final ChapitreInfo chapitre;
  final int numeroChapitre;
  final VoidCallback onModifie;
  final void Function(String chemin) onOuvrirFiche;

  /// Ouvre les réglages de police et de couleurs.
  final VoidCallback? onTypographie;

  /// Mode concentration : seulement la page, en plus grand (les panneaux sont masqués par l'écran du roman).
  final bool concentration;

  /// Entre dans le mode concentration ou en sort.
  final VoidCallback? onConcentration;

  /// Ouvre la recherche dans tout le manuscrit avec le texte et les options en cours.
  /// Recherche dans tout le manuscrit ; renvoie la requête si l'auteur revient à la scène.
  final Future<RequeteRecherche?> Function(RequeteRecherche requete)? onRechercheManuscrit;


  @override
  State<EditeurScene> createState() => _EditeurSceneState();
}

enum _Etat { enregistre, modifie, erreur }

class _EditeurSceneState extends State<EditeurScene> with WidgetsBindingObserver {
  QuillController? _controleur;
  final _titre = TextEditingController();
  final _focus = FocusNode();
  Map<String, dynamic> _meta = {};
  _Etat _etat = _Etat.enregistre;
  String? _erreur;
  int _mots = 0;
  Timer? _minuterie;
  StreamSubscription? _abonnement;

  /// Correcteur : mots inconnus du dernier passage (début, longueur).
  List<(int, int)> _fautes = [];

  /// Fautes de grammaire du dernier passage.
  List<FauteGrammaire> _grammaire = [];

  /// Analyse du style active : répétitions proches et tics personnels à surligner.
  List<(int, int)> _repetitions = [];

  /// Commentaires de révision de la scène (meta « commentaires »).
  List<Commentaire> _commentaires = [];
  List<(int, int)> _tics = [];
  Timer? _minuterieOrtho;

  late final Dictee _dictee = Dictee(
    onTexte: _insererDicte,
    onProvisoire: (t) => setState(() => _provisoire = t),
    onEtat: (active, erreur) {
      if (!mounted) return;
      setState(() => _dicteeActive = active);
      if (erreur != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(erreur)));
    },
  );
  bool _dicteeActive = false;
  String _provisoire = '';

  /// Défilement du texte, partagé avec l'ascenseur placé au bord droit.
  final _defilement = ScrollController();
  final _cleEditeur = GlobalKey<EditorState>();
  int? _derniereLigne;

  /// Défilement « machine à écrire » : ramène la ligne du curseur au milieu de la zone de texte.
  void _centrerCurseur() {
    final c = _controleur;
    if (c == null || !Reglages.instance.machineAEcrire || !c.selection.isCollapsed || !_focus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final etat = _cleEditeur.currentState;
      if (!mounted || etat == null || !_defilement.hasClients) return;
      final rect = etat.renderEditor.getLocalRectForCaret(c.selection.extent);
      final ligne = rect.top.round();
      if (ligne == _derniereLigne) return;
      _derniereLigne = ligne;
      final pos = _defilement.position;
      final cible = (rect.center.dy - pos.viewportDimension / 2).clamp(0.0, pos.maxScrollExtent);
      if ((cible - pos.pixels).abs() > 2) _defilement.animateTo(cible, duration: const Duration(milliseconds: 140), curve: Curves.easeOut);
    });
  }

  /// Interface compacte : le haut et le bas de l'écran se replient pendant la frappe.
  void _focusChange() {
    if (mounted) setState(() {});
  }

  /// Le clavier s'ouvre ou se ferme : l'éditeur se recompose (voir [_clavierOuvert]).
  @override
  void didChangeMetrics() {
    if (mounted && widget.compacte) setState(() {});
  }

  /// Hauteur du clavier à l'écran. L'éditeur est dans le corps d'un Scaffold, qui
  /// retire le clavier de MediaQuery (viewInsets à 0) : on la lit sur la vue elle-même.
  bool _clavierOuvert(BuildContext context) {
    final vue = View.maybeOf(context);
    if (vue == null) return MediaQuery.viewInsetsOf(context).bottom > 80;
    return vue.viewInsets.bottom / vue.devicePixelRatio > 80;
  }

  @override
  void initState() {
    super.initState();
    Reglages.instance.addListener(_reglagesChanges);
    AnalyseActive.instance.addListener(_analyseChangee);
    ConsignesIa.instance.addListener(_consignesChangees);
    if (widget.compacte) {
      _focus.addListener(_focusChange);
      WidgetsBinding.instance.addObserver(this);
    }
    _charger();
  }

  /// Actions personnelles ajoutées ou retirées : les boutons de l'assistant changent.
  void _consignesChangees() {
    if (mounted) setState(() {});
  }

  void _analyseChangee() {
    if (!mounted) return;
    setState(() {});
    _calculerStyle();
    _appliquerMarquage();
  }

  /// Répétitions et tics à surligner, si l'analyse du style est active.
  void _calculerStyle() {
    final c = _controleur;
    if (c == null || !AnalyseActive.instance.active) {
      _repetitions = [];
      _tics = [];
      return;
    }
    final p = plagesStyle(c.document.toPlainText(), parametresStyle());
    _repetitions = p.repetitions;
    _tics = p.tics;
  }

  String _correcteurAvant = _etatCorrecteurs();

  static String _etatCorrecteurs() {
    final r = Reglages.instance;
    return '${r.correcteur} ${r.grammaire} ${r.typoVerifier}';
  }

  /// Typographie fine pendant la frappe (une correction s'annule avec Ctrl+Z, comme
  /// toute modification). Une seule lettre insérée est examinée avec toutes les
  /// règles. Certains claviers (méthodes de saisie d'Ubuntu, claviers de téléphone)
  /// envoient le mot en cours d'un bloc, en remplaçant ce qui précède, au lieu d'une
  /// lettre à la fois : les apostrophes droites du texte inséré, et celle qui le
  /// précède immédiatement, sont alors corrigées aussi.
  void _typographieFrappe(DocChange e) {
    final regles = Reglages.instance.typoCorriger;
    final c = _controleur;
    if (c == null || !regles.values.any((v) => v)) return;
    final p = insertionDe(e.change);
    if (p == null) return;
    final (position, insere) = p;
    final texte = c.document.toPlainText();
    final corrections = correctionsFrappe(texte, position, insere, regles);
    // De la fin vers le début : les positions des corrections suivantes restent justes.
    for (final (debut, longueur, remplacement) in corrections.reversed) {
      final curseur = c.selection.baseOffset;
      final decalage = curseur >= debut + longueur ? remplacement.length - longueur : 0;
      c.replaceText(debut, longueur, remplacement, TextSelection.collapsed(offset: curseur + decalage));
    }
  }

  void _reglagesChanges() {
    if (!mounted) return;
    setState(() {});
    if (_correcteurAvant != _etatCorrecteurs()) {
      _correcteurAvant = _etatCorrecteurs();
      _verifierOrthographe();
    } else if (AnalyseActive.instance.active) {
      // Distance des répétitions ou liste de tics changée.
      _calculerStyle();
      _appliquerMarquage();
    }
  }

  Future<void> _charger() async {
    try {
      final doc = await lireDocument(racine: widget.projet.racine, chemin: widget.chemin);
      _meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      _titre.text = (_meta['titre'] as String?) ?? '';
      _commentaires = commentairesDe(_meta);
      final controleur = QuillController(
        document: Document.fromJson(markdownVersDelta(doc.corps)),
        selection: const TextSelection.collapsed(offset: 0),
      );
      // Entrée sur une ligne vide justifiée (centrée…) saute une ligne au lieu d'effacer l'alignement.
      controleur.document.setCustomRules(const [EntreeSurLigneAlignee()]);
      // Les changements « remote » sont le marquage du correcteur : ils ne modifient pas le texte.
      _abonnement = controleur.document.changes.listen((e) {
        if (e.source == ChangeSource.local) {
          JournalEcriture.instance.activite();
          _planifierComptage();
          _typographieFrappe(e);
          _planifier();
          _planifierOrthographe();
          if (_rechercheOuverte) _chercher(garderPosition: true);
        }
      });
      controleur.addListener(() {
        setState(() {}); // met à jour les boutons de style
        _centrerCurseur();
      });
      setState(() {
        _controleur = controleur;
        _mots = compterMots(doc.corps);
      });
      // Page hors récit : ses mots ne comptent pas dans le journal d'écriture.
      if (!widget.chapitre.horsRecit) JournalEcriture.instance.signaler(widget.chemin, _mots, depart: true);
      // Passage demandé depuis une analyse : il est cherché et sélectionné.
      final passage = PassageDemande.instance.prendre(widget.chemin);
      if (passage != null && passage.trim().isNotEmpty) {
        _texteRecherche.text = passage.trim();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _ouvrirRecherche();
        });
      } else {
        _reprendrePosition(controleur);
      }
      await Orthographe.instance.preparer(widget.projet);
      _verifierOrthographe();
    } catch (e) {
      setState(() {
        _erreur = '$e';
        _etat = _Etat.erreur;
      });
    }
  }

  /// Scène qu'on avait quittée : le curseur et le défilement reviennent là où ils étaient.
  void _reprendrePosition(QuillController c) {
    final p = Positions.instance.de(widget.projet.racine);
    if (p == null || p.scene != widget.chemin) return;
    final longueur = c.document.length - 1;
    final curseur = p.curseur.clamp(0, longueur < 0 ? 0 : longueur);
    c.updateSelection(TextSelection.collapsed(offset: curseur), ChangeSource.silent);
    void defiler([int essais = 0]) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!_defilement.hasClients) {
          if (essais < 10) defiler(essais + 1);
          return;
        }
        final pos = _defilement.position;
        _defilement.jumpTo(p.defilement.clamp(0.0, pos.maxScrollExtent));
        // Le texte n'est pas encore entièrement mis en page : on recommence une fois.
        if (p.defilement > pos.maxScrollExtent && essais < 10) defiler(essais + 1);
      });
    }

    defiler();
    // Sur ordinateur, on peut reprendre la frappe aussitôt (sur téléphone, le clavier
    // ne s'ouvre que si l'on touche le texte).
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) _focus.requestFocus();
  }

  String _corpsActuel() => deltaVersMarkdown(_controleur!.document.toDelta().toJson());

  /// Instantané automatique du texte actuel, avant une modification d'ensemble.
  void _instantaneAuto(String note) {
    if (_controleur == null) return;
    suivreEnregistrement(prendreInstantane(widget.projet.racine, widget.chemin, _corpsActuel(), note: note, auto: true));
  }

  Future<void> _instantanes() async {
    final c = _controleur;
    if (c == null) return;
    final corps = await ouvrirInstantanes(context,
        racine: widget.projet.racine, scene: widget.chemin, titre: _titre.text, corpsActuel: _corpsActuel);
    if (corps == null || !mounted) return;
    await prendreInstantane(widget.projet.racine, widget.chemin, _corpsActuel(), note: 'Avant restauration', auto: true);
    // Tout le texte est remplacé en un seul changement : Ctrl+Z le défait.
    final nouveau = Document.fromJson(markdownVersDelta(corps)).toDelta();
    final delta = Delta();
    for (final op in nouveau.toList()) {
      delta.push(op);
    }
    delta.delete(c.document.length);
    c.compose(delta, const TextSelection.collapsed(offset: 0), ChangeSource.local);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Instantané restauré. Ctrl+Z pour annuler.')));
    }
  }

  /// Lit la scène depuis le curseur (ou la sélection seule), paragraphe par paragraphe ;
  /// le paragraphe lu est sélectionné.
  Future<void> _lireAVoixHaute() async {
    final lecture = LectureVoix.instance;
    if (lecture.active) return lecture.arreter();
    final c = _controleur;
    if (c == null) return;
    if (!await espeakPresent()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('La lecture a besoin du paquet espeak-ng : sudo apt install espeak-ng'),
        ));
      }
      return;
    }
    if (!await voixInstallee()) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Lecture à voix haute'),
          content: Text('Une voix française hors ligne doit être téléchargée une fois ($tailleVoix). '
              'Ensuite, la lecture fonctionne sans Internet.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Télécharger')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final avancement = ValueNotifier<double>(0);
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (d) => AlertDialog(
          title: const Text('Téléchargement de la voix'),
          content: ValueListenableBuilder(
            valueListenable: avancement,
            builder: (_, v, _) => LinearProgressIndicator(value: v > 0 ? v : null),
          ),
        ),
      );
      try {
        await for (final a in installerVoix()) {
          avancement.value = a;
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Échec du téléchargement : $e')));
        }
      } finally {
        if (mounted) Navigator.of(context, rootNavigator: true).pop();
      }
      if (!await voixInstallee()) return;
    }
    final texte = c.document.toPlainText();
    final sel = c.selection;
    var morceaux = paragraphesALire(texte, depuis: sel.isValid ? sel.start.clamp(0, texte.length) : 0);
    if (sel.isValid && !sel.isCollapsed) {
      morceaux = [
        for (final (d, t) in morceaux)
          if (d < sel.end) (d, t.substring(0, (sel.end - d).clamp(0, t.length)).trim()),
      ].where((m) => m.$2.isNotEmpty).toList();
    }
    if (morceaux.isEmpty) morceaux = paragraphesALire(texte);
    if (morceaux.isEmpty) return;
    try {
      await lecture.lire([for (final m in morceaux) m.$2], vitesse: Reglages.instance.vitesseLecture, onMorceau: (i) {
        if (!mounted || _controleur != c) return;
        final (d, t) = morceaux[i];
        c.updateSelection(TextSelection(baseOffset: d, extentOffset: d + t.length), ChangeSource.local);
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lecture impossible : $e')));
    }
  }

  Timer? _minuterieComptage;

  /// Compte les mots peu après la frappe, pour le journal d'écriture (objectifs, sprint).
  void _planifierComptage() {
    _minuterieComptage?.cancel();
    _minuterieComptage = Timer(const Duration(milliseconds: 1200), _compterPourJournal);
  }

  void _compterPourJournal() {
    final c = _controleur;
    if (c == null) return;
    final mots = compterMots(deltaVersMarkdown(c.document.toDelta().toJson()));
    if (mounted && mots != _mots) {
      setState(() => _mots = mots);
      widget.onMots?.call(widget.chemin, mots);
    }
    if (!widget.chapitre.horsRecit) JournalEcriture.instance.signaler(widget.chemin, mots);
  }

  /// Sauvegarde automatique : après une pause de frappe, ou au plus tard après
  /// l'intervalle choisi dans les réglages (la minuterie n'est pas relancée à chaque touche).
  void _planifier() {
    if (_etat != _Etat.modifie) setState(() => _etat = _Etat.modifie);
    Modifications.instance.modifie(this, _enregistrer);
    final r = Reglages.instance;
    if (!r.sauvegardeAuto) return;
    if (r.intervalleSauvegarde <= 0) _minuterie?.cancel();
    if (r.intervalleSauvegarde > 0 && (_minuterie?.isActive ?? false)) return;
    _minuterie = Timer(r.delaiSauvegarde, _enregistrer);
  }

  Future<void> _enregistrer({bool force = false}) async {
    _minuterie?.cancel();
    final c = _controleur;
    if (c == null || (_etat != _Etat.modifie && !(force && _etat == _Etat.erreur))) return;
    final corps = deltaVersMarkdown(c.document.toDelta().toJson());
    _meta['titre'] = _titre.text;
    try {
      await ecrireDocument(
        racine: widget.projet.racine,
        chemin: widget.chemin,
        metaJson: jsonEncode(_meta),
        corps: corps,
      );
      Modifications.instance.enregistre(this);
      if (mounted) {
        setState(() {
          _etat = _Etat.enregistre;
          _mots = compterMots(corps);
        });
      }
      // Même après la fermeture de la scène (passage à une autre) : l'arbre doit
      // montrer les nouveaux nombres de mots.
      widget.onModifie();
    } catch (e) {
      if (mounted) setState(() => _etat = _Etat.erreur);
    }
  }

  @override
  void dispose() {
    final c = _controleur;
    if (c != null) {
      Positions.instance.retenirScene(widget.projet.racine, widget.chemin, c.selection.baseOffset,
          _defilement.hasClients ? _defilement.offset : 0);
    }
    WidgetsBinding.instance.removeObserver(this);
    ConsignesIa.instance.removeListener(_consignesChangees);
    // Enregistre ce qui reste avant de quitter la scène (même sans sauvegarde automatique,
    // pour ne jamais perdre de texte).
    if (_etat == _Etat.modifie) {
      suivreEnregistrement(_enregistrer());
    } else {
      Modifications.instance.oublier(this);
    }
    if (_dictee.active) _dictee.arreter();
    LectureVoix.instance.arreter();
    if (_minuterieComptage?.isActive ?? false) _compterPourJournal();
    _minuterieComptage?.cancel();
    Reglages.instance.removeListener(_reglagesChanges);
    AnalyseActive.instance.removeListener(_analyseChangee);
    _minuterie?.cancel();
    _minuterieOrtho?.cancel();
    _abonnement?.cancel();
    _controleur?.dispose();
    _defilement.dispose();
    _titre.dispose();
    _focus.dispose();
    _texteRecherche.dispose();
    _texteRemplacement.dispose();
    _focusRecherche.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- rechercher et remplacer

  bool _rechercheOuverte = false;
  bool _avecRemplacement = false;
  bool _casse = false;
  bool _motEntier = false;
  final _texteRecherche = TextEditingController();
  final _texteRemplacement = TextEditingController();
  final _focusRecherche = FocusNode();

  /// Positions (début, longueur) des occurrences, et celle en cours.
  List<(int, int)> _resultats = [];
  int _courant = -1;

  /// Ctrl+F, Ctrl+H et bouton 🔍 : la recherche choisie dans la barre (scène ou manuscrit).
  void _rechercher({bool remplacer = false}) {
    if (Reglages.instance.rechercheManuscrit && widget.onRechercheManuscrit != null) {
      _rechercheManuscrit();
    } else {
      _ouvrirRecherche(remplacer: remplacer);
    }
  }

  void _ouvrirRecherche({bool remplacer = false, bool depuisSelection = true}) {
    final c = _controleur;
    if (c == null) return;
    // La sélection courte devient le texte cherché.
    final sel = c.selection;
    if (depuisSelection && sel.isValid && !sel.isCollapsed && sel.end - sel.start <= 80) {
      final t = c.document.getPlainText(sel.start, sel.end - sel.start);
      if (!t.contains('\n')) _texteRecherche.text = t;
    }
    setState(() {
      _rechercheOuverte = true;
      _avecRemplacement = _avecRemplacement || remplacer;
    });
    _texteRecherche.selection = TextSelection(baseOffset: 0, extentOffset: _texteRecherche.text.length);
    _focusRecherche.requestFocus();
    _chercher();
  }

  Future<void> _rechercheManuscrit() async {
    final f = widget.onRechercheManuscrit;
    if (f == null) return;
    var t = _texteRecherche.text;
    final c = _controleur;
    if (c != null && c.selection.isValid && !c.selection.isCollapsed) {
      final choisi = c.document.toPlainText().substring(c.selection.start, c.selection.end);
      if (!choisi.contains('\n')) t = choisi;
    }
    if (_rechercheOuverte) _fermerRecherche();
    final retour =
        await f(RequeteRecherche(texte: t, remplacement: _texteRemplacement.text, casse: _casse, motEntier: _motEntier));
    // « Scène » choisi dans la fenêtre : la barre de la scène reprend la même recherche.
    if (retour == null || !mounted) return;
    _texteRecherche.text = retour.texte;
    _texteRemplacement.text = retour.remplacement;
    _casse = retour.casse;
    _motEntier = retour.motEntier;
    _ouvrirRecherche(remplacer: retour.remplacement.isNotEmpty, depuisSelection: false);
  }

  void _fermerRecherche() {
    setState(() {
      _rechercheOuverte = false;
      _resultats = [];
      _courant = -1;
    });
    _appliquerMarquage();
    _focus.requestFocus();
  }

  RegExp? get _motif {
    final t = _texteRecherche.text;
    if (t.isEmpty) return null;
    final echappe = RegExp.escape(t);
    return RegExp(_motEntier ? '(?<![\\p{L}\\p{N}])$echappe(?![\\p{L}\\p{N}])' : echappe,
        caseSensitive: _casse, unicode: true);
  }

  /// Recherche toutes les occurrences. Sans [garderPosition], va à la première après le curseur.
  void _chercher({bool garderPosition = false}) {
    final c = _controleur;
    if (c == null) return;
    final motif = _motif;
    final texte = c.document.toPlainText();
    final ancien = _courant >= 0 && _courant < _resultats.length ? _resultats[_courant].$1 : null;
    final resultats = motif == null ? <(int, int)>[] : [for (final m in motif.allMatches(texte)) if (m.end > m.start) (m.start, m.end - m.start)];
    var courant = -1;
    if (resultats.isNotEmpty) {
      final depart = garderPosition && ancien != null ? ancien : (c.selection.isValid ? c.selection.start : 0);
      courant = resultats.indexWhere((r) => r.$1 >= depart);
      if (courant < 0) courant = 0;
    }
    setState(() {
      _resultats = resultats;
      _courant = courant;
    });
    _appliquerMarquage();
    if (!garderPosition) _montrerCourant();
  }

  void _suivant(int pas) {
    if (_resultats.isEmpty) return;
    setState(() => _courant = (_courant + pas) % _resultats.length);
    _appliquerMarquage();
    _montrerCourant();
  }

  /// Sélectionne l'occurrence en cours pour que l'éditeur la fasse défiler à l'écran.
  void _montrerCourant() {
    final c = _controleur;
    if (c == null || _courant < 0 || _courant >= _resultats.length) return;
    final (debut, longueur) = _resultats[_courant];
    c.updateSelection(TextSelection(baseOffset: debut, extentOffset: debut + longueur), ChangeSource.local);
  }

  /// Attributs de texte (gras, italique…) à l'endroit d'une occurrence, sans les marques du correcteur.
  Map<String, dynamic>? _attributsA(int debut, int longueur) {
    final style = _controleur!.document.collectStyle(debut, longueur);
    final attributs = <String, dynamic>{
      for (final a in style.attributes.values)
        if (a.scope == AttributeScope.inline && !(a.key == 'color' && estMarque(a.value))) a.key: a.value,
    };
    return attributs.isEmpty ? null : attributs;
  }

  void _remplacerCourant() {
    final c = _controleur;
    if (c == null || _courant < 0 || _courant >= _resultats.length) return;
    final (debut, longueur) = _resultats[_courant];
    final par = _texteRemplacement.text;
    final delta = Delta()
      ..retain(debut)
      ..delete(longueur);
    if (par.isNotEmpty) delta.insert(par, _attributsA(debut, longueur));
    c.compose(delta, TextSelection.collapsed(offset: debut + par.length), ChangeSource.local);
    // Le changement local relance la recherche ; on passe à l'occurrence suivante.
    final suivant = _resultats.indexWhere((r) => r.$1 >= debut + par.length);
    setState(() => _courant = suivant < 0 ? (_resultats.isEmpty ? -1 : 0) : suivant);
    _appliquerMarquage();
    _montrerCourant();
  }

  void _remplacerTout() {
    final c = _controleur;
    if (c == null || _resultats.isEmpty) return;
    final par = _texteRemplacement.text;
    final n = _resultats.length;
    _instantaneAuto('Avant « Tout remplacer »');
    // Un seul changement : une seule annulation (Ctrl+Z) défait tout.
    final delta = Delta();
    var position = 0;
    for (final (debut, longueur) in _resultats) {
      delta
        ..retain(debut - position)
        ..delete(longueur);
      if (par.isNotEmpty) delta.insert(par, _attributsA(debut, longueur));
      position = debut + longueur;
    }
    c.compose(delta, c.selection, ChangeSource.local);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$n occurrence${n > 1 ? 's' : ''} remplacée${n > 1 ? 's' : ''}. Ctrl+Z pour annuler.'),
    ));
  }

  Widget _barreRecherche(BuildContext context) {
    final theme = Theme.of(context);
    final etroit = MediaQuery.sizeOf(context).width < 700;
    final compte = _texteRecherche.text.isEmpty
        ? ''
        : _resultats.isEmpty
            ? 'Aucun résultat'
            : '${_courant + 1} sur ${_resultats.length}';
    Widget option(String libelle, String aide, bool valeur, ValueChanged<bool> changer) => Tooltip(
          message: aide,
          child: FilterChip(
            label: Text(libelle),
            selected: valeur,
            visualDensity: VisualDensity.compact,
            onSelected: (v) {
              changer(v);
              _chercher();
            },
          ),
        );
    final champRecherche = TextField(
      controller: _texteRecherche,
      focusNode: _focusRecherche,
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Rechercher',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixText: compte,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => _chercher(),
      onSubmitted: (_) {
        _suivant(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
        _focusRecherche.requestFocus();
      },
    );
    final champRemplacement = TextField(
      controller: _texteRemplacement,
      decoration: const InputDecoration(
        isDense: true,
        hintText: 'Remplacer par',
        prefixIcon: Icon(Icons.find_replace, size: 20),
        border: OutlineInputBorder(),
      ),
      onSubmitted: (_) => _remplacerCourant(),
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _fermerRecherche},
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(children: [
          Row(children: [
            IconButton(
              tooltip: _avecRemplacement ? 'Masquer le remplacement' : 'Remplacer…',
              icon: Icon(_avecRemplacement ? Icons.expand_less : Icons.expand_more),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _avecRemplacement = !_avecRemplacement),
            ),
            Expanded(child: champRecherche),
            IconButton(
              tooltip: 'Précédent (Maj + Entrée)',
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: _resultats.isEmpty ? null : () => _suivant(-1),
            ),
            IconButton(
              tooltip: 'Suivant (Entrée)',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: _resultats.isEmpty ? null : () => _suivant(1),
            ),
            if (!etroit) ...[
              option('Aa', 'Respecter les majuscules', _casse, (v) => _casse = v),
              const SizedBox(width: 4),
              option('Mot entier', 'Mots entiers seulement', _motEntier, (v) => _motEntier = v),
            ],
            if (widget.onRechercheManuscrit != null && !etroit) ...[
              const SizedBox(width: 6),
              ChoixPortee(manuscrit: false, onChoix: (m) => m ? _rechercheManuscrit() : null),
            ],
            IconButton(tooltip: 'Fermer (Échap)', icon: const Icon(Icons.close), onPressed: _fermerRecherche),
          ]),
          if (etroit)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                option('Aa', 'Respecter les majuscules', _casse, (v) => _casse = v),
                const SizedBox(width: 6),
                option('Mot entier', 'Mots entiers seulement', _motEntier, (v) => _motEntier = v),
                if (widget.onRechercheManuscrit != null) ...[
                  const Spacer(),
                  ChoixPortee(manuscrit: false, onChoix: (m) => m ? _rechercheManuscrit() : null),
                ],
              ]),
            ),
          if (_avecRemplacement)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const SizedBox(width: 48),
                Expanded(child: champRemplacement),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _resultats.isEmpty ? null : _remplacerCourant, child: const Text('Remplacer')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _resultats.isEmpty ? null : _remplacerTout,
                  child: Text(_resultats.length > 1 ? 'Tout remplacer (${_resultats.length})' : 'Tout remplacer'),
                ),
                const SizedBox(width: 8),
              ]),
            ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- orthographe

  void _planifierOrthographe() {
    _minuterieOrtho?.cancel();
    _minuterieOrtho = Timer(const Duration(milliseconds: 700), _verifierOrthographe);
  }

  /// Repère les mots inconnus et met à jour leur soulignement.
  Future<void> _verifierOrthographe() async {
    final c = _controleur;
    if (c == null || !mounted) return;
    final texte = c.document.toPlainText();
    final plages = <(int, int)>[];
    if (Reglages.instance.correcteur) {
      try {
        for (final m in await motsInconnus(texte: texte)) {
          plages.add((m.debut, m.longueur));
        }
      } catch (_) {
        return;
      }
    }
    var grammaire = <FauteGrammaire>[];
    if (Reglages.instance.grammaire) {
      try {
        final verifiees = Reglages.instance.typoVerifier;
        grammaire = [
          for (final f in await verifierGrammaire(texte: texte))
            if (!verifiees.containsKey(f.categorie) || verifiees[f.categorie] == true) f,
        ];
      } catch (_) {
        // Grammalecte indisponible : on garde l'orthographe.
      }
    }
    // Le texte a changé pendant la vérification : on recommencera au prochain arrêt de frappe.
    if (!mounted || _controleur != c || c.document.toPlainText() != texte) return;
    _fautes = plages;
    _grammaire = grammaire;
    _calculerStyle();
    _appliquerMarquage();
  }

  /// Met à jour les soulignements (orthographe et grammaire), hors historique d'annulation.
  void _appliquerMarquage() {
    final c = _controleur;
    if (c == null) return;
    final ops = calculerMarquage(
      c.document.toDelta().toJson(),
      _fautes,
      [for (final f in _grammaire) (f.debut, f.longueur)],
      _rechercheOuverte ? _resultats : const [],
      _rechercheOuverte && _courant >= 0 && _courant < _resultats.length ? _resultats[_courant] : null,
      _repetitions,
      _tics,
      _plagesCommentaires(c),
    );
    if (ops.isEmpty) return;
    final historique = c.document.history;
    historique.ignoreChange = true;
    try {
      c.compose(Delta.fromJson(ops), c.selection, ChangeSource.remote);
    } finally {
      historique.ignoreChange = false;
    }
  }

  /// Passages commentés (non traités) dans le texte actuel.
  List<(int, int, int)> _plagesCommentaires(QuillController c) {
    if (_commentaires.isEmpty) return const [];
    final texte = c.document.toPlainText();
    return [
      for (final k in _commentaires)
        if (!k.fait)
          if (placeDuCommentaire(texte, k) case final p?) (p, k.extrait.length, k.rvb),
    ];
  }

  void _commentairesModifies() {
    poserCommentaires(_meta, _commentaires);
    _planifier();
    _appliquerMarquage();
    if (mounted) setState(() {});
  }

  /// Bouton « Commenter » : sur une sélection, un nouveau commentaire ; sinon la liste.
  Future<void> _commenter() async {
    final c = _controleur;
    if (c == null) return;
    final sel = c.selection;
    if (!sel.isCollapsed) {
      final debut = sel.start;
      final extrait = c.document.getPlainText(debut, sel.end - debut).trim();
      if (extrait.isEmpty) return;
      final saisie = await demanderCommentaire(context, extrait: extrait);
      if (saisie == null) return;
      final position = c.document.toPlainText().indexOf(extrait, debut);
      _commentaires.add(Commentaire(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        extrait: extrait,
        texte: saisie.texte,
        couleur: saisie.couleur,
        position: position < 0 ? debut : position,
      ));
      _commentairesModifies();
      return;
    }
    final action = await ouvrirCommentairesScene(context,
        liste: _commentaires, texte: c.document.toPlainText(), onModifie: _commentairesModifies);
    if (!mounted) return;
    switch (action) {
      case AllerAuCommentaire(:final commentaire):
        final p = placeDuCommentaire(c.document.toPlainText(), commentaire);
        if (p == null) return;
        _focus.requestFocus();
        c.updateSelection(TextSelection(baseOffset: p, extentOffset: p + commentaire.extrait.length), ChangeSource.local);
      case VoirTousLesCommentaires():
        await _enregistrer();
        if (!mounted) return;
        final r = await ouvrirCommentairesDuRoman(context, widget.projet);
        if (r != null) widget.onOuvrirPassage?.call(r.$1, r.$2);
      case null:
        break;
    }
  }

  (int, int, String)? _fauteA(int position) {
    final c = _controleur;
    if (c == null) return null;
    for (final (debut, longueur) in _fautes) {
      if (position >= debut && position <= debut + longueur) {
        return (debut, longueur, c.document.getPlainText(debut, longueur));
      }
    }
    return null;
  }

  FauteGrammaire? _fauteGrammaireA(int position) {
    for (final f in _grammaire) {
      if (position >= f.debut && position <= f.debut + f.longueur) return f;
    }
    return null;
  }

  /// Menu du clic droit sur une faute de grammaire : explication et corrections.
  Widget _menuGrammaire(BuildContext context, QuillRawEditorState etat, FauteGrammaire f) {
    final c = _controleur!;
    final theme = Theme.of(context);
    void remplacer(String p) {
      etat.hideToolbar();
      c.replaceText(f.debut, f.longueur, p, TextSelection.collapsed(offset: f.debut + p.length));
      c.formatText(f.debut, p.length, const ColorAttribute(null));
      _focus.requestFocus();
    }

    final ancre = etat.contextMenuAnchors.primaryAnchor;
    return TextFieldTapRegion(
      child: CustomSingleChildLayout(
        delegate: DesktopTextSelectionToolbarLayoutDelegate(anchor: ancre),
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          color: theme.colorScheme.surfaceContainerHigh,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.spellcheck, size: 18, color: couleurSoulignementGrammaire),
                  const SizedBox(width: 6),
                  Text('Grammaire', style: theme.textTheme.labelLarge),
                ]),
                const SizedBox(height: 6),
                Text(f.message, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final p in f.suggestions.take(6))
                    FilledButton.tonal(onPressed: () => remplacer(p), child: Text(p.isEmpty ? '(supprimer)' : p)),
                  TextButton(
                    onPressed: () {
                      etat.hideToolbar();
                      _grammaire = _grammaire.where((x) => x != f).toList();
                      _appliquerMarquage();
                    },
                    child: const Text('Ignorer'),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Menu du clic droit : propositions de remplacement si le curseur est sur un mot inconnu,
  /// explication et corrections s'il est sur une faute de grammaire.
  Widget _menuContextuel(BuildContext context, QuillRawEditorState etat) {
    final c = _controleur!;
    final faute = c.selection.isValid ? _fauteA(c.selection.start) : null;
    if (faute == null || c.selection.end > faute.$1 + faute.$2) {
      final g = c.selection.isValid && c.selection.isCollapsed ? _fauteGrammaireA(c.selection.start) : null;
      if (g != null) return _menuGrammaire(context, etat, g);
      return QuillRawEditorConfig.defaultContextMenuBuilder(context, etat);
    }
    final (debut, longueur, mot) = faute;
    return TextFieldTapRegion(
      child: FutureBuilder<List<String>>(
        future: suggestions(mot: mot, nombre: 6),
        builder: (context, s) {
          final propositions = s.data ?? const <String>[];
          return AdaptiveTextSelectionToolbar.buttonItems(
            anchors: etat.contextMenuAnchors,
            buttonItems: [
              if (!s.hasData) ContextMenuButtonItem(label: 'Recherche de propositions…', onPressed: () {}),
              if (s.hasData && propositions.isEmpty) ContextMenuButtonItem(label: 'Aucune proposition', onPressed: () {}),
              for (final p in propositions)
                ContextMenuButtonItem(
                  label: p,
                  onPressed: () {
                    etat.hideToolbar();
                    c.replaceText(debut, longueur, p, TextSelection.collapsed(offset: debut + p.length));
                    c.formatText(debut, p.length, const ColorAttribute(null));
                    _focus.requestFocus();
                  },
                ),
              ContextMenuButtonItem(
                label: 'Ajouter au dictionnaire',
                onPressed: () async {
                  etat.hideToolbar();
                  await Orthographe.instance.ajouter(mot);
                  _verifierOrthographe();
                },
              ),
              ...etat.contextMenuButtonItems,
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------- actions

  bool _actif(Attribute a) {
    final attrs = _controleur?.getSelectionStyle().attributes ?? const {};
    return attrs[a.key]?.value == a.value;
  }

  void _basculer(Attribute a) {
    final c = _controleur;
    if (c == null) return;
    c.formatSelection(_actif(a) ? Attribute.clone(a, null) : a);
    _focus.requestFocus();
  }

  /// Fenêtre de saisie d'une note ; renvoie null si annulée, '' pour la supprimer.
  Future<String?> _demanderNote({String texte = '', bool existante = false}) {
    final champ = TextEditingController(text: texte);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existante ? 'Note' : 'Nouvelle note'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: champ,
            autofocus: true,
            minLines: 3,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'Texte de la note',
              helperText: 'Bas de page, fin de chapitre ou fin du livre : à choisir au moment de l\'export.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          if (existante)
            TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Supprimer la note'),
              onPressed: () => Navigator.of(context).pop(''),
            ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.of(context).pop(champ.text.trim()), child: const Text('OK')),
        ],
      ),
    ).whenComplete(champ.dispose);
  }

  /// Ajoute une note à l'endroit du curseur (après le mot ou la phrase qu'elle commente).
  Future<void> _ajouterNote() async {
    final c = _controleur;
    if (c == null) return;
    final sel = c.selection;
    final position = sel.isValid ? sel.end : c.document.length - 1;
    final texte = await _demanderNote();
    if (texte == null || texte.isEmpty || !mounted) return;
    c.replaceText(position, 0, Embeddable(typeNote, texte), TextSelection.collapsed(offset: position + 1));
    _focus.requestFocus();
  }

  Future<void> _modifierNote(int position, String ancien) async {
    final c = _controleur;
    if (c == null) return;
    final texte = await _demanderNote(texte: ancien, existante: true);
    if (texte == null || texte == ancien || !mounted) return;
    if (texte.isEmpty) {
      c.replaceText(position, 1, '', TextSelection.collapsed(offset: position));
    } else {
      c.replaceText(position, 1, Embeddable(typeNote, texte), TextSelection.collapsed(offset: position + 1));
    }
    _focus.requestFocus();
  }

  void _insererEmbed(BlockEmbed embed) {
    final c = _controleur;
    if (c == null) return;
    final index = c.selection.baseOffset < 0 ? c.document.length - 1 : c.selection.baseOffset;
    final longueur = c.selection.extentOffset - index;
    c.replaceText(index, longueur < 0 ? 0 : longueur, embed, TextSelection.collapsed(offset: index + 1));
    _focus.requestFocus();
  }

  /// Fenêtre « Caractères spéciaux » : le choix remplace la sélection (ou s'insère au curseur).
  Future<void> _caracteresSpeciaux() async {
    final c = _controleur;
    if (c == null) return;
    final sel = c.selection;
    final debut = sel.start < 0 ? c.document.length - 1 : sel.start;
    final longueur = sel.start < 0 ? 0 : sel.end - sel.start;
    final texte = longueur > 0 ? c.document.getPlainText(debut, longueur) : '';
    final choix = await choisirCaracteres(context, selection: texte.contains('\n') ? '' : texte);
    if (choix == null || !mounted || _controleur != c) return;
    c.replaceText(debut, texte.contains('\n') ? 0 : longueur, choix, TextSelection.collapsed(offset: debut + choix.length));
    _focus.requestFocus();
  }

  void _insererDicte(String texte) {
    final c = _controleur;
    if (c == null || !mounted) return;
    var index = c.selection.baseOffset;
    if (index < 0) index = c.document.length - 1;
    final avant = index > 0 ? c.document.getPlainText(index - 1, 1) : '\n';
    var t = texte;
    // Majuscule en début de phrase, espace avant si besoin.
    final debutPhrase = avant == '\n' || RegExp(r'[.!?…]\s*$').hasMatch(c.document.getPlainText(index > 3 ? index - 3 : 0, index > 3 ? 3 : index));
    if (debutPhrase && t.isNotEmpty) t = t[0].toUpperCase() + t.substring(1);
    if (avant != '\n' && avant != ' ' && !t.startsWith(RegExp(r'[,. …;:!?»\u00a0]'))) t = ' $t';
    // Typographie fine, en tenant compte du caractère qui précède (« mot » + « ? »).
    final regles = Reglages.instance.typoCorriger;
    final ouvert = regles['guill'] == true && guillemetOuvert(c.document.getPlainText(0, index > 0 ? index - 1 : 0));
    t = corrigerTexte(avant + t, regles, guillemetOuvert: ouvert).substring(1);
    c.replaceText(index, 0, t, TextSelection.collapsed(offset: index + t.length));
  }

  Future<void> _insererImageDeFiche(FicheInfo fiche, TypeFicheInfo type) async {
    final racine = widget.projet.racine;
    try {
      final doc = await lireDocument(racine: racine, chemin: fiche.chemin);
      final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      final champsImage = Modele.depuisJson(type.modeleJson).champs.where((c) => c.estImage).map((c) => c.cle).toList();
      String? src = champsImage.map((k) => meta[k]).whereType<String>().where((v) => v.isNotEmpty).firstOrNull;
      if (src == null) {
        // La fiche n'a pas encore d'image : on en choisit une et on l'associe aussi à la fiche.
        final fichier = await openFile(acceptedTypeGroups: [_typesImages]);
        if (fichier == null) return;
        src = await importerMedia(racine: racine, source: fichier.path);
        if (champsImage.isNotEmpty) {
          meta[champsImage.first] = src;
          await ecrireDocument(racine: racine, chemin: fiche.chemin, metaJson: jsonEncode(meta), corps: doc.corps);
        }
      }
      _insererEmbed(BlockEmbed(typeImageFiche, ImageFiche(src: src, alt: fiche.nom, fiche: fiche.chemin).versJson()));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  // ---------------------------------------------------------------- interface

  String _nomFiche(String chemin) =>
      widget.projet.typesFiches.expand((t) => t.fiches).where((f) => f.chemin == chemin).firstOrNull?.nom ?? chemin;

  String? get _styleBloc {
    final attrs = _controleur?.getSelectionStyle().attributes ?? const {};
    final h = attrs[Attribute.header.key]?.value;
    return h is int ? 'h$h' : (attrs[Attribute.blockQuote.key] != null ? 'citation' : null);
  }

  void _choisirStyleBloc(String? style) {
    final c = _controleur;
    if (c == null) return;
    c.formatSelection(Attribute.clone(Attribute.header, null));
    c.formatSelection(Attribute.clone(Attribute.blockQuote, null));
    switch (style) {
      case 'h1':
        c.formatSelection(Attribute.h1);
      case 'h2':
        c.formatSelection(Attribute.h2);
      case 'h3':
        c.formatSelection(Attribute.h3);
      case 'citation':
        c.formatSelection(Attribute.blockQuote);
    }
    _focus.requestFocus();
  }

  /// Pinceau (reproduire la mise en forme) : styles copiés, null quand il est inactif.
  /// Un clic : appliqué à la prochaine sélection. Double clic : reste actif (Échap pour finir).
  Map<String, Attribute>? _pinceau;
  bool _pinceauGarde = false;
  // ---------------------------------------------------------------- triple clic

  /// Clics rapprochés au même endroit : le troisième sélectionne tout le paragraphe.
  int _clics = 0;
  DateTime _dernierClic = DateTime(0);
  Offset _positionClic = Offset.zero;

  void _compterClics(PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) {
      _clics = 0;
      return;
    }
    final maintenant = DateTime.now();
    final proche = (e.position - _positionClic).distance < 12;
    _clics = proche && maintenant.difference(_dernierClic) < const Duration(milliseconds: 500) ? _clics + 1 : 1;
    _dernierClic = maintenant;
    _positionClic = e.position;
  }

  /// Sélectionne le paragraphe où se trouve le curseur (sans son retour à la ligne).
  void _selectionnerParagraphe() {
    final c = _controleur;
    if (c == null || !c.selection.isValid) return;
    _clics = 0;
    final texte = c.document.toPlainText();
    final ici = c.selection.start.clamp(0, texte.length);
    var debut = ici;
    while (debut > 0 && texte[debut - 1] != '\n') {
      debut--;
    }
    var fin = ici;
    while (fin < texte.length && texte[fin] != '\n') {
      fin++;
    }
    c.updateSelection(TextSelection(baseOffset: debut, extentOffset: fin), ChangeSource.local);
  }

  DateTime? _dernierClicPinceau;

  void _clicPinceau() {
    final c = _controleur;
    if (c == null) return;
    final maintenant = DateTime.now();
    final doubleClic =
        _dernierClicPinceau != null && maintenant.difference(_dernierClicPinceau!) < const Duration(milliseconds: 450);
    _dernierClicPinceau = maintenant;
    setState(() {
      if (doubleClic && _pinceau != null) {
        _pinceauGarde = true;
      } else if (_pinceau != null) {
        _arreterPinceau();
      } else {
        // Les couleurs servent aux soulignements du correcteur : elles ne sont pas copiées.
        _pinceau = Map.of(c.getSelectionStyle().attributes)..remove('color');
        _pinceauGarde = false;
      }
    });
    _focus.requestFocus();
  }

  void _arreterPinceau() {
    _pinceau = null;
    _pinceauGarde = false;
  }

  /// Applique la mise en forme copiée au texte sélectionné.
  void _appliquerPinceau() {
    final p = _pinceau;
    final c = _controleur;
    if (p == null || c == null || c.selection.isCollapsed || !mounted) return;
    final vides = <Attribute>[
      Attribute.clone(Attribute.bold, null),
      Attribute.clone(Attribute.italic, null),
      Attribute.clone(Attribute.underline, null),
      Attribute.clone(Attribute.strikeThrough, null),
      const BackgroundAttribute(null),
      Attribute.clone(Attribute.header, null),
      Attribute.clone(Attribute.blockQuote, null),
      Attribute.clone(Attribute.ul, null),
      Attribute.clone(Attribute.leftAlignment, null),
    ];
    for (final vide in vides) {
      c.formatSelection(p[vide.key] ?? vide);
    }
    if (!_pinceauGarde) setState(_arreterPinceau);
  }

  void _effacerFormat() {
    final c = _controleur;
    if (c == null) return;
    for (final a in [Attribute.bold, Attribute.italic, Attribute.underline, Attribute.strikeThrough]) {
      c.formatSelection(Attribute.clone(a, null));
    }
    c.formatSelection(const BackgroundAttribute(null));
    _focus.requestFocus();
  }

  /// Raccourcis clavier de l'éditeur (les standards des traitements de texte).
  Map<ShortcutActivator, VoidCallback> get _raccourcis {
    final c = _controleur;
    SingleActivator ctrl(LogicalKeyboardKey k, {bool maj = false, bool alt = false}) =>
        SingleActivator(k, control: true, shift: maj, alt: alt);
    return {
      ctrl(LogicalKeyboardKey.keyS): () => _enregistrer(force: true),
      ctrl(LogicalKeyboardKey.keyF): () => _rechercher(),
      ctrl(LogicalKeyboardKey.keyF, maj: true): _rechercheManuscrit,
      ctrl(LogicalKeyboardKey.keyH): () => _rechercher(remplacer: true),
      ctrl(LogicalKeyboardKey.keyC, maj: true): _caracteresSpeciaux,
      if (c != null) ...{
        ctrl(LogicalKeyboardKey.keyY): () => c.hasRedo ? c.redo() : null,
        ctrl(LogicalKeyboardKey.keyX, maj: true): () => _basculer(Attribute.strikeThrough),
        ctrl(LogicalKeyboardKey.keyL): () => _basculer(Attribute.leftAlignment),
        ctrl(LogicalKeyboardKey.keyE): () => _basculer(Attribute.centerAlignment),
        ctrl(LogicalKeyboardKey.keyR): () => _basculer(Attribute.rightAlignment),
        ctrl(LogicalKeyboardKey.keyJ): () => _basculer(Attribute.justifyAlignment),
        ctrl(LogicalKeyboardKey.digit7, maj: true): () => _basculer(Attribute.ol),
        ctrl(LogicalKeyboardKey.digit8, maj: true): () => _basculer(Attribute.ul),
        ctrl(LogicalKeyboardKey.digit1, alt: true): () => _choisirStyleBloc('h1'),
        ctrl(LogicalKeyboardKey.digit2, alt: true): () => _choisirStyleBloc('h2'),
        ctrl(LogicalKeyboardKey.digit3, alt: true): () => _choisirStyleBloc('h3'),
        ctrl(LogicalKeyboardKey.digit0, alt: true): () => _choisirStyleBloc(null),
        // Clavier AZERTY : la rangée du haut donne & é " … à sans Maj.
        ctrl(LogicalKeyboardKey.ampersand, alt: true): () => _choisirStyleBloc('h1'),
        ctrl(const LogicalKeyboardKey(0xe9), alt: true): () => _choisirStyleBloc('h2'),
        ctrl(LogicalKeyboardKey.quote, alt: true): () => _choisirStyleBloc('h3'),
        ctrl(const LogicalKeyboardKey(0xe0), alt: true): () => _choisirStyleBloc(null),
        ctrl(LogicalKeyboardKey.keyQ, maj: true): () => _choisirStyleBloc('citation'),
        ctrl(LogicalKeyboardKey.space): _effacerFormat,
        ctrl(LogicalKeyboardKey.backslash): _effacerFormat,
      },
      if (widget.onConcentration != null) const SingleActivator(LogicalKeyboardKey.f11): widget.onConcentration!,
      if (_pinceau != null) const SingleActivator(LogicalKeyboardKey.escape): () => setState(_arreterPinceau),
    };
  }

  bool _surligne() => _controleur?.getSelectionStyle().attributes['background'] != null;

  void _basculerSurligneur() {
    final c = _controleur;
    if (c == null) return;
    c.formatSelection(_surligne() ? const BackgroundAttribute(null) : const BackgroundAttribute(couleurSurligneur));
    _focus.requestFocus();
  }

  Widget _barre(BuildContext context) {
    final c = _controleur!;
    final theme = Theme.of(context);
    final fiches = [
      for (final t in widget.projet.typesFiches)
        for (final f in t.fiches) (fiche: f, type: t),
    ];
    Widget bouton(IconData icone, String aide, Attribute a) => IconButton(
          icon: Icon(icone),
          tooltip: aide,
          isSelected: _actif(a),
          onPressed: () => _basculer(a),
        );
    const trait = SizedBox(height: 24, child: VerticalDivider(width: 10));
    const styles = {null: 'Normal', 'h1': 'Titre 1', 'h2': 'Titre 2', 'h3': 'Titre 3', 'citation': 'Citation'};
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
        borderRadius: widget.compacte ? null : BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: IconButtonTheme(
        // Boutons resserrés : toute la barre tient sur une ligne dès 1000 pixels de large.
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -2),
            iconSize: 21,
            padding: const EdgeInsets.all(6),
          ),
        ),
        child: _disposerBarre(
          [
            IconButton(icon: const Icon(Icons.undo), tooltip: 'Annuler (Ctrl+Z)', onPressed: c.hasUndo ? c.undo : null),
            IconButton(icon: const Icon(Icons.redo), tooltip: 'Rétablir (Ctrl+Y ou Ctrl+Maj+Z)', onPressed: c.hasRedo ? c.redo : null),
            trait,
            bouton(Icons.format_bold, 'Gras (Ctrl+B)', Attribute.bold),
            bouton(Icons.format_italic, 'Italique (Ctrl+I)', Attribute.italic),
            bouton(Icons.format_underline, 'Souligné (Ctrl+U)', Attribute.underline),
            bouton(Icons.format_strikethrough, 'Barré (Ctrl+Maj+X)', Attribute.strikeThrough),
            trait,
            bouton(Icons.format_align_left, 'Aligner à gauche (Ctrl+L)', Attribute.leftAlignment),
            bouton(Icons.format_align_center, 'Centrer (Ctrl+E)', Attribute.centerAlignment),
            bouton(Icons.format_align_right, 'Aligner à droite (Ctrl+R)', Attribute.rightAlignment),
            bouton(Icons.format_align_justify, 'Justifier (Ctrl+J)', Attribute.justifyAlignment),
            trait,
            PopupMenuButton<String?>(
              tooltip: 'Style du paragraphe',
              initialValue: _styleBloc,
              onSelected: _choisirStyleBloc,
              itemBuilder: (_) => [for (final e in styles.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(styles[_styleBloc] ?? 'Normal', style: theme.textTheme.labelLarge),
                  const Icon(Icons.arrow_drop_down),
                ]),
              ),
            ),
            trait,
            bouton(Icons.format_list_numbered, 'Liste numérotée (Ctrl+Maj+7)', Attribute.ol),
            bouton(Icons.format_list_bulleted, 'Liste à puces (Ctrl+Maj+8)', Attribute.ul),
            trait,
            IconButton(
              icon: const Icon(Icons.more_horiz),
              tooltip: 'Séparateur de scène (⁂)',
              onPressed: () => _insererEmbed(const BlockEmbed(typeSeparateur, '⁂')),
            ),
            IconButton(
              icon: const Icon(Icons.emoji_symbols_outlined),
              tooltip: 'Caractères spéciaux : É, Œ, « », —, symboles, lettres stylées 𝓐 𝔄 𝔸 (Ctrl+Maj+C)',
              onPressed: _caracteresSpeciaux,
            ),
            IconButton(
              icon: const Icon(Icons.sticky_note_2_outlined),
              tooltip: 'Ajouter une note (bas de page ou fin de chapitre)',
              onPressed: _ajouterNote,
            ),
            IconButton(
              icon: const Icon(Icons.border_color_outlined),
              tooltip: 'Surligner',
              isSelected: _surligne(),
              onPressed: _basculerSurligneur,
            ),
            IconButton(
              icon: const Icon(Icons.format_paint_outlined),
              tooltip: _pinceau == null
                  ? 'Reproduire la mise en forme : cliquez dans le texte modèle, puis ici, puis sélectionnez '
                      'le texte à mettre en forme (double clic : pour plusieurs passages, Échap pour finir)'
                  : _pinceauGarde
                      ? 'Pinceau actif pour plusieurs passages (cliquez ou Échap pour finir)'
                      : 'Pinceau actif : sélectionnez le texte à mettre en forme',
              isSelected: _pinceau != null,
              onPressed: _clicPinceau,
            ),
            IconButton(
              icon: const Icon(Icons.format_clear),
              tooltip: 'Effacer la mise en forme (Ctrl+Espace)',
              onPressed: _effacerFormat,
            ),
            PopupMenuButton<int>(
              tooltip: fiches.isEmpty ? "Créez d'abord une fiche" : "Insérer l'image d'une fiche",
              enabled: fiches.isNotEmpty,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              itemBuilder: (_) => [
                for (var i = 0; i < fiches.length; i++)
                  PopupMenuItem(
                      value: i,
                      child: Text('${fiches[i].fiche.nom}  ·  ${Modele.depuisJson(fiches[i].type.modeleJson).titreSingulier}')),
              ],
              onSelected: (i) => _insererImageDeFiche(fiches[i].fiche, fiches[i].type),
            ),
            trait,
            if (widget.onTypographie != null)
              IconButton(
                icon: const Icon(Icons.text_format),
                tooltip: 'Typographie à l\'écran (police, taille, interligne)',
                onPressed: widget.onTypographie,
              ),
            ListenableBuilder(
              listenable: LectureVoix.instance,
              builder: (context, _) => IconButton(
                icon: Icon(LectureVoix.instance.active ? Icons.stop_circle_outlined : Icons.volume_up_outlined),
                tooltip: LectureVoix.instance.active ? 'Arrêter la lecture' : 'Lire à voix haute (depuis le curseur ou la sélection)',
                isSelected: LectureVoix.instance.active,
                onPressed: _lireAVoixHaute,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.history),
              tooltip: 'Instantanés de la scène (comparer, restaurer)',
              onPressed: _instantanes,
            ),
            IconButton(
              icon: Badge(
                isLabelVisible: _commentaires.any((k) => !k.fait),
                label: Text('${_commentaires.where((k) => !k.fait).length}'),
                child: const Icon(Icons.add_comment_outlined),
              ),
              tooltip: 'Commenter le passage sélectionné ; sans sélection : les commentaires de la scène',
              onPressed: _commenter,
            ),
            IconButton(
              icon: const Icon(Icons.find_replace),
              tooltip: Reglages.instance.rechercheManuscrit && widget.onRechercheManuscrit != null
                  ? 'Rechercher et remplacer dans tout le manuscrit (Ctrl+F, Ctrl+H)'
                  : 'Rechercher et remplacer dans la scène (Ctrl+F, Ctrl+H)',
              isSelected: _rechercheOuverte,
              onPressed: () => _rechercheOuverte ? _fermerRecherche() : _rechercher(),
            ),
            if (!widget.compacte)
              if (_boutonMicro() case final micro?) ...[trait, micro],
          ],
        ),
      ),
    );
  }

  Widget? _boutonMicro() => Dictee.disponibleSurCettePlateforme
      ? IconButton.filledTonal(
          icon: Icon(_dicteeActive ? Icons.mic : Icons.mic_none),
          tooltip: _dicteeActive ? 'Arrêter la dictée' : 'Dicter',
          isSelected: _dicteeActive,
          onPressed: _dictee.basculer,
        )
      : null;

  /// Barre réduite du mode concentration : sortie, dictée, nombre de mots.
  Widget _barreConcentration(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      IconButton(
        icon: const Icon(Icons.fullscreen_exit),
        tooltip: 'Quitter le mode concentration (Échap)',
        onPressed: widget.onConcentration,
      ),
      const Spacer(),
      Text('$_mots mots', style: theme.textTheme.bodySmall),
      const SizedBox(width: 8),
      ?_boutonMicro(),
    ]);
  }

  /// Tous les boutons sur une seule ligne, centrée quand elle tient ; sinon elle
  /// défile horizontalement (au doigt, ou à la souris en faisant glisser).
  Widget _disposerBarre(List<Widget> boutons) => LayoutBuilder(
        builder: (context, contraintes) => ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: contraintes.maxWidth),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: boutons),
            ),
          ),
        ),
      );

  // ---------------------------------------------------------------- assistant IA

  /// Passage traité par l'assistant : la sélection, ou à défaut le paragraphe du curseur.
  (int, int) _passage() {
    final c = _controleur!;
    final sel = c.selection;
    final texte = c.document.toPlainText();
    if (sel.isValid && !sel.isCollapsed) return (sel.start, sel.end);
    var pos = sel.isValid ? sel.start.clamp(0, texte.length) : 0;
    if (pos == texte.length && pos > 0) pos--;
    var debut = texte.lastIndexOf('\n', pos > 0 && texte[pos] == '\n' ? pos - 1 : pos);
    debut = debut < 0 ? 0 : debut + 1;
    var fin = texte.indexOf('\n', pos);
    if (fin < 0) fin = texte.length;
    return (debut, fin);
  }

  /// Extraits du manuscrit (autres scènes) pour que l'IA imite le style de l'auteur.
  Future<String?> _extraitsStyle(bool imiter) async =>
      imiter ? extraitsDeStyle(widget.projet, exclure: widget.chemin, repli: _controleur!.document.toPlainText()) : null;

  Future<void> _actionIa(ActionIa action, {ActionPerso? perso}) async {
    final c = _controleur;
    if (c == null) return;
    final (debut, fin) = _passage();
    final passage = c.document.getPlainText(debut, fin - debut).trim();
    if (passage.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Sélectionnez un passage, ou placez le curseur dans un paragraphe."),
      ));
      return;
    }
    // Place pour la réponse : jusqu'à 3 fois le passage (longueur choisie dans la fenêtre).
    final place = AssistantIa.instance.placePourTexte(reponse: jetonsEstimes(passage) * (action == ActionIa.corriger ? 2 : 4));
    if (jetonsEstimes(passage) > place) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Passage trop long pour la mémoire de lecture : sélectionnez-en une partie, "
            "ou augmentez la mémoire de lecture dans Réglages → Assistant IA."),
      ));
      return;
    }
    final avantDebut = (debut - 1500).clamp(0, debut);
    final avant = c.document.getPlainText(avantDebut, debut - avantDebut);
    final r = await DialogueIa.ouvrir(
      context,
      action: action,
      passage: passage,
      titre: perso?.nom,
      reglages: perso?.reglages,
      consigne: (o, _) async => switch (action) {
        ActionIa.reformuler => consigneReformuler(passage, options: o, extraits: await _extraitsStyle(o.imiter)),
        ActionIa.developper => consigneDevelopper(passage, avant: avant, options: o, extraits: await _extraitsStyle(o.imiter)),
        ActionIa.perso => consigneActionPerso(perso!.id, passage,
            avant: avant, options: o, extraits: perso.reglages ? await _extraitsStyle(o.imiter) : null),
        _ => consigneCorriger(passage),
      },
    );
    if (r == null || !mounted) return;
    // Le texte a pu bouger pendant la génération : on retrouve le passage.
    final actuel = c.document.toPlainText();
    var d = debut;
    if (d + passage.length > actuel.length || actuel.substring(d, (d + passage.length).clamp(0, actuel.length)) != passage) {
      d = actuel.indexOf(passage);
      if (d < 0) {
        await Clipboard.setData(ClipboardData(text: r.texte));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Le passage a changé entre-temps : la proposition est copiée, collez-la où vous voulez.'),
          ));
        }
        return;
      }
    } else {
      // Espaces de début de passage (le passage a été « trim »).
      d = actuel.indexOf(passage, debut);
    }
    _instantaneAuto("Avant l'IA");
    if (r.remplacer) {
      c.replaceText(d, passage.length, r.texte, TextSelection.collapsed(offset: d + r.texte.length));
    } else {
      final finPassage = d + passage.length;
      final paragrapheEntier = finPassage < actuel.length && actuel[finPassage] == '\n';
      final ajout = paragrapheEntier ? '\n${r.texte}' : ' ${r.texte}';
      c.replaceText(finPassage, 0, ajout, TextSelection.collapsed(offset: finPassage + ajout.length));
    }
    _focus.requestFocus();
  }

  /// Synonymes du mot ou de l'expression sélectionné (ou du mot sous le curseur).
  Future<void> _synonymes() async {
    final c = _controleur;
    if (c == null) return;
    final texte = c.document.toPlainText();
    final sel = c.selection;
    var debut = sel.isValid ? sel.start.clamp(0, texte.length) : 0;
    var fin = sel.isValid ? sel.end.clamp(0, texte.length) : 0;
    final lettre = RegExp(r"[\p{L}\p{N}'’-]", unicode: true);
    if (debut == fin) {
      while (debut > 0 && lettre.hasMatch(texte[debut - 1])) {
        debut--;
      }
      while (fin < texte.length && lettre.hasMatch(texte[fin])) {
        fin++;
      }
    }
    // Sans les espaces et la ponctuation des bords.
    while (debut < fin && !lettre.hasMatch(texte[debut])) {
      debut++;
    }
    while (fin > debut && !lettre.hasMatch(texte[fin - 1])) {
      fin--;
    }
    final expression = texte.substring(debut, fin);
    if (expression.isEmpty || expression.length > 80 || expression.contains('\n')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Sélectionnez un mot ou une courte expression (ou placez le curseur dans un mot).'),
      ));
      return;
    }
    // La phrase qui l'entoure, pour des synonymes adaptés au contexte.
    final finPhrase = RegExp(r'[.!?…\n]');
    var d = debut;
    while (d > 0 && !finPhrase.hasMatch(texte[d - 1])) {
      d--;
    }
    var f = fin;
    while (f < texte.length && !finPhrase.hasMatch(texte[f])) {
      f++;
    }
    if (f < texte.length && texte[f] != '\n') f++;
    final phrase = texte.substring(d, f).trim();
    var choix = await DialogueSynonymes.ouvrir(context, expression: expression, phrase: phrase);
    if (choix == null || !mounted) return;
    // Majuscule gardée en début de phrase.
    final initiale = expression[0];
    if (initiale != initiale.toLowerCase() && choix[0] == choix[0].toLowerCase()) {
      choix = choix[0].toUpperCase() + choix.substring(1);
    }
    final actuel = c.document.toPlainText();
    var position = debut;
    if (position + expression.length > actuel.length || actuel.substring(position, position + expression.length) != expression) {
      position = actuel.indexOf(expression);
      if (position < 0) {
        await Clipboard.setData(ClipboardData(text: choix));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Le texte a changé entre-temps : le synonyme est copié, collez-le où vous voulez.'),
          ));
        }
        return;
      }
    }
    c.replaceText(position, expression.length, choix, TextSelection(baseOffset: position, extentOffset: position + choix.length));
    _focus.requestFocus();
  }

  static const _infoReperer = "Repérer les personnages et lieux sans fiche (IA) : dans la sélection, ou toute la scène";

  /// L'IA repère dans la sélection (ou toute la scène) les personnages et lieux sans fiche.
  Future<void> _reperer() async {
    final c = _controleur;
    if (c == null) return;
    final texte = c.selection.isValid && !c.selection.isCollapsed
        ? c.document.toPlainText().substring(c.selection.start, c.selection.end)
        : c.document.toPlainText();
    if (texte.trim().isEmpty) return;
    final n = await ouvrirReperageIa(context, widget.projet, texte);
    if (n > 0) {
      widget.onModifie();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n > 1 ? '$n fiches créées dans l\'Univers.' : 'Fiche créée dans l\'Univers.')));
      }
    }
  }

  Widget _boutonsIa(BuildContext context) {
    final etroit = MediaQuery.sizeOf(context).width < 600;
    String nom(ActionIa a) => switch (a) {
          ActionIa.reformuler => 'Reformuler',
          ActionIa.corriger => 'Corriger',
          ActionIa.developper => 'Développer',
          ActionIa.decrireImage => 'Décrire',
          ActionIa.perso => 'Mes actions',
        };
    final perso = ConsignesIa.instance.actionsPerso;
    Widget bouton(ActionIa a, IconData icone) => etroit
        ? IconButton(icon: Icon(icone, size: 20), tooltip: nom(a), onPressed: () => _actionIa(a))
        : TextButton.icon(icon: Icon(icone, size: 18), label: Text(nom(a)), onPressed: () => _actionIa(a));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (etroit)
        IconButton(icon: const Icon(Icons.swap_horiz, size: 20), tooltip: 'Synonymes', onPressed: _synonymes)
      else
        TextButton.icon(icon: const Icon(Icons.swap_horiz, size: 18), label: const Text('Synonymes'), onPressed: _synonymes),
      bouton(ActionIa.reformuler, Icons.autorenew),
      bouton(ActionIa.corriger, Icons.spellcheck),
      bouton(ActionIa.developper, Icons.unfold_more),
      if (perso.isNotEmpty)
        PopupMenuButton<ActionPerso>(
          tooltip: 'Mes actions',
          onSelected: (a) => _actionIa(ActionIa.perso, perso: a),
          itemBuilder: (_) => [for (final a in perso) PopupMenuItem(value: a, child: Text(a.nom))],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: etroit
                ? const Icon(Icons.auto_fix_high, size: 20)
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.auto_fix_high, size: 18, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 6),
                    Text('Mes actions', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                    Icon(Icons.arrow_drop_down, size: 18, color: Theme.of(context).colorScheme.primary),
                  ]),
          ),
        ),
      if (etroit)
        IconButton(icon: const Icon(Icons.person_search_outlined, size: 20), tooltip: _infoReperer, onPressed: _reperer)
      else
        Tooltip(
          message: _infoReperer,
          child: TextButton.icon(icon: const Icon(Icons.person_search_outlined, size: 18), label: const Text('Repérer'), onPressed: _reperer),
        ),
    ]);
  }

  /// Bas de l'écran en interface compacte : mots, gros bouton de dictée, outils et idée.
  Widget _barreBasCompacte(BuildContext context) {
    final theme = Theme.of(context);
    final auto = Reglages.instance.sauvegardeAuto;
    final totalMots = widget.projet.chapitresDuRecit.expand((ch) => ch.scenes).fold<int>(0, (n, sc) => n + (sc.chemin == widget.chemin ? _mots : sc.mots));
    final etat = switch (_etat) {
      _Etat.enregistre => 'Enregistré',
      _Etat.modifie => auto ? 'Modifié…' : 'Non enregistré',
      _Etat.erreur => "Erreur d'enregistrement",
    };
    final micro = Dictee.disponibleSurCettePlateforme
        ? IconButton.filledTonal(
            iconSize: 30,
            style: IconButton.styleFrom(fixedSize: const Size(64, 64), shape: const CircleBorder()),
            icon: Icon(_dicteeActive ? Icons.mic : Icons.mic_none),
            tooltip: _dicteeActive ? 'Arrêter la dictée' : 'Dicter',
            isSelected: _dicteeActive,
            onPressed: _dictee.basculer,
          )
        : null;
    return SizedBox(
      height: 76,
      child: Stack(alignment: Alignment.center, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('$_mots / $totalMots mots', style: theme.textTheme.labelLarge),
                const IndicateurEcriture(compact: true),
              ]),
              Text(etat, style: theme.textTheme.bodySmall?.copyWith(color: _etat == _Etat.erreur ? theme.colorScheme.error : null)),
            ]),
          ),
        ),
        ?micro,
        Align(
          alignment: Alignment.centerRight,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PopupMenuButton<String>(
              tooltip: 'Outils',
              icon: const IconeIa(),
              onSelected: (v) => switch (v) {
                'synonymes' => _synonymes(),
                'reformuler' => _actionIa(ActionIa.reformuler),
                'corriger' => _actionIa(ActionIa.corriger),
                'developper' => _actionIa(ActionIa.developper),
                'reperer' => _reperer(),
                final String v when v.startsWith('perso:') => _actionIa(ActionIa.perso,
                    perso: ConsignesIa.instance.actionsPerso.where((a) => 'perso:${a.id}' == v).firstOrNull),
                'concentration' => widget.onConcentration?.call(),
                'enregistrer' => _enregistrer(force: true),
                _ => null,
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'synonymes', child: ListTile(leading: Icon(Icons.swap_horiz), title: Text('Synonymes'), dense: true)),
                const PopupMenuItem(value: 'reformuler', child: ListTile(leading: Icon(Icons.autorenew), title: Text('Reformuler'), dense: true)),
                const PopupMenuItem(value: 'corriger', child: ListTile(leading: Icon(Icons.spellcheck), title: Text('Corriger'), dense: true)),
                const PopupMenuItem(value: 'developper', child: ListTile(leading: Icon(Icons.unfold_more), title: Text('Développer'), dense: true)),
                const PopupMenuItem(value: 'reperer', child: ListTile(leading: Icon(Icons.person_search_outlined), title: Text('Repérer personnages et lieux'), dense: true)),
                for (final a in ConsignesIa.instance.actionsPerso)
                  PopupMenuItem(value: 'perso:${a.id}', child: ListTile(leading: const Icon(Icons.auto_fix_high), title: Text(a.nom), dense: true)),
                const PopupMenuDivider(),
                if (widget.onConcentration != null)
                  const PopupMenuItem(value: 'concentration', child: ListTile(leading: Icon(Icons.fullscreen), title: Text('Mode concentration'), dense: true)),
                if (!auto || _etat == _Etat.erreur)
                  const PopupMenuItem(value: 'enregistrer', child: ListTile(leading: Icon(Icons.save_outlined), title: Text('Enregistrer'), dense: true)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton.outlined(
                icon: const Icon(Icons.lightbulb_outline),
                tooltip: 'Noter une idée',
                onPressed: () => noterIdeeRapide(context, widget.projet.racine),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _ligneEtat(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final auto = r.sauvegardeAuto;
    final etat = switch (_etat) {
      _Etat.enregistre => 'Enregistré',
      _Etat.modifie => auto ? 'Modifié…' : 'Non enregistré',
      _Etat.erreur => "Erreur d'enregistrement",
    };
    final pagesScene = pagesEstimees(_mots);
    final totalMots = widget.projet.chapitresDuRecit.expand((ch) => ch.scenes).fold<int>(0, (n, sc) => n + (sc.chemin == widget.chemin ? _mots : sc.mots));
    final format = (formatsLivre[r.formatCible] ?? formatsLivre.values.first).nom.split(' (').first;
    final actions = [
      _boutonsIa(context),
      if (AnalyseActive.instance.active)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Tooltip(
            message: 'Répétitions proches surlignées en violet, tics de votre liste soulignés en orange',
            child: InputChip(
              avatar: const Icon(Icons.manage_search, size: 16),
              label: const Text('Analyse du style'),
              visualDensity: VisualDensity.compact,
              deleteButtonTooltipMessage: 'Arrêter le surlignage',
              onDeleted: () => AnalyseActive.instance.active = false,
            ),
          ),
        ),
    ];
    final infos = [
      const IndicateurEcriture(),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          '$etat · $_mots mots · ≈ $pagesScene / ${pagesEstimees(totalMots)} page${pagesEstimees(totalMots) > 1 ? 's' : ''} ($format)',
          style: theme.textTheme.bodySmall,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
        ),
      ),
      if (!auto || _etat == _Etat.erreur)
        TextButton.icon(
          onPressed: _etat == _Etat.enregistre ? null : () => _enregistrer(force: true),
          icon: const Icon(Icons.save_outlined, size: 18),
          label: const Text('Enregistrer (Ctrl+S)'),
        ),
    ];
    return LayoutBuilder(builder: (context, place) {
      if (place.maxWidth >= 860) return Row(children: [...actions, const Spacer(), ...infos]);
      // Tablette en portrait : deux lignes, et les boutons défilent s'ils ne tiennent pas.
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: actions)),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: infos),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _controleur;
    final theme = Theme.of(context);
    final r = Reglages.instance;
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    if (c == null) return const Center(child: CircularProgressIndicator());

    final couleurPage = r.couleurPage == null ? theme.colorScheme.surface : Color(r.couleurPage!);
    final encre = couleurPage.computeLuminance() > 0.5 ? const Color(0xFF2B2520) : const Color(0xFFEDE6DD);
    final police = r.policeTexte;
    final taille = widget.concentration ? r.tailleConcentration : r.tailleTexte;
    final styleTexte = TextStyle(
        fontFamily: police, fontSize: taille, height: widget.concentration ? r.interligneConcentration : r.interligne, color: encre);
    DefaultTextBlockStyle bloc(TextStyle st, double avant, double apres) =>
        DefaultTextBlockStyle(st, const HorizontalSpacing(0, 0), VerticalSpacing(avant, apres), const VerticalSpacing(0, 0), null);
    final etroit = MediaQuery.sizeOf(context).width < 600;

    final compacte = widget.compacte && !widget.concentration;
    // Téléphone, clavier ouvert sur le texte : on ne garde que le récit et la barre
    // d'édition ; tout le reste revient quand le clavier se ferme.
    final ecriture = compacte && _focus.hasFocus && _clavierOuvert(context);
    Widget centre(Widget enfant) => Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: widget.concentration && Reglages.instance.largeurColonne > 860 ? 860 : Reglages.instance.largeurColonne),
            child: Padding(
              padding: compacte ? EdgeInsets.zero : EdgeInsets.symmetric(horizontal: etroit ? 6 : 20),
              child: enfant,
            ),
          ),
        );
    final page = Container(
      decoration: compacte
          ? BoxDecoration(color: couleurPage)
          : BoxDecoration(
              color: couleurPage,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 2))],
            ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        if (widget.sansTitreScene || ecriture) SizedBox(height: ecriture ? 8 : 16) else Padding(
          padding: EdgeInsets.fromLTRB(etroit ? 16 : 28, 20, etroit ? 16 : 28, 4),
          child: TextField(
            controller: _titre,
            onChanged: (_) => _planifier(),
            style: TextStyle(fontFamily: police, fontSize: taille * 1.75, fontWeight: FontWeight.w600, color: encre),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Titre de la scène',
              hintStyle: TextStyle(color: encre.withValues(alpha: 0.35)),
            ),
          ),
        ),
        if (!ecriture) Padding(
          padding: EdgeInsets.fromLTRB(etroit ? 12 : 24, 0, etroit ? 12 : 24, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              // Page hors récit (dédicace, remerciements…) : ni date, ni fiches liées,
              // ni fiche de scène ; seul le statut reste.
              if (!widget.chapitre.horsRecit) BandeauChronologie(
                projet: widget.projet,
                meta: _meta,
                texte: () => c.document.toPlainText(),
                couleur: encre,
                onModifie: () {
                  setState(() {});
                  _planifier();
                },
              ),
              BandeauScene(
                projet: widget.projet,
                meta: _meta,
                mots: _mots,
                couleur: encre,
                ficheScene: !widget.chapitre.horsRecit,
                onModifie: () {
                  setState(() {});
                  _planifier();
                  _enregistrer();
                },
              ),
            ]),
          ),
        ),
        Expanded(
          // Pinceau : appliqué quand la sélection à la souris (ou au doigt) est terminée.
          child: Listener(
            onPointerDown: _compterClics,
            onPointerUp: (_) {
              if (_pinceau != null) Future.delayed(const Duration(milliseconds: 80), _appliquerPinceau);
              if (_clics >= 3) Future.delayed(const Duration(milliseconds: 40), _selectionnerParagraphe);
            },
            child: QuillEditor.basic(
            controller: c,
            focusNode: _focus,
            scrollController: _defilement,
            config: QuillEditorConfig(
              editorKey: _cleEditeur,
              padding: EdgeInsets.fromLTRB(
                  etroit ? 16 : 28, 0, etroit ? 16 : 28, r.machineAEcrire ? MediaQuery.sizeOf(context).height * 0.5 : 200),
              placeholder: 'Il était une fois…',
              textCapitalization: TextCapitalization.sentences,
              contextMenuBuilder: _menuContextuel,
              customStyleBuilder: (attribut) => attribut.key == 'color' && couleurMarqueCommentaire(attribut.value) != null
                  ? TextStyle(color: encre, backgroundColor: Color(0x55000000 | couleurMarqueCommentaire(attribut.value)!))
                  : attribut.key == 'color' && attribut.value == couleurRepetition
                  ? TextStyle(color: encre, backgroundColor: const Color(0x55B388FF))
                  : attribut.key == 'color' && attribut.value == couleurTic
                  ? TextStyle(
                      color: encre,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dotted,
                      decorationColor: const Color(0xFFF57C00),
                      decorationThickness: 2,
                    )
                  : attribut.key == 'color' && attribut.value == couleurGrammaire
                  ? TextStyle(
                      color: encre,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.wavy,
                      decorationColor: couleurSoulignementGrammaire,
                      decorationThickness: 1.6,
                    )
                  : attribut.key == 'color' && attribut.value == couleurRechercheCourante
                  ? TextStyle(color: Colors.black, backgroundColor: const Color(0xFFFF9800))
                  : attribut.key == 'color' && attribut.value == couleurRecherche
                  ? TextStyle(color: Colors.black, backgroundColor: const Color(0xFFFFEB3B))
                  : attribut.key == 'color' && attribut.value == couleurFaute
                  ? TextStyle(
                      color: encre,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.wavy,
                      decorationColor: const Color(0xFFD32F2F),
                      decorationThickness: 1.6,
                    )
                  : const TextStyle(),
              customStyles: DefaultStyles(
                paragraph: bloc(styleTexte, 0, taille * 0.7),
                h1: bloc(styleTexte.copyWith(fontSize: taille * 1.6, fontWeight: FontWeight.w600, height: 1.3), 16, 8),
                h2: bloc(styleTexte.copyWith(fontSize: taille * 1.35, fontWeight: FontWeight.w600, height: 1.3), 12, 6),
                h3: bloc(styleTexte.copyWith(fontSize: taille * 1.15, fontWeight: FontWeight.w600, height: 1.3), 10, 4),
                lists: DefaultListBlockStyle(styleTexte, const HorizontalSpacing(0, 0), const VerticalSpacing(0, 6),
                    const VerticalSpacing(0, 0), null, null),
                placeHolder: bloc(styleTexte.copyWith(color: encre.withValues(alpha: 0.35)), 0, 0),
              ),
              embedBuilders: [
                _ConstructeurImageFiche(
                  racine: widget.projet.racine,
                  nomFiche: _nomFiche,
                  ouvrirFiche: widget.onOuvrirFiche,
                ),
                _ConstructeurSeparateur(),
                _ConstructeurNote(onModifier: _modifierNote),
              ],
            ),
          ),
          ),
        ),
      ]),
    );

    return CallbackShortcuts(
      bindings: _raccourcis,
      child: Container(
        color: r.couleurFond == null ? theme.colorScheme.surfaceContainerLowest : Color(r.couleurFond!),
        // Le texte défile sur toute la largeur : l'ascenseur est au bord droit de l'écran
        // (ou du volet), et non au bord de la page centrée.
        child: Column(children: [
          SizedBox(height: compacte ? 0 : 8),
          centre(Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.concentration)
              _barreConcentration(context)
            else ...[
              if (!ecriture) DonneesChapitre(
                key: ValueKey(widget.chapitre.chemin),
                projet: widget.projet,
                chapitre: widget.chapitre,
                numero: widget.numeroChapitre,
                compacte: compacte,
                debut: compacte || widget.onConcentration == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.fullscreen),
                        tooltip: 'Mode concentration (Échap pour sortir)',
                        visualDensity: VisualDensity.compact,
                        onPressed: widget.onConcentration,
                      ),
              ),
              SizedBox(height: compacte ? 0 : 8),
              _barre(context),
              if (_rechercheOuverte) _barreRecherche(context),
            ],
            if (_provisoire.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                child: Text('🎤 $_provisoire', style: theme.textTheme.bodyMedium),
              ),
            SizedBox(height: compacte ? 0 : 8),
          ])),
          Expanded(
            child: Scrollbar(
              controller: _defilement,
              notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: centre(page),
              ),
            ),
          ),
          centre(Column(mainAxisSize: MainAxisSize.min, children: [
            if (compacte && (!ecriture || _dicteeActive))
              _barreBasCompacte(context)
            else if (!widget.concentration)
              _ligneEtat(context),
          ])),
          SizedBox(height: compacte ? 0 : 4),
        ]),
      ),
    );
  }
}

/// En-tête du chapitre : titre, et données repliables (description, objectifs du récit),
/// enregistrées dans l'en-tête du fichier `_chapitre.md`.
class DonneesChapitre extends StatefulWidget {
  const DonneesChapitre({
    super.key,
    required this.projet,
    required this.chapitre,
    required this.numero,
    this.debut,
    this.compacte = false,
  });

  /// Interface compacte : une ligne (titre et bouton des réglages du chapitre), repliée par défaut.
  final bool compacte;
  final ProjetInfo projet;
  final ChapitreInfo chapitre;
  final int numero;

  /// Bouton placé à gauche de la ligne du titre (mode concentration).
  final Widget? debut;

  @override
  State<DonneesChapitre> createState() => _DonneesChapitreState();
}

class _DonneesChapitreState extends State<DonneesChapitre> {
  final _description = TextEditingController();
  final _objectifs = TextEditingController();
  Map<String, dynamic> _meta = {};
  String _corps = '';
  bool _charge = false;
  bool _modifie = false;
  Timer? _minuterie;

  /// Interface compacte : description et objectifs affichés.
  bool _ouvertCompact = false;

  String get _fichier => '${widget.chapitre.chemin}/_chapitre.md';

  @override
  void initState() {
    super.initState();
    Reglages.instance.addListener(_reglagesChanges);
    _charger();
  }

  void _reglagesChanges() {
    if (mounted) setState(() {});
  }

  Future<void> _charger() async {
    try {
      final d = await lireDocument(racine: widget.projet.racine, chemin: _fichier);
      _meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
      _corps = d.corps;
    } catch (_) {
      // Ancien chapitre sans fichier _chapitre.md : il sera créé au premier enregistrement.
      _meta = {'titre': widget.chapitre.titre};
    }
    _description.text = (_meta['description'] as String?) ?? '';
    _objectifs.text = (_meta['objectifs'] as String?) ?? '';
    if (mounted) setState(() => _charge = true);
  }

  void _planifier() {
    _modifie = true;
    Modifications.instance.modifie(this, _enregistrer);
    final r = Reglages.instance;
    if (!r.sauvegardeAuto) return;
    if (r.intervalleSauvegarde <= 0) _minuterie?.cancel();
    if (r.intervalleSauvegarde > 0 && (_minuterie?.isActive ?? false)) return;
    _minuterie = Timer(r.delaiSauvegarde, _enregistrer);
  }

  Future<void> _enregistrer() async {
    _minuterie?.cancel();
    if (!_modifie) return;
    _modifie = false;
    void poser(String cle, String v) => v.trim().isEmpty ? _meta.remove(cle) : _meta[cle] = v;
    poser('description', _description.text);
    poser('objectifs', _objectifs.text);
    try {
      await ecrireDocument(racine: widget.projet.racine, chemin: _fichier, metaJson: jsonEncode(_meta), corps: _corps);
      Modifications.instance.enregistre(this);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  @override
  void dispose() {
    // On enregistre toujours en quittant, même sans sauvegarde automatique.
    if (_modifie) {
      suivreEnregistrement(_enregistrer());
    } else {
      Modifications.instance.oublier(this);
    }
    Reglages.instance.removeListener(_reglagesChanges);
    _minuterie?.cancel();
    _description.dispose();
    _objectifs.dispose();
    super.dispose();
  }

  Widget _panneau(BuildContext context, IconData icone, String titre, String aide, TextEditingController c) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: theme.colorScheme.surfaceContainer,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Icon(icone, size: 16, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(titre.toUpperCase(), style: theme.textTheme.labelMedium?.copyWith(letterSpacing: 0.8)),
          ]),
        ),
        TextField(
          controller: c,
          enabled: _charge,
          minLines: 3,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          style: theme.textTheme.bodyMedium,
          onChanged: (_) => _planifier(),
          decoration: InputDecoration(
            hintText: aide,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final visibles = r.donneesChapitreVisibles;
    final mots = widget.chapitre.scenes.fold<int>(0, (n, s) => n + s.mots);
    final description = _panneau(context, Icons.notes, 'Description du chapitre', "Résumé de ce qu'il se passe…", _description);
    final objectifs = _panneau(context, Icons.flag_outlined, 'Objectifs du récit', "Enjeux, évolution de l'intrigue…", _objectifs);
    if (widget.compacte) {
      return Material(
        color: theme.colorScheme.surfaceContainerLow,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(children: [
              Icon(Icons.menu_book_outlined, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  enteteChapitre(widget.numero, widget.chapitre.titre, r.titresChapitre),
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text('$mots', style: theme.textTheme.labelSmall),
              IconButton(
                icon: const Icon(Icons.tune),
                tooltip: _ouvertCompact ? 'Masquer description et objectifs' : 'Description et objectifs du chapitre',
                isSelected: _ouvertCompact,
                onPressed: () => setState(() => _ouvertCompact = !_ouvertCompact),
              ),
            ]),
          ),
          if (_ouvertCompact)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(children: [description, const SizedBox(height: 8), objectifs]),
            ),
        ]),
      );
    }
    return Column(children: [
      Row(children: [
        // Même largeur des deux côtés : le titre reste centré.
        SizedBox(width: 48, child: Align(alignment: Alignment.centerLeft, child: widget.debut)),
        Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Flexible(
          child: Text(
            enteteChapitre(widget.numero, widget.chapitre.titre, r.titresChapitre),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        Tooltip(
          message: 'Mots dans ce chapitre',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$mots', style: theme.textTheme.labelSmall),
          ),
        ),
        IconButton(
          icon: Icon(visibles ? Icons.expand_less : Icons.expand_more),
          tooltip: visibles ? 'Masquer description et objectifs' : 'Afficher description et objectifs',
          visualDensity: VisualDensity.compact,
          onPressed: () => r.modifier((r) => r.donneesChapitreVisibles = !visibles),
        ),
        ])),
        const SizedBox(width: 48),
      ]),
      AnimatedSize(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.topCenter,
        child: !visibles
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LayoutBuilder(
                  builder: (context, contraintes) => contraintes.maxWidth < 640
                      ? Column(children: [description, const SizedBox(height: 8), objectifs])
                      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: description),
                          const SizedBox(width: 12),
                          Expanded(child: objectifs),
                        ]),
                ),
              ),
      ),
    ]);
  }
}

/// Affichage d'une image liée à une fiche, avec un lien vers la fiche.
class _ConstructeurImageFiche extends EmbedBuilder {
  _ConstructeurImageFiche({required this.racine, required this.nomFiche, required this.ouvrirFiche});
  final String racine;
  final String Function(String) nomFiche;
  final void Function(String) ouvrirFiche;

  @override
  String get key => typeImageFiche;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final donnees = ImageFiche.depuisJson(embedContext.node.value.data as String);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(children: [
        FutureBuilder<Uint8List>(
          future: imageDuProjet(racine, donnees.src),
          builder: (context, s) {
            if (s.hasError) {
              return Text('Image introuvable : ${donnees.src}', style: TextStyle(color: theme.colorScheme.error));
            }
            if (!s.hasData) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Image.memory(s.data!, fit: BoxFit.contain),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text(donnees.alt, style: theme.textTheme.bodySmall),
          if (donnees.fiche.isNotEmpty)
            ActionChip(
            avatar: const Icon(Icons.badge_outlined, size: 16),
            label: Text(nomFiche(donnees.fiche)),
            onPressed: () => ouvrirFiche(donnees.fiche),
          ),
        ]),
      ]),
    );
  }
}

/// Appel de note dans le texte : son numéro en exposant ; un clic pour lire ou modifier la note.
class _ConstructeurNote extends EmbedBuilder {
  _ConstructeurNote({required this.onModifier});
  final void Function(int position, String texte) onModifier;

  @override
  String get key => typeNote;

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final position = embedContext.node.documentOffset;
    // Numéro : rang de la note dans la scène.
    var numero = 1;
    var i = 0;
    for (final op in embedContext.controller.document.toDelta().toList()) {
      if (i >= position) break;
      if (op.data is Map && (op.data as Map).containsKey(typeNote)) numero++;
      i += op.length ?? 0;
    }
    final texte = '${(embedContext.node.value.data)}';
    final theme = Theme.of(context);
    return Tooltip(
      message: texte,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => onModifier(position, texte),
          child: Transform.translate(
            offset: Offset(0, -(embedContext.textStyle.fontSize ?? 16) * 0.35),
            child: Text(
              '$numero',
              style: embedContext.textStyle.copyWith(
                fontSize: (embedContext.textStyle.fontSize ?? 16) * 0.65,
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConstructeurSeparateur extends EmbedBuilder {
  @override
  String get key => typeSeparateur;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(child: Text('⁂', style: Theme.of(context).textTheme.titleLarge)),
      );
}
