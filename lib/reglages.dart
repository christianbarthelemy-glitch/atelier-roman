// Réglages du logiciel, enregistrés dans un petit fichier JSON
// (~/.local/share/com.example.atelier_roman/reglages.json sous Linux).
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'typographie.dart';

/// Polices proposées pour le texte du roman. Les noms génériques (serif, sans-serif,
/// monospace) existent partout ; les autres sont utilisées si elles sont installées.
const policesProposees = <String, String>{
  'serif': 'Avec empattements (classique)',
  'sans-serif': 'Sans empattements',
  'monospace': 'Machine à écrire',
  'Ubuntu': 'Ubuntu',
  'Noto Serif': 'Noto Serif',
  'Liberation Serif': 'Liberation Serif',
  'DejaVu Serif': 'DejaVu Serif',
  'Georgia': 'Georgia',
};

/// Intervalles de sauvegarde automatique proposés, en secondes (0 = dès que vous faites une pause).
const intervallesSauvegarde = <int, String>{
  0: 'Dès que je fais une pause (1 s)',
  60: 'Toutes les minutes',
  120: 'Toutes les 2 minutes',
  300: 'Toutes les 5 minutes',
  600: 'Toutes les 10 minutes',
  900: 'Toutes les 15 minutes',
  1800: 'Toutes les 30 minutes',
};

/// Format d'un livre : dimensions de la page et marges, en centimètres.
class FormatLivre {
  const FormatLivre(this.nom, this.largeur, this.hauteur, this.marge);
  final String nom;
  final double largeur;
  final double hauteur;
  final double marge;
}

const formatsLivre = <String, FormatLivre>{
  'poche': FormatLivre('Poche (11 × 17,8 cm)', 11, 17.8, 1.3),
  'roman': FormatLivre('Roman (13 × 20 cm)', 13, 20, 1.6),
  'a5': FormatLivre('A5 (14,8 × 21 cm)', 14.8, 21, 1.8),
  'grand': FormatLivre('Grand format (15,5 × 24 cm)', 15.5, 24, 2),
  'a4': FormatLivre('A4 (21 × 29,7 cm)', 21, 29.7, 2.5),
};

/// Nombre de pages estimé pour [mots] au format du livre et avec la typographie de l'aperçu.
int pagesEstimees(int mots) {
  final r = Reglages.instance;
  final f = formatsLivre[r.formatCible] ?? formatsLivre.values.first;
  const ptParCm = 28.35;
  final m = r.margeEffective;
  final lignes = (f.hauteur - 2 * m) * ptParCm / (r.tailleApercu * r.interligneApercu);
  final caracteres = (f.largeur - 2 * m) * ptParCm / (r.tailleApercu * 0.48);
  final motsParPage = (lignes * caracteres / 6.2).clamp(50, 2000);
  return mots == 0 ? 0 : (mots / motsParPage).ceil();
}

/// Structure du manuscrit : noms des niveaux au-dessus du chapitre, du plus
/// grand au plus petit (vide : Chapitre > Scène). Si le dernier élément est
/// « Chapitre » ([marqueSansScene]), le chapitre est le dernier niveau : le texte
/// s'écrit directement dedans, sans scènes.
typedef Niveaux = List<String>;

const marqueSansScene = 'Chapitre';

/// Vrai si la structure n'a pas de scènes (le texte est dans le chapitre).
bool sansScenes(Niveaux n) => n.isNotEmpty && n.last.toLowerCase() == 'chapitre';

/// Les seuls regroupements au-dessus du chapitre (sans la marque « sans scènes »).
Niveaux regroupements(Niveaux n) => sansScenes(n) ? n.sublist(0, n.length - 1) : n;

/// Construit une structure à partir de ses regroupements.
Niveaux structureDe(Niveaux groupes, {required bool scenes}) => [...groupes, if (!scenes) marqueSansScene];

/// « Tome > Partie > Chapitre > Scène », ou « Chapitre » seul.
String nomStructure(Niveaux n) => [...regroupements(n), 'Chapitre', if (!sansScenes(n)) 'Scène'].join(' > ');

