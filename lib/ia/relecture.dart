// Relecture du manuscrit par l'IA : analyses à intitulés simples (structure,
// personnages, rythme, univers, analyse complète, fils narratifs), chapitre par
// chapitre ou sur tout le roman quand le modèle en est capable.
import '../analyses.dart';
import '../analyse_style.dart' show SceneAAnalyser;
import '../src/rust/api/ia.dart' show MessageIa;
import 'assistant.dart';

enum TypeRelecture {
  structure(
    'Structure et objectifs',
    'Le chapitre tient-il ses objectifs, quelle tension, cohérence avec la chronologie.',
    'Vérifie si le texte réalise la description et les objectifs prévus par l\'auteur (ce qui manque, ce qui s\'en '
        'écarte), comment la tension monte ou retombe, et si les dates, heures et l\'ordre des événements sont cohérents.',
  ),
  personnages(
    'Personnages et voix',
    'Réactions incohérentes avec la fiche ou l’époque, dialogues trop lisses, personnages qui parlent tous pareil.',
    'Relève les réactions ou les paroles d\'un personnage qui contredisent sa fiche, son âge ou son époque, les dialogues '
        'trop lisses ou trop explicatifs, et les personnages qui parlent tous de la même façon.',
  ),
  rythme(
    'Rythme',
    'Temps morts, enchaînement des scènes, fin de chapitre qui donne envie de tourner la page.',
    'Relève les temps morts et les passages qui traînent, les enchaînements de scènes brusques ou confus, les moments '
        'qui vont trop vite, et dis si la fin du chapitre donne envie de lire la suite.',
  ),
  univers(
    'Univers et cohérence',
    'Contradictions avec les fiches de lieux et d’objets (couleur des yeux, distances, dates), manque d’ancrage sensoriel.',
    'Relève les contradictions avec les fiches (apparence, lieux, distances, objets, dates) et à l\'intérieur du texte, '
        'et les passages qui manquent d\'ancrage sensoriel (vue, sons, odeurs, toucher).',
  ),
  complete(
    'Analyse complète',
    'Les quatre analyses précédentes en un seul passage.',
    'Fais une relecture complète en quatre parties : structure et objectifs, personnages et voix, rythme, univers et '
        'cohérence. Commence chaque remarque par sa partie entre crochets : [Structure], [Personnages], [Rythme] ou [Univers].',
  ),
  fils(
    'Fils narratifs',
    'Questions ouvertes, promesses ou objets qui ne sont jamais repris dans la suite.',
    'Relève les fils narratifs ouverts : questions posées au lecteur, promesses, mystères, objets ou personnages '
        'introduits avec insistance. Pour chacun, dis s\'il est repris ou résolu plus loin, ou s\'il semble abandonné.',
  );

  const TypeRelecture(this.titre, this.description, this.consigne);
  final String titre;
  final String description;
  final String consigne;

  bool get avecFiches => this == personnages || this == univers || this == complete;
}

/// Un chapitre à relire : son texte lu, et ce que l'auteur a prévu.
class ChapitreARelire {
  ChapitreARelire({required this.numero, required this.titre, required this.texte, this.description = '', this.objectifs = '', this.resume = '', required this.scenes});
  final int numero;
  final String titre;
  final String texte;
  final String description;
  final String objectifs;
  final String resume;
  final List<SceneAAnalyser> scenes;

  String get intitule => 'Chapitre $numero${titre.isEmpty ? '' : '. $titre'}';
}

const _systemeRelecture = "Tu es un éditeur littéraire exigeant et bienveillant qui relit le manuscrit d'un roman francophone. "
    "Tu réponds en français, de façon brève et concrète, sans introduction ni conclusion.";

const _format = 'Réponds par une liste de remarques, une par ligne, chacune commençant par « - ». '
    'À la fin de chaque remarque, cite entre guillemets « » un court passage EXACT du texte (5 à 12 mots, recopiés '
    'tels quels) auquel elle se rapporte, quand il y en a un. 10 remarques au plus, les plus utiles d\'abord. '
    'Si tu n\'as rien à signaler, écris seulement : - Rien à signaler.';

