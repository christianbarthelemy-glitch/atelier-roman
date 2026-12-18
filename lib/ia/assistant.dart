// Assistant d'écriture : l'IA locale au service du manuscrit (reformuler,
// corriger, développer, résumer, moments clés, cohérence, lecture d'image).
// Par défaut tout se passe sur l'appareil ; si l'utilisateur le choisit, un
// service en ligne (lib/ia/en_ligne.dart) remplace le modèle local.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../reglages.dart';
import '../src/rust/api/ia.dart';
import '../src/rust/api/projet.dart';
import 'en_ligne.dart';
import 'modeles.dart';

const stylesIa = <String, String>{
  'litteraire': 'Littéraire',
  'simple': 'Simple et direct',
  'soutenu': 'Soutenu',
  'poetique': 'Poétique',
  'familier': 'Familier, oral',
};

const tonsIa = <String, String>{
  'neutre': 'Neutre',
  'dramatique': 'Dramatique',
  'tendu': 'Tendu, suspense',
  'melancolique': 'Mélancolique',
  'chaleureux': 'Chaleureux',
  'humoristique': 'Humoristique',
};

/// Forme du texte produit.
const formatsIa = <String, String>{
  'identique': 'Inchangée',
  'dialogue': 'En dialogue',
  'narration': 'En narration',
};

/// Longueur du texte produit, par rapport au passage d'origine (pour une
/// description d'image : par rapport à une description moyenne de 130 mots).
const longueursIa = <String, String>{
  'moins3': '3× moins long',
  'moins2': '2× moins long',
  'moins15': '1,5× moins long',
  'similaire': 'Similaire',
  'plus15': '1,5× plus long',
  'plus2': '2× plus long',
  'plus3': '3× plus long',
};

const _rapports = <String, double>{
  'moins3': 1 / 3,
  'moins2': 1 / 2,
  'moins15': 2 / 3,
  'similaire': 1,
  'plus15': 1.5,
  'plus2': 2,
  'plus3': 3,
};

int _mots(String texte) => RegExp(r"[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*", unicode: true).allMatches(texte).length;

/// Les cinq réglages de rédaction (style, ton, format, longueur, imiter mon
/// style), proposés avant chaque reformulation, développement ou description
/// d'image. Les valeurs par défaut viennent des réglages de l'assistant.
class OptionsIa {
  OptionsIa({required this.style, required this.ton, required this.format, required this.longueur, required this.imiter});

  factory OptionsIa.depuisReglages() {
    final r = Reglages.instance;
    return OptionsIa(style: r.iaStyle, ton: r.iaTon, format: r.iaFormat, longueur: r.iaLongueur, imiter: r.iaImiterStyle);
  }

  String style;
  String ton;
  String format;
  String longueur;
  bool imiter;

  OptionsIa copie() => OptionsIa(style: style, ton: ton, format: format, longueur: longueur, imiter: imiter);

  /// En fait les réglages par défaut des prochaines demandes.
  void memoriser() => Reglages.instance.modifier((r) {
        r.iaStyle = style;
        r.iaTon = ton;
        r.iaFormat = format;
        r.iaLongueur = longueur;
        r.iaImiterStyle = imiter;
      });

  /// Longueur voulue divisée par celle du passage d'origine.
  double get rapport => _rapports[longueur] ?? 1;

  String get _style => stylesIa[style]?.toLowerCase() ?? 'littéraire';
  String get _ton => tonsIa[ton]?.toLowerCase() ?? 'neutre';
}

/// Estimation grossière du nombre de jetons d'un texte français.
int jetonsEstimes(String texte) => (texte.length / 3.4).ceil();

class AssistantIa extends ChangeNotifier {
  AssistantIa._();
  static final AssistantIa instance = AssistantIa._();

  InfosModele? _charge;
  String? _cheminCharge;
  int _contexteCharge = 0;
  bool chargement = false;
  bool generation = false;

  InfosModele? get modele => _charge;