/// Lit « Tome > Partie » (ou « Tome, Partie ») : les regroupements seuls.
/// Chapitre et Scène, s'ils sont tapés, sont ignorés.
Niveaux lireNiveaux(String texte) {
  final vus = <String>{};
  return [
    for (final n in texte.split(RegExp(r'\s*[>,;/]\s*')))
      if (n.trim().isNotEmpty &&
          !const {'chapitre', 'chapitres', 'scène', 'scene', 'scènes', 'scenes'}.contains(n.trim().toLowerCase()) &&
          vus.add(n.trim().toLowerCase()))
        n.trim()[0].toUpperCase() + n.trim().substring(1),
  ];
}

/// Vrai si le texte tapé finit par « Chapitre » sans « Scène » : structure sans scènes.
bool texteSansScenes(String texte) {
  final mots = [for (final n in texte.split(RegExp(r'\s*[>,;/]\s*'))) if (n.trim().isNotEmpty) n.trim().toLowerCase()];
  return mots.isNotEmpty && const {'chapitre', 'chapitres'}.contains(mots.last);
}

bool memesNiveaux(Niveaux a, Niveaux b) =>
    a.length == b.length && [for (var i = 0; i < a.length; i++) a[i].toLowerCase() == b[i].toLowerCase()].every((x) => x);

/// Choix de l'interface (Réglages → Apparence).
const interfacesProposees = <String, String>{
  'auto': 'Automatique : compacte sur téléphone, complète sur tablette et ordinateur',
  'compacte': 'Compacte (petit écran)',
  'complete': 'Complète (panneau de gauche)',
};

/// Vrai si l'écran du roman doit utiliser l'interface compacte : une barre en haut,
/// la mise en forme sur une ligne et la dictée en bas, sans panneau de gauche.
bool interfaceCompacte(BuildContext context) => switch (Reglages.instance.interface) {
      'compacte' => true,
      'complete' => false,
      _ => (Platform.isAndroid || Platform.isIOS) && MediaQuery.sizeOf(context).shortestSide < 600,
    };

const structuresParDefaut = <Niveaux>[[], ['Livre'], [marqueSansScene]];

const alignementsImprime = <String, String>{
  'editeur': "Fidèle à l'éditeur",
  'justifie': 'Justifié',
  'gauche': 'À gauche',
};

final largeursColonne = <double, String>{
  640: 'Étroite',
  800: 'Moyenne',
  1000: 'Large',
  4000: "Toute la largeur de l'écran",
};

const titresDeChapitre = <String, String>{
  'numero_titre': '« Chapitre 1 » puis le titre',
  'titre': 'Le titre seul (le numéro s\'il n\'y a pas de titre)',
  'numero': '« Chapitre 1 » seul',
};

/// Titre d'un chapitre en tête de l'éditeur, selon le réglage d'impression « Titre des
/// chapitres » : le titre seul s'il est demandé (et qu'il existe), sinon « Chapitre N. titre ».
String enteteChapitre(int numero, String titre, String mode) {
  final t = titre.trim();
  if (numero == 0) return t; // page hors récit : jamais numérotée
  if (t.isEmpty) return 'Chapitre $numero';
  return mode == 'titre' ? t : 'Chapitre $numero. $t';
}

final margesLivre = <double, String>{
  0: 'Celles du format',
  1.0: '1 cm',
  1.5: '1,5 cm',
  2.0: '2 cm',
  2.5: '2,5 cm',
  3.0: '3 cm',
};

final alineas = <double, String>{
  0.0: 'Aucun retrait',
  0.5: '0,5 cm',
  0.75: '0,75 cm',
  1.0: '1 cm',
  1.5: '1,5 cm',
};

class Reglages extends ChangeNotifier {
  Reglages._();
  static final Reglages instance = Reglages._();

  ThemeMode theme = ThemeMode.system;

  /// Couleur du fond autour de la page (null = couleur du thème).
  int? couleurFond;

  /// Couleur de la page d'écriture (null = couleur du thème).
  int? couleurPage;

  String policeTexte = 'serif';

  /// Largeur maximale de la page d'écriture à l'écran, en pixels logiques.
  double largeurColonne = 1000;

  /// Défilement « machine à écrire » : la ligne en cours reste au milieu de l'écran.
  bool machineAEcrire = false;

  /// Vitesse de la lecture à voix haute (1 = normale).
  double vitesseLecture = 1.0;

