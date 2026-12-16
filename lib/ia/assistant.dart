// Assistant d'écriture : l'IA locale au service du manuscrit (reformuler,
// corriger, développer, résumer, moments clés, cohérence, lecture d'image).
// Par défaut tout se passe sur l'appareil ; si l'utilisateur le choisit, un
// service en ligne (lib/ia/en_ligne.dart) remplace le modèle local.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import '../src/rust/api/ia.dart';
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

const formatsIa = <String, String>{
  'identique': 'Longueur identique',
  'court': 'Plus court',
  'long': 'Plus long',
  'dialogue': 'En dialogue',
  'narration': 'En narration',
};

const longueursIa = <String, String>{
  'court': 'Court (≈ moitié en plus)',
  'moyen': 'Moyen (≈ deux fois plus long)',
  'long': 'Long (≈ trois fois plus long)',
};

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
    chargement = true;
    notifyListeners();
    try {
      final projection = m.cheminProjection(racine);
      _charge = await chargerModeleIa(
        modele: chemin,
        projection: projection != null && await File(projection).exists() ? projection : null,
        contexte: contexte,
      );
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
      await for (final f in genererIa(messages: messages, image: image, maxJetons: maxJetons, temperature: temperature)) {
        if (f.erreur != null) throw IaException(f.erreur!);
        if (f.fini) break;
        if (f.texte.isNotEmpty) yield f.texte;
      }
    } finally {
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

List<MessageIa> consigneReformuler(String texte, {String? extraits}) {
  final r = Reglages.instance;
  final format = switch (r.iaFormat) {
    'court' => 'Le résultat doit être nettement plus court que l\'original.',
    'long' => 'Le résultat peut être un peu plus long que l\'original.',
    'dialogue' => 'Transforme le passage en scène dialoguée, avec des tirets de dialogue.',
    'narration' => 'Transforme les dialogues en narration au style indirect.',
    _ => 'Garde à peu près la même longueur.',
  };
  return [
    _sys(_systeme + _exemplesStyle(extraits)),
    _user('Reformule ce passage dans un style ${stylesIa[r.iaStyle]?.toLowerCase() ?? 'littéraire'}, '
        'sur un ton ${tonsIa[r.iaTon]?.toLowerCase() ?? 'neutre'}. $format '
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

List<MessageIa> consigneDevelopper(String texte, {String? avant, String? extraits}) {
  final r = Reglages.instance;
  final longueur = switch (r.iaLongueur) {
    'court' => 'environ une fois et demie plus long',
    'long' => 'environ trois fois plus long',
    _ => 'environ deux fois plus long',
  };
  return [
    _sys(_systeme + _exemplesStyle(extraits)),
    _user('Développe ce passage pour qu\'il soit $longueur : ajoute des détails sensoriels, les pensées et les gestes '
        'des personnages, sans inventer d\'événement qui change l\'histoire. Style ${stylesIa[r.iaStyle]?.toLowerCase()}, '
        'ton ${tonsIa[r.iaTon]?.toLowerCase()}.'
        '${avant == null || avant.trim().isEmpty ? '' : '\n\nCe qui précède (pour le contexte, à ne pas réécrire) :\n<<<\n$avant\n>>>'}'
        '\n\nPassage à développer :\n<<<\n$texte\n>>>'),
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