  /// Modèle choisi dans les réglages (null = aucun).
  FichierModele? get choisi {
    final j = Reglages.instance.iaModele;
    return j == null ? null : FichierModele.depuisJson(j);
  }

  bool get enLigne => Reglages.instance.iaEnLigne;

  /// Mémoire de lecture utilisée (en jetons).
  int get contexte => enLigne ? Reglages.instance.iaContexteEnLigne : Reglages.instance.iaContexte;

  /// Nom du modèle utilisé, pour l'affichage.
  String? get nomModele => enLigne ? '${IaEnLigne.instance.modele} (${IaEnLigne.instance.fournisseur.nom})' : choisi?.titre;

  /// Vrai si un modèle est choisi et présent sur l'appareil (ou si le service en ligne est configuré).
  Future<bool> pret() async {
    if (enLigne) return IaEnLigne.instance.pret();
    final m = choisi;
    if (m == null) return false;
    return File(m.chemin(await dossierModelesIa())).exists();
  }

  /// Charge le modèle choisi si ce n'est pas déjà fait (ou si la mémoire de lecture a changé).
  Future<InfosModele> preparer() async {
    if (enLigne) {
      final e = IaEnLigne.instance;
      if (!await e.pret()) {
        throw IaException("Le service en ligne n'est pas configuré (clé d'accès ou modèle manquant) : ouvrez Réglages → Assistant IA.");
      }
      return InfosModele(
        nom: e.modele,
        architecture: e.fournisseur.nom,
        contexteEntrainement: this.contexte,
        contexte: this.contexte,
        vision: true,
      );
    }
    final m = choisi;
    if (m == null) throw const IaException("Aucun modèle choisi : ouvrez Réglages → Assistant IA pour en installer un.");
    final racine = await dossierModelesIa();
    final chemin = m.chemin(racine);
    if (!await File(chemin).exists()) {
      throw const IaException("Le modèle choisi n'est pas encore téléchargé : ouvrez Réglages → Assistant IA.");
    }
    final contexte = Reglages.instance.iaContexte;
    if (_charge != null && _cheminCharge == chemin && _contexteCharge == contexte) return _charge!;
    // Le moteur (llama.cpp) arrête tout le programme sur certaines erreurs : une trace
    // est laissée avant de charger ou de générer ; si elle est encore là au lancement
    // suivant, le modèle a fait fermer Graphiarium, et on ne recommence pas sans le dire.
    final trace = await traceIa();
    if (trace != null && trace.chemin == chemin) {
      throw IaException("La dernière fois, Graphiarium s'est fermé pendant que ce modèle ${trace.etape}. "
          "Le moteur de cette version ne sait sans doute pas l'exécuter (famille trop récente, fichier incomplet ou mémoire "
          "insuffisante). Choisissez un autre modèle dans Réglages → Assistant IA ; « Utiliser » sur ce modèle permet de réessayer.");
    }
    var projection = m.cheminProjection(racine);
    if (projection != null && !await File(projection).exists()) projection = null;
    final verif = await verifierFichiers(chemin, projection);
    if (verif.erreur != null) throw IaException(verif.erreur!);
    if (verif.projection != null) projection = null; // lecture des images indisponible, le texte reste possible
    chargement = true;
    notifyListeners();
    try {
      await poserTraceIa(chemin, 'se chargeait');
      _charge = await chargerModeleIa(
        modele: chemin,
        projection: projection,
        contexte: contexte,
      );
      await effacerTraceIa();
      _cheminCharge = chemin;
      _contexteCharge = contexte;
      return _charge!;
    } catch (e) {
      throw IaException('$e');
    } finally {
      chargement = false;
      notifyListeners();
    }
  }

  /// Libère la mémoire occupée par le modèle.
  void liberer() {
    if (_charge == null) return;
    _charge = null;
    _cheminCharge = null;
    dechargerModeleIa();
    notifyListeners();
  }