  /// Voix de lecture sur ordinateur Linux : « piper » ou « kokoro ».
  String voixLecture = 'piper';
  double tailleTexte = 18;
  double interligne = 1.6;

  /// Mode concentration (plein écran, sans panneaux).
  double tailleConcentration = 20;
  double interligneConcentration = 1.7;


  /// Structure du manuscrit par défaut ; chaque roman peut en choisir une autre.
  Niveaux niveaux = [];

  /// Structures proposées (les deux de base, et celles que l'auteur a créées).
  List<Niveaux> structures = [for (final s in structuresParDefaut) [...s]];


  /// Nom d'auteur repris dans les exports (page de titre, métadonnées).
  String auteur = '';

  /// Coordonnées de l'auteur (page de titre du manuscrit pour éditeur).
  String contactAuteur = '';

  /// Export en « manuscrit pour éditeur » (A4, double interligne, page de garde avec les signes).
  bool exportEditeur = false;

  /// Dernier format d'export choisi.
  String formatExport = 'pdf';


  // ----- Typographie d'impression (aperçu du livre et exports), distincte de celle de l'écran.
  // Celle de l'application sert aux nouveaux romans ; le roman ouvert a la sienne,
  // rangée dans son dossier (synchronisée avec lui). Les lectures et écritures
  // ci-dessous portent sur celle du roman ouvert s'il y en a un.

  final Impression impressionApp = Impression();
  Impression? impressionRoman;
  String? _racineRoman;

  /// Dossier du roman ouvert (null à l'accueil).
  String? get racineRoman => _racineRoman;
  String? _impressionEcrite;

  /// Réglages d'impression en vigueur : ceux du roman ouvert, sinon ceux de l'application.
  Impression get impression => impressionRoman ?? impressionApp;

  double get tailleApercu => impression.tailleApercu;
  set tailleApercu(double v) => impression.tailleApercu = v;
  double get interligneApercu => impression.interligneApercu;
  set interligneApercu(double v) => impression.interligneApercu = v;
  String get alignementImprime => impression.alignementImprime;
  set alignementImprime(String v) => impression.alignementImprime = v;
  double get alinea => impression.alinea;
  set alinea(double v) => impression.alinea = v;
  String get formatCible => impression.formatCible;
  set formatCible(String v) => impression.formatCible = v;
  bool get exportBellePage => impression.exportBellePage;
  set exportBellePage(bool v) => impression.exportBellePage = v;
  String get exportSommaire => impression.exportSommaire;
  set exportSommaire(String v) => impression.exportSommaire = v;
  String get exportNotes => impression.exportNotes;
  set exportNotes(String v) => impression.exportNotes = v;
  String get policeLivre => impression.policeLivre;
  set policeLivre(String v) => impression.policeLivre = v;
  double get margeLivre => impression.margeLivre;
  set margeLivre(double v) => impression.margeLivre = v;
  bool get cesure => impression.cesure;
  set cesure(bool v) => impression.cesure = v;
  bool get lettrine => impression.lettrine;
  set lettrine(bool v) => impression.lettrine = v;
  String get titresChapitre => impression.titresChapitre;
  set titresChapitre(String v) => impression.titresChapitre = v;

  /// Marge effective du livre, en cm.
  double get margeEffective => impression.margeEffective;

  /// Fichier des réglages d'impression d'un roman.
  static String fichierImpression(String racine) => '$racine${Platform.pathSeparator}$nomFichierImpression';

  /// Ouvre un roman : lit ses réglages d'impression, ou lui donne une copie de ceux
  /// de l'application s'il n'en a pas encore (romans d'avant 0.28).
  Future<void> ouvrirRoman(String racine) async {
    if (racine != _racineRoman) _impressionEcrite = null;
    _racineRoman = racine;
    final f = File(fichierImpression(racine));
    Impression? lue;
    try {
      if (await f.exists()) {
        final texte = await f.readAsString();
        lue = Impression()..lire(jsonDecode(texte) as Map<String, dynamic>);
        _impressionEcrite = texte;
      }
    } catch (_) {}
    impressionRoman = lue ?? impressionApp.copie();
    if (lue == null) await _enregistrerImpressionRoman();
    notifyListeners();
  }