/// Consigne pour un texte (un chapitre, une partie de chapitre ou tout le roman).
List<MessageIa> consigneRelecture(
  TypeRelecture type, {
  required String intitule,
  required String texte,
  String prevu = '',
  String fiches = '',
  String suite = '',
}) {
  final sb = StringBuffer('${type.consigne}\n\n$_format\n\n');
  if (prevu.isNotEmpty) sb.write('Ce que l\'auteur avait prévu :\n$prevu\n\n');
  if (fiches.isNotEmpty) sb.write('Fiches du roman (référence) :\n<<<\n$fiches\n>>>\n\n');
  if (suite.isNotEmpty) sb.write('Résumé de la suite du roman (pour savoir si les fils sont repris) :\n<<<\n$suite\n>>>\n\n');
  sb.write('$intitule :\n<<<\n$texte\n>>>');
  return [MessageIa(role: 'system', contenu: _systemeRelecture), MessageIa(role: 'user', contenu: sb.toString())];
}

/// Texte de tout le roman, chapitre par chapitre.
String texteDuRoman(List<ChapitreARelire> chapitres) =>
    [for (final c in chapitres) '## ${c.intitule}\n\n${c.texte}'].join('\n\n');

/// Plan prévu (description et objectifs) des chapitres.
String prevuDe(List<ChapitreARelire> chapitres) => [
      for (final c in chapitres)
        if (c.description.isNotEmpty || c.objectifs.isNotEmpty)
          '${chapitres.length > 1 ? '${c.intitule} — ' : ''}'
              '${c.description.isEmpty ? '' : 'Description : ${c.description}. '}'
              '${c.objectifs.isEmpty ? '' : 'Objectifs : ${c.objectifs}.'}',
    ].join('\n');

/// Jetons de réponse réservés.
const jetonsReponse = 1500;

/// Le roman entier tient-il d'un seul tenant dans la mémoire de lecture ?
({bool possible, int jetons, int place}) romanEntierPossible(List<ChapitreARelire> chapitres, {int fiches = 0}) {
  final jetons = jetonsEstimes(texteDuRoman(chapitres)) + jetonsEstimes(prevuDe(chapitres)) + fiches;
  final place = AssistantIa.instance.placePourTexte(reponse: jetonsReponse);
  return (possible: jetons <= place, jetons: jetons, place: place);
}

final _citation = RegExp(r'[«“"]\s*([^«»“”"]{4,}?)\s*[»”"]');
final _categorie = RegExp(r'^\[([^\]]{2,30})\]\s*');

/// Découpe la réponse de l'IA en remarques, et retrouve le passage de chaque citation.
List<Remarque> lireRemarques(String reponse, List<SceneAAnalyser> scenes, {String categorie = ''}) {
  final sortie = <Remarque>[];
  for (final brute in reponse.split('\n')) {
    final debut = RegExp(r'^\s*(?:[-•*]|\d+[.)])\s+').firstMatch(brute);
    if (debut == null) continue;
    var ligne = brute.substring(debut.end).replaceAll('**', '').trim();
    if (ligne.isEmpty || RegExp(r'^rien à signaler', caseSensitive: false).hasMatch(ligne)) continue;
    var cat = categorie;
    final c = _categorie.firstMatch(ligne);
    if (c != null) {
      cat = c[1]!;
      ligne = ligne.substring(c.end);
    }
    final citations = _citation.allMatches(ligne).toList();
    var citation = '';
    if (citations.isNotEmpty) {
      final derniere = citations.last;
      citation = derniere[1]!.trim();
      // La citation finale est retirée de la remarque (elle s'affiche à part).
      if (ligne.substring(derniere.end).replaceAll(RegExp(r'[\s.)\]]'), '').isEmpty) {
        ligne = ligne.substring(0, derniere.start).replaceAll(RegExp(r'[\s(:—–-]+$'), '').trim();
      }
    }
    if (ligne.isEmpty) ligne = citation;
    final trouve = citation.isEmpty ? null : retrouverCitation(citation, scenes);
    sortie.add(Remarque(
      categorie: cat,
      texte: ligne,
      citation: trouve?.extrait ?? citation,
      scene: trouve?.chemin,
      titreScene: trouve?.titre ?? '',
    ));
  }
  return sortie;
}