  /// Envoie une conversation au modèle ; le texte arrive par morceaux.
  Stream<String> generer(List<MessageIa> messages, {String? image, int maxJetons = 1024, double temperature = 0.7}) async* {
    await preparer();
    generation = true;
    notifyListeners();
    try {
      if (enLigne) {
        try {
          yield* IaEnLigne.instance.generer(messages, image: image, maxJetons: maxJetons, temperature: temperature);
        } on IaEnLigneException catch (e) {
          throw IaException(e.message);
        }
        return;
      }
      final chemin = _cheminCharge;
      if (chemin != null) await poserTraceIa(chemin, 'rédigeait une réponse');
      await for (final f in genererIa(messages: messages, image: image, maxJetons: maxJetons, temperature: temperature)) {
        if (f.erreur != null) throw IaException(f.erreur!);
        if (f.fini) break;
        if (f.texte.isNotEmpty) yield f.texte;
      }
    } finally {
      if (!enLigne) await effacerTraceIa();
      generation = false;
      notifyListeners();
    }
  }

  /// Tout le texte d'une génération.
  Future<String> completer(List<MessageIa> messages, {String? image, int maxJetons = 1024, double temperature = 0.7}) async {
    final sb = StringBuffer();
    await for (final t in generer(messages, image: image, maxJetons: maxJetons, temperature: temperature)) {
      sb.write(t);
    }
    return sb.toString().trim();
  }

  void arreter() => enLigne ? IaEnLigne.instance.arreter() : annulerIa();

  /// Jetons disponibles pour le texte à traiter, une fois la consigne et la réponse comptées.
  int placePourTexte({int reponse = 1024}) => contexte - reponse - 600;
}

/// Trace laissée pendant le chargement ou la génération (voir [AssistantIa.preparer]).
Future<File> _fichierTrace() async => File('${(await getApplicationSupportDirectory()).path}/ia-en-cours.json');

Future<void> poserTraceIa(String chemin, String etape) async {
  try {
    await (await _fichierTrace()).writeAsString(jsonEncode({'chemin': chemin, 'etape': etape, 'pid': pid}), flush: true);
  } catch (_) {}
}