  /// Retour à la liste des romans : les réglages de l'application reprennent la main.
  void fermerRoman([String? racine]) {
    if (racine != null && racine != _racineRoman) return;
    _racineRoman = null;
    impressionRoman = null;
    _impressionEcrite = null;
    notifyListeners();
  }

  /// Remplace les réglages d'impression du roman ouvert par ceux de l'application.
  Future<void> reprendreImpressionApp() async {
    if (impressionRoman == null) return;
    impressionRoman = impressionApp.copie();
    notifyListeners();
    await _enregistrerImpressionRoman();
  }

  /// Modifie les réglages d'impression de l'application (et non ceux du roman ouvert).
  Future<void> modifierImpressionApp(void Function(Impression i) changement) => modifier((_) => changement(impressionApp));

  Future<void> _enregistrerImpressionRoman() async {
    final racine = _racineRoman;
    final i = impressionRoman;
    if (racine == null || i == null) return;
    final texte = const JsonEncoder.withIndent('  ').convert(i.versJson());
    // Inchangé : pas de réécriture (rien à synchroniser).
    if (texte == _impressionEcrite) return;
    try {
      final f = File(fichierImpression(racine));
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(texte, flush: true);
      await tmp.rename(f.path);
      _impressionEcrite = texte;
    } catch (_) {}
  }

  // ----- Assistant IA (local)

  /// Modèle choisi (voir FichierModele.versJson), null = aucun.
  Map<String, dynamic>? iaModele;

  /// Modèles téléchargés.
  List<Map<String, dynamic>> iaInstalles = [];

  /// Mémoire de lecture (contexte), en jetons.
  int iaContexte = 4096;

  /// Reformulation : style, ton, format ; développement : longueur.
  String iaStyle = 'litteraire';
  String iaTon = 'neutre';
  String iaFormat = 'identique';
  String iaLongueur = 'similaire';

  /// Donner des extraits du manuscrit en exemple pour imiter le style de l'auteur.
  bool iaImiterStyle = false;

  /// Longueur maximale d'un résumé de chapitre, en mots.
  int iaResumeMots = 70;

  /// Nombre de moments clés par chapitre.
  int iaMomentsCles = 3;

  /// Où tourne l'assistant : « local » (sur l'appareil) ou « en_ligne ».
  String iaSource = 'local';

  /// Service en ligne choisi (voir lib/ia/en_ligne.dart).
  String iaFournisseur = 'mistral';

  /// Par service : adresse remplaçant celle par défaut, et modèle choisi.
  Map<String, String> iaUrlEnLigne = {};
  Map<String, String> iaModelesEnLigne = {};
  int iaContexteEnLigne = 32000;

  bool get iaEnLigne => iaSource == 'en_ligne';

  /// Agrandissement de l'interface (menus, boutons) : 1 = normal.
  double tailleInterface = 1;

  /// Dossier des romans choisi par l'utilisateur (null = dossier par défaut).
  String? dossierRomans;

  /// Romans rangés hors du dossier des romans (ouverts ou déplacés ailleurs).
  List<String> romansAilleurs = [];

  /// Vue Plan : colonnes affichées dans le tableau des scènes.
  List<String> colonnesPlan = ['chapitre', 'scene', 'statut', 'pov', 'jour', 'mots', 'but'];

  /// Caractères spéciaux insérés dernièrement (les plus récents d'abord).
  List<String> caracteresRecents = [];

  /// Parts de la hauteur du panneau de gauche : Manuscrit, Univers, fonctions (somme 1).
  List<double> panneauParts = [0.45, 0.25, 0.30];

  /// Taille de la fenêtre (ordinateur), en pixels logiques ; null tant qu'elle n'a pas été retenue.
  double? fenetreLargeur;
  double? fenetreHauteur;

  /// Analyse du style : tics personnels, distance des répétitions (en mots),
  /// longueur d'une phrase très longue, répliques de suite sans incise.
  List<String> ticsPerso = [];
  int distanceRepetitions = 50;
  int phraseLongue = 40;
  int repliquesSansIncise = 6;

  /// Conserver chaque analyse dans l'historique du roman (datée).
  bool conserverAnalyses = true;

  /// Vrai tant que l'écran de premier lancement (emplacement des romans, cloud)
  /// n'a pas été validé.
  bool premierLancement = true;