Future<void> effacerTraceIa() async {
  try {
    final f = await _fichierTrace();
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

/// Trace d'un lancement précédent (le programme s'est fermé pendant le travail du modèle).
Future<({String chemin, String etape})?> traceIa() async {
  try {
    final f = await _fichierTrace();
    if (!await f.exists()) return null;
    final j = jsonDecode(await f.readAsString()) as Map;
    if (j['pid'] == pid) return null; // ce lancement-ci
    return (chemin: '${j['chemin']}', etape: '${j['etape'] ?? 'travaillait'}');
  } catch (_) {
    return null;
  }
}

class IaException implements Exception {
  const IaException(this.message);
  final String message;
  @override
  String toString() => message;
}

// ------------------------------------------------------------------ consignes

const _systeme = "Tu es un assistant d'écriture pour un romancier francophone. Tu réponds toujours en français, "
    "sans commentaire ni introduction : seulement le texte demandé. Tu respectes les noms propres, "
    "la typographie française (guillemets « », tirets de dialogue) et le temps du récit.";

MessageIa _sys(String t) => MessageIa(role: 'system', contenu: t);
MessageIa _user(String t) => MessageIa(role: 'user', contenu: t);

String _exemplesStyle(String? extraits) => extraits == null || extraits.trim().isEmpty
    ? ''
    : "\n\nVoici des extraits du manuscrit de l'auteur. Imite fidèlement sa voix, son vocabulaire, "
        "la longueur de ses phrases et son rythme :\n<<<\n${extraits.trim()}\n>>>";

/// Consigne de longueur pour un passage de [mots] mots.
String _longueurVoulue(double rapport, int mots) {
  final cible = (mots * rapport).round().clamp(5, 1 << 20);
  if (rapport == 1) return 'Garde à peu près la même longueur (environ $mots mots).';
  final fois = switch (rapport) {
    < 0.4 => 'trois fois',
    < 0.6 => 'deux fois',
    < 1 => 'une fois et demie',
    < 1.6 => 'une fois et demie',
    < 2.5 => 'deux fois',
    _ => 'trois fois',
  };
  return 'Le résultat doit être environ $fois ${rapport < 1 ? 'plus court' : 'plus long'} que l\'original : '
      'environ $cible mots (l\'original en compte $mots).';
}

List<MessageIa> consigneReformuler(String texte, {OptionsIa? options, String? extraits}) {
  final o = options ?? OptionsIa.depuisReglages();
  return [
    _sys(_systeme + _exemplesStyle(extraits)),
    _user('Reformule ce passage dans un style ${o._style}, sur un ton ${o._ton}.${_formeDe(o.format)} '
        '${_longueurVoulue(o.rapport, _mots(texte))} '
        'Garde le sens, les personnages et les événements.\n\nPassage :\n<<<\n$texte\n>>>'),
  ];
}

List<MessageIa> consigneSynonymes(String expression, String phrase) => [
      _sys(_systeme),
      _user('Propose 10 synonymes ou expressions équivalentes de « $expression », qui conviennent dans cette phrase '
          'et qui sont accordés comme dans la phrase (genre, nombre, temps). Du plus courant au plus littéraire. '
          'Réponds avec un synonyme par ligne, sans numéro, sans tiret, sans explication.\n\n'
          'Phrase :\n<<<\n$phrase\n>>>'),
    ];

/// Lignes d'une réponse de synonymes, nettoyées (puces, numéros, guillemets, doublons).
List<String> lireSynonymes(String reponse, String expression) {
  final vus = <String>{expression.toLowerCase()};
  final sortie = <String>[];
  for (var l in reponse.split(RegExp(r'[\n;]'))) {
    l = l
        .replaceFirst(RegExp(r'^\s*(?:[-*•–—]|\d+[.)])\s*'), '')
        .replaceAll(RegExp(r'^[«"“\s]+|[»"”.\s]+$'), '')
        .replaceFirst(RegExp(r'\s*[(:—–].*$'), '')
        .trim();
    if (l.isEmpty || l.length > 60 || l.startsWith('<<<') || l.startsWith('>>>')) continue;
    if (vus.add(l.toLowerCase())) sortie.add(l);
  }
  return sortie;
}

List<MessageIa> consigneCorriger(String texte) => [
      _sys(_systeme),
      _user("Corrige l'orthographe, la grammaire, la conjugaison et la ponctuation de ce passage. "
          'Ne change ni le style, ni le vocabulaire, ni le sens : seulement les fautes. '
          'Rends le passage corrigé en entier.\n\nPassage :\n<<<\n$texte\n>>>'),
    ];

/// Consigne de forme tirée du format choisi.
String _formeDe(String format) => switch (format) {
      'dialogue' => ' Écris-le sous forme de scène dialoguée, avec des tirets de dialogue.',
      'narration' => ' Écris-le en narration, sans dialogue (les paroles au style indirect).',
      _ => '',
    };

List<MessageIa> consigneDevelopper(String texte, {String? avant, OptionsIa? options, String? extraits}) {
  final o = options ?? OptionsIa.depuisReglages();
  return [
    _sys(_systeme + _exemplesStyle(extraits)),
    _user('Développe ce passage : ajoute des détails sensoriels, les pensées et les gestes des personnages, '
        'sans inventer d\'événement qui change l\'histoire. '
        '${o.rapport <= 1 ? 'Sans allonger le passage, remplace plutôt les généralités par des détails concrets. ${_longueurVoulue(o.rapport, _mots(texte))}' : _longueurVoulue(o.rapport, _mots(texte))} '
        'Style ${o._style}, ton ${o._ton}.${_formeDe(o.format)}'
        '${avant == null || avant.trim().isEmpty ? '' : '\n\nCe qui précède (pour le contexte, à ne pas réécrire) :\n<<<\n$avant\n>>>'}'
        '\n\nPassage à développer :\n<<<\n$texte\n>>>'),
  ];
}

/// Décrire une image (portrait, lieu, objet…) pour une fiche. [demande] :
/// ce que l'utilisateur veut précisément (« décris juste le visage »).
List<MessageIa> consigneDecrireImage({String? demande, String? sujet, OptionsIa? options, String? extraits}) {
  final o = options ?? OptionsIa.depuisReglages();
  final mots = 'en ${((130 * o.rapport) / 10).round() * 10} mots environ';
  final quoi = demande == null || demande.trim().isEmpty
      ? 'Décris ce que montre cette image, comme le ferait un romancier qui la prend pour modèle : '
          'apparence, détails marquants, couleurs, lumière, atmosphère.'
      : 'Voici ce que l\'auteur attend de la description : ${demande.trim()}';
  return [
    _sys(_systeme + _exemplesStyle(extraits)),
    _user('$quoi${sujet == null || sujet.trim().isEmpty ? '' : '\nCette image illustre la fiche « ${sujet.trim()} » du roman.'}\n'
        'Écris la description $mots, dans un style ${o._style}, sur un ton ${o._ton}.${_formeDe(o.format)} '
        'Décris seulement ce qui se voit, sans inventer de nom ni d\'histoire, et sans parler de « l\'image » ou de « la photo ».'),
  ];
}

List<MessageIa> consigneResumer(String titre, String texte, int mots) => [
      _sys(_systeme),
      _user('Résume ce chapitre de roman en $mots mots au plus, au présent, en un seul paragraphe : '
          'qui fait quoi, ce qui change, comment le chapitre se termine.\n\nChapitre « $titre » :\n<<<\n$texte\n>>>'),
    ];

List<MessageIa> consigneMomentsCles(String titre, String texte, int nombre) => [
      _sys(_systeme),
      _user('Relève les $nombre moments clés de ce chapitre, dans l\'ordre du récit : '
          'un moment par ligne, commençant par « - », en une phrase courte chacun.\n\n'
          'Chapitre « $titre » :\n<<<\n$texte\n>>>'),
    ];

List<MessageIa> consigneAuditChapitre(String titre, String description, String objectifs, String texte) => [
      _sys("Tu es un éditeur attentif qui relit un manuscrit de roman. Tu réponds en français, de façon brève et concrète."),
      _user('Voici un chapitre, avec ce que l\'auteur avait prévu.\n'
          'Description prévue : ${description.isEmpty ? '(aucune)' : description}\n'
          'Objectifs du récit : ${objectifs.isEmpty ? '(aucun)' : objectifs}\n\n'
          'Indique : 1) si le chapitre réalise la description et les objectifs (ce qui manque, ce qui s\'en écarte) ; '
          '2) les incohérences internes (noms, lieux, moments de la journée, objets, personnages qui savent ce qu\'ils ne '
          'devraient pas savoir). Liste à puces « - », 8 points au plus. Si tout est cohérent, dis-le en une phrase.\n\n'
          'Chapitre « $titre » :\n<<<\n$texte\n>>>'),
    ];

List<MessageIa> consigneAuditGlobal(String plan) => [
      _sys("Tu es un éditeur attentif qui relit un manuscrit de roman. Tu réponds en français, de façon brève et concrète."),
      _user('Voici le plan du roman, chapitre par chapitre (description prévue, objectifs et résumé de ce qui est écrit). '
          'Relève les incohérences d\'un chapitre à l\'autre (chronologie, personnages, lieux, intrigues abandonnées ou '
          'résolues trop tôt) et les écarts entre ce qui était prévu et ce qui est écrit. Liste à puces « - », en citant '
          'les chapitres concernés, 12 points au plus.\n\n$plan'),
    ];

/// Présentation du roman pour un éditeur ou des lecteurs, d'après le plan résumé.
enum Presentation {
  synopsis('Synopsis', 1400),
  pitch('Pitch', 400),
  quatrieme('Quatrième de couverture', 900);

  const Presentation(this.titre, this.jetons);
  final String titre;
  final int jetons;
}

List<MessageIa> consignePresentation(Presentation p, String titre, String plan) => [
      _sys("Tu es un éditeur littéraire français expérimenté. Tu réponds en français, sans préambule ni commentaire, "
          "dans une langue sobre et vivante, sans inventer d'événement absent du plan."),
      _user('${switch (p) {
        Presentation.synopsis => "Rédige le synopsis du roman « $titre » à envoyer à une maison d'édition : 500 à 800 mots, "
            "au présent, à la troisième personne, en suivant l'intrigue du début à la fin, fin comprise (un synopsis "
            "dévoile le dénouement). Présente les personnages principaux à leur première apparition. Paragraphes, sans titres.",
        Presentation.pitch => "Propose trois pitchs du roman « $titre », chacun en une seule phrase de 35 mots au plus, qui "
            "donne le héros, son but, l'obstacle et l'enjeu. Un par ligne, précédé de « - ».",
        Presentation.quatrieme => "Propose deux textes de quatrième de couverture pour le roman « $titre », de 120 à 180 "
            "mots chacun : accrocheurs, sans dévoiler la fin, terminés par une question ou une phrase qui donne envie de "
            "lire. Sépare les deux textes par une ligne contenant seulement « *** ».",
      }}\n\nPlan du roman, chapitre par chapitre :\n\n$plan'),
    ];

List<MessageIa> consigneTranscrire() => [
      _user("Cette image est une page de manuscrit (écrite à la main ou imprimée). Recopie exactement tout le texte, "
          "dans l'ordre de lecture, en gardant les paragraphes. Ne corrige rien, n'ajoute aucun commentaire. "
          "Si un mot est illisible, écris [illisible]."),
    ];

/// Découpe un long texte en morceaux qui tiennent dans la mémoire de lecture.
List<String> decouper(String texte, int jetonsMax) {
  final maxCar = (jetonsMax * 3.4).floor().clamp(1000, 1 << 30);
  if (texte.length <= maxCar) return [texte];
  final morceaux = <String>[];
  var reste = texte;
  while (reste.length > maxCar) {
    var coupe = reste.lastIndexOf('\n', maxCar);
    if (coupe < maxCar ~/ 2) coupe = reste.lastIndexOf('. ', maxCar) + 1;
    if (coupe <= 0) coupe = maxCar;
    morceaux.add(reste.substring(0, coupe).trim());
    reste = reste.substring(coupe);
  }
  if (reste.trim().isNotEmpty) morceaux.add(reste.trim());
  return morceaux;
}

/// Extraits du manuscrit (les scènes les plus longues, sauf [exclure]) pour
/// que l'IA imite le style de l'auteur. [repli] sert si le roman n'a pas
/// d'autre scène.
Future<String> extraitsDeStyle(ProjetInfo projet, {String? exclure, String repli = ''}) async {
  final scenes = [
    for (final ch in projet.chapitres)
      for (final sc in ch.scenes)
        if (sc.chemin != exclure && sc.mots > 80) sc,
  ]..sort((a, b) => b.mots.compareTo(a.mots));
  final sb = StringBuffer();
  final budget = (AssistantIa.instance.contexte * 0.25 * 3.4).round().clamp(800, 6000);
  for (final sc in scenes.take(4)) {
    try {
      final doc = await lireDocument(racine: projet.racine, chemin: sc.chemin);
      final texte = doc.corps.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)\{[^}]*\}|[*_=~#>]|<\/?u>|\{align=\w+\}'), '').trim();
      sb.writeln(texte.length > budget ~/ 3 ? '${texte.substring(0, budget ~/ 3)}…' : texte);
      sb.writeln();
    } catch (_) {}
    if (sb.length > budget) break;
  }
  if (sb.isEmpty) sb.write(repli.length > budget ? repli.substring(0, budget) : repli);
  return sb.toString();
}