  /// Interface : 'auto' (compacte sur téléphone, complète ailleurs), 'compacte' ou 'complete'.
  String interface = 'auto';

  bool sauvegardeAuto = true;

  /// Synchroniser aussi en revenant à l'accueil et après une action sur un roman
  /// (renommer, restaurer…). Sinon : seulement au lancement, en quittant et au bouton.
  bool synchroAuto = false;
  int intervalleSauvegarde = 0;

  /// Souligne les mots inconnus du dictionnaire.
  bool correcteur = true;

  /// Correcteur de grammaire (Grammalecte).
  bool grammaire = true;

  /// Typographie fine, règle par règle (voir [reglesTypographie]) : signalée par Grammalecte,
  /// et corrigée automatiquement pendant la frappe et la dictée.
  final Map<String, bool> typoVerifier = {
    for (final r in reglesTypographie.keys)
      if (!reglesSansGrammalecte.contains(r)) r: true,
  };
  final Map<String, bool> typoCorriger = {for (final r in reglesTypographie.keys) r: true};

  /// Au moins une règle de typographie fine est vérifiée par Grammalecte.
  bool get typographieVerifiee => typoVerifier.values.any((v) => v);

  /// Moteur de dictée sur Android : « systeme » (reconnaissance d'Android) ou « whisper » (hors ligne).
  /// Sur ordinateur, seule la dictée Whisper existe.
  String moteurDictee = 'systeme';

  /// Modèle Whisper utilisé pour la dictée hors ligne (« small » ou « base »).
  String modeleWhisper = 'small';

  /// Vue Univers : ce que montrent les cartes des fiches.
  bool carteNom = true;
  bool carteType = true;
  bool carteImage = true;
  bool carteRole = true;
  bool carteRelations = true;
  bool carteScenes = true;

  /// Taille des cartes de l'Univers (largeur en points).
  double tailleCartes = 200;

  /// Affiche la description et les objectifs du chapitre au-dessus du texte.
  bool donneesChapitreVisibles = true;

  /// Recherche choisie dans la barre de recherche de l'éditeur : dans tout le manuscrit
  /// (true) ou dans la scène ouverte. Ctrl+F, Ctrl+H et le bouton 🔍 ouvrent celle-ci.
  bool rechercheManuscrit = false;

  File? _fichier;

  Duration get delaiSauvegarde =>
      intervalleSauvegarde <= 0 ? const Duration(seconds: 1) : Duration(seconds: intervalleSauvegarde);

  Future<void> charger() async {
    try {
      final f = await _fichierReglages();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      theme = ThemeMode.values.firstWhere((t) => t.name == j['theme'], orElse: () => ThemeMode.system);
      couleurFond = j['couleurFond'] as int?;
      couleurPage = j['couleurPage'] as int?;
      policeTexte = (j['policeTexte'] as String?) ?? policeTexte;
      largeurColonne = (j['largeurColonne'] as num?)?.toDouble() ?? largeurColonne;
      machineAEcrire = j['machineAEcrire'] == true;
      vitesseLecture = ((j['vitesseLecture'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0);
      voixLecture = j['voixLecture'] as String? ?? 'piper';
      tailleTexte = (j['tailleTexte'] as num?)?.toDouble() ?? tailleTexte;
      interligne = (j['interligne'] as num?)?.toDouble() ?? interligne;
      tailleInterface = (j['tailleInterface'] as num?)?.toDouble() ?? tailleInterface;
      dossierRomans = j['dossierRomans'] as String?;
      romansAilleurs = ((j['romansAilleurs'] as List?) ?? const []).map((e) => '$e').toList();
      if (j['colonnesPlan'] case final List l) colonnesPlan = l.map((e) => '$e').toList();
      if (j['caracteresRecents'] case final List l) caracteresRecents = l.map((e) => '$e').toList();
      if (j['panneauParts'] case final List l when l.length == 3 && l.every((e) => e is num && e > 0)) {
        panneauParts = l.map((e) => (e as num).toDouble()).toList();
      }
      fenetreLargeur = (j['fenetreLargeur'] as num?)?.toDouble();
      fenetreHauteur = (j['fenetreHauteur'] as num?)?.toDouble();
      ticsPerso = ((j['ticsPerso'] as List?) ?? const []).map((e) => '$e').toList();
      distanceRepetitions = (j['distanceRepetitions'] as int?) ?? distanceRepetitions;
      phraseLongue = (j['phraseLongue'] as int?) ?? phraseLongue;
      repliquesSansIncise = (j['repliquesSansIncise'] as int?) ?? repliquesSansIncise;
      conserverAnalyses = (j['conserverAnalyses'] as bool?) ?? conserverAnalyses;
      premierLancement = j['premierLancementFait'] != true;
      interface = (j['interface'] as String?) ?? interface;
      sauvegardeAuto = (j['sauvegardeAuto'] as bool?) ?? sauvegardeAuto;
      synchroAuto = (j['synchroAuto'] as bool?) ?? synchroAuto;
      intervalleSauvegarde = (j['intervalleSauvegarde'] as int?) ?? intervalleSauvegarde;
      donneesChapitreVisibles = (j['donneesChapitreVisibles'] as bool?) ?? donneesChapitreVisibles;
      rechercheManuscrit = j['rechercheManuscrit'] == true;
      correcteur = (j['correcteur'] as bool?) ?? correcteur;
      grammaire = (j['grammaire'] as bool?) ?? grammaire;
      for (final (cle, table) in [('typoVerifier', typoVerifier), ('typoCorriger', typoCorriger)]) {
        final m = j[cle];
        if (m is Map) {
          for (final r in table.keys.toList()) {
            if (m[r] is bool) table[r] = m[r] as bool;
          }
        }
      }
      moteurDictee = (j['moteurDictee'] as String?) ?? moteurDictee;
      tailleConcentration = (j['tailleConcentration'] as num?)?.toDouble() ?? tailleConcentration;
      interligneConcentration = (j['interligneConcentration'] as num?)?.toDouble() ?? interligneConcentration;
      if (j['niveaux'] is List) {
        niveaux = [for (final n in j['niveaux'] as List) '$n'];
      } else if (j['decoupage'] == 'livres') {
        niveaux = ['Livre'];
      }
      if (j['structures'] is List) {
        structures = [
          for (final s in j['structures'] as List)
            if (s is List) [for (final n in s) '$n'],
        ];
      }
      // Structure « Chapitre » seul (0.18.1) : proposée une fois aux réglages plus anciens.
      if (j['structureChapitreSeul'] != true && !structures.any((s) => memesNiveaux(s, const [marqueSansScene]))) {
        structures.add([marqueSansScene]);
      }
      if (!structures.any((s) => memesNiveaux(s, niveaux))) structures.add([...niveaux]);
      auteur = (j['auteur'] as String?) ?? auteur;
      contactAuteur = (j['contactAuteur'] as String?) ?? contactAuteur;
      exportEditeur = (j['exportEditeur'] as bool?) ?? exportEditeur;
      formatExport = (j['formatExport'] as String?) ?? formatExport;
      // Avant la séparation écran / impression, le livre prenait la police de l'éditeur.
      impressionApp.lire({if (j['policeTexte'] != null) 'policeLivre': j['policeTexte'], ...j});
      iaModele = (j['iaModele'] as Map?)?.cast<String, dynamic>();
      iaInstalles = [for (final m in (j['iaInstalles'] as List? ?? const [])) (m as Map).cast<String, dynamic>()];
      iaContexte = (j['iaContexte'] as int?) ?? iaContexte;
      iaStyle = (j['iaStyle'] as String?) ?? iaStyle;
      iaTon = (j['iaTon'] as String?) ?? iaTon;
      // Avant 0.27 : le format mêlait forme et longueur (court/long), la longueur ne
      // valait que pour le développement (court/moyen/long).
      final ancienFormat = (j['iaFormat'] as String?) ?? iaFormat;
      iaFormat = ancienFormat == 'court' || ancienFormat == 'long' ? 'identique' : ancienFormat;
      iaLongueur = switch ((j['iaLongueur'] as String?) ?? iaLongueur) {
        'court' => 'plus15',
        'moyen' => 'plus2',
        'long' => 'plus3',
        final v => v,
      };
      iaImiterStyle = (j['iaImiterStyle'] as bool?) ?? iaImiterStyle;
      iaResumeMots = (j['iaResumeMots'] as int?) ?? iaResumeMots;
      iaMomentsCles = (j['iaMomentsCles'] as int?) ?? iaMomentsCles;
      iaSource = (j['iaSource'] as String?) ?? iaSource;
      iaFournisseur = (j['iaFournisseur'] as String?) ?? iaFournisseur;
      iaUrlEnLigne = ((j['iaUrlEnLigne'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
      iaModelesEnLigne = ((j['iaModelesEnLigne'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
      iaContexteEnLigne = (j['iaContexteEnLigne'] as int?) ?? iaContexteEnLigne;
      carteNom = (j['carteNom'] as bool?) ?? carteNom;
      carteType = (j['carteType'] as bool?) ?? carteType;
      carteImage = (j['carteImage'] as bool?) ?? carteImage;
      carteRole = (j['carteRole'] as bool?) ?? carteRole;
      carteRelations = (j['carteRelations'] as bool?) ?? carteRelations;
      carteScenes = (j['carteScenes'] as bool?) ?? carteScenes;
      tailleCartes = (j['tailleCartes'] as num?)?.toDouble() ?? tailleCartes;
      modeleWhisper = (j['modeleWhisper'] as String?) ?? modeleWhisper;
    } catch (_) {
      // Fichier abîmé : on garde les valeurs par défaut.
    }
  }

  Map<String, dynamic> versJson() => {
        'theme': theme.name,
        'couleurFond': couleurFond,
        'couleurPage': couleurPage,
        'policeTexte': policeTexte,
        'largeurColonne': largeurColonne,
        'machineAEcrire': machineAEcrire,
        'vitesseLecture': vitesseLecture,
        'voixLecture': voixLecture,
        'tailleTexte': tailleTexte,
        'interligne': interligne,
        'tailleInterface': tailleInterface,
        'dossierRomans': dossierRomans,
        'romansAilleurs': romansAilleurs,
        'colonnesPlan': colonnesPlan,
        'caracteresRecents': caracteresRecents,
        'panneauParts': panneauParts,
        if (fenetreLargeur != null) 'fenetreLargeur': fenetreLargeur,
        if (fenetreHauteur != null) 'fenetreHauteur': fenetreHauteur,
        'ticsPerso': ticsPerso,
        'distanceRepetitions': distanceRepetitions,
        'phraseLongue': phraseLongue,
        'repliquesSansIncise': repliquesSansIncise,
        'conserverAnalyses': conserverAnalyses,
        'premierLancementFait': !premierLancement,
        'interface': interface,
        'sauvegardeAuto': sauvegardeAuto,
        'synchroAuto': synchroAuto,
        'intervalleSauvegarde': intervalleSauvegarde,
        'donneesChapitreVisibles': donneesChapitreVisibles,
        'rechercheManuscrit': rechercheManuscrit,
        'correcteur': correcteur,
        'grammaire': grammaire,
        'typoVerifier': typoVerifier,
        'typoCorriger': typoCorriger,
        'moteurDictee': moteurDictee,
        'modeleWhisper': modeleWhisper,
        'tailleConcentration': tailleConcentration,
        'interligneConcentration': interligneConcentration,
        'niveaux': niveaux,
        'structures': structures,
        'structureChapitreSeul': true,
        'auteur': auteur,
        'contactAuteur': contactAuteur,
        'exportEditeur': exportEditeur,
        'formatExport': formatExport,
        ...impressionApp.versJson(),
        'iaModele': iaModele,
        'iaInstalles': iaInstalles,
        'iaContexte': iaContexte,
        'iaStyle': iaStyle,
        'iaTon': iaTon,
        'iaFormat': iaFormat,
        'iaLongueur': iaLongueur,
        'iaImiterStyle': iaImiterStyle,
        'iaResumeMots': iaResumeMots,
        'iaMomentsCles': iaMomentsCles,
        'iaSource': iaSource,
        'iaFournisseur': iaFournisseur,
        'iaUrlEnLigne': iaUrlEnLigne,
        'iaModelesEnLigne': iaModelesEnLigne,
        'iaContexteEnLigne': iaContexteEnLigne,
        'carteNom': carteNom,
        'carteType': carteType,
        'carteImage': carteImage,
        'carteRole': carteRole,
        'carteRelations': carteRelations,
        'carteScenes': carteScenes,
        'tailleCartes': tailleCartes,
      };

  /// Applique une modification, prévient l'interface et enregistre.
  Future<void> modifier(void Function(Reglages r) changement) async {
    changement(this);
    notifyListeners();
    await _enregistrerImpressionRoman();
    try {
      final f = await _fichierReglages();
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(versJson()), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  /// Dossier des réglages de cet appareil (non synchronisé).
  Future<Directory> dossierReglages() async => (await _fichierReglages()).parent;

  Future<File> _fichierReglages() async {
    if (_fichier != null) return _fichier!;
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
      base = '$maison${Platform.pathSeparator}.config${Platform.pathSeparator}atelier-roman';
    }
    return _fichier = File('$base${Platform.pathSeparator}reglages.json');
  }
}


/// Nom du fichier des réglages d'impression, dans le dossier de chaque roman.
const nomFichierImpression = 'reglages-impression.json';

/// Réglages d'impression : aperçu du livre et exports.
class Impression {
  /// Corps du texte (points) et interligne.
  double tailleApercu = 10;
  double interligneApercu = 1.4;

  /// Alignement du texte imprimé : « editeur » (fidèle à l'éditeur), « justifie » ou « gauche ».
  String alignementImprime = 'justifie';

  /// Alinéa de première ligne des paragraphes, en centimètres (0 = aucun).
  double alinea = 0.5;

  /// Format du livre visé (voir formatsLivre).
  String formatCible = 'poche';

  /// Chapitres sur une page impaire (« belle page »).
  bool exportBellePage = false;

  /// Sommaire 'aucun', 'debut' ou 'fin'.
  String exportSommaire = 'aucun';

  /// Notes en 'bas' de page, en fin de 'chapitre' ou en fin de 'livre'.
  String exportNotes = 'bas';

  /// Police du livre imprimé.
  String policeLivre = 'serif';

  /// Marges du livre en cm (0 : celles du format choisi).
  double margeLivre = 0;

  /// Césure (coupure des mots en fin de ligne) : Word, LibreOffice et ePub.
  bool cesure = true;

  /// Lettrine au début de chaque chapitre.
  bool lettrine = false;

  /// Titres de chapitre : 'numero_titre' (« Chapitre 1 » puis le titre), 'titre' ou 'numero'.
  String titresChapitre = 'numero_titre';

  /// Marge effective du livre, en cm.
  double get margeEffective => margeLivre > 0 ? margeLivre : (formatsLivre[formatCible] ?? formatsLivre.values.first).marge;

  void lire(Map<String, dynamic> j) {
    tailleApercu = (j['tailleApercu'] as num?)?.toDouble() ?? tailleApercu;
    interligneApercu = (j['interligneApercu'] as num?)?.toDouble() ?? interligneApercu;
    alignementImprime = (j['alignementImprime'] as String?) ?? alignementImprime;
    alinea = (j['alinea'] as num?)?.toDouble() ?? alinea;
    formatCible = (j['formatCible'] as String?) ?? formatCible;
    exportBellePage = (j['exportBellePage'] as bool?) ?? exportBellePage;
    exportSommaire = (j['exportSommaire'] as String?) ?? exportSommaire;
    exportNotes = (j['exportNotes'] as String?) ?? exportNotes;
    policeLivre = (j['policeLivre'] as String?) ?? policeLivre;
    margeLivre = (j['margeLivre'] as num?)?.toDouble() ?? margeLivre;
    cesure = (j['cesure'] as bool?) ?? cesure;
    lettrine = (j['lettrine'] as bool?) ?? lettrine;
    titresChapitre = (j['titresChapitre'] as String?) ?? titresChapitre;
  }

  Map<String, dynamic> versJson() => {
        'tailleApercu': tailleApercu,
        'interligneApercu': interligneApercu,
        'alignementImprime': alignementImprime,
        'alinea': alinea,
        'formatCible': formatCible,
        'exportBellePage': exportBellePage,
        'exportSommaire': exportSommaire,
        'exportNotes': exportNotes,
        'policeLivre': policeLivre,
        'margeLivre': margeLivre,
        'cesure': cesure,
        'lettrine': lettrine,
        'titresChapitre': titresChapitre,
      };

  Impression copie() => Impression()..lire(versJson());
}
