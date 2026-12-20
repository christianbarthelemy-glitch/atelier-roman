// « Import avec IA » : l'IA propose les coupures de scènes d'un texte importé (aux
// changements de lieu, de moment ou de point de vue) et repère les personnages et les
// lieux nommés qui n'ont pas encore de fiche. Rien n'est appliqué sans l'auteur :
// tout passe par l'aperçu de l'import.
import 'dart:convert';

import '../import_manuscrit.dart';
import '../src/rust/api/ia.dart';
import 'assistant.dart' as ia show decouper;
import 'assistant.dart' hide decouper;
import 'fiches_ia.dart';

MessageIa _sys(String t) => MessageIa(role: 'system', contenu: t);
MessageIa _user(String t) => MessageIa(role: 'user', contenu: t);

/// Longueur maximale d'un paragraphe montré à l'IA pour le découpage : le début suffit
/// pour reconnaître un changement de scène.
const _carParagraphe = 400;

/// Consigne : découper en scènes des paragraphes numérotés à partir de [premier].
/// [suite] : le premier paragraphe peut continuer une scène commencée avant.
List<MessageIa> consigneDecoupageScenes(List<String> paragraphes, int premier, {bool suite = false}) {
  final numerotes = StringBuffer();
  for (final (i, p) in paragraphes.indexed) {
    var t = texteSimple(p);
    if (t.length > _carParagraphe) t = '${t.substring(0, _carParagraphe)}…';
    numerotes.writeln('[${premier + i}] $t');
  }
  return [
    _sys("Tu aides un romancier francophone à organiser son manuscrit. "
        "Tu réponds uniquement par un tableau JSON valide, sans texte autour, sans bloc de code."),
    _user([
      'Voici un extrait de roman, paragraphe par paragraphe (numéro entre crochets).',
      'Découpe-le en scènes. Une nouvelle scène commence à un changement net de lieu, de moment '
          '(ellipse, « le lendemain », « plus tard ») ou de personnage-narrateur. Ne coupe pas au milieu '
          "d'un dialogue ni d'une action continue : une scène fait en général plusieurs paragraphes. "
          "S'il n'y a qu'une scène, n'en donne qu'une.",
      if (suite) 'Le paragraphe [$premier] peut continuer une scène commencée avant cet extrait.',
      'Paragraphes :\n<<<\n${numerotes.toString().trim()}\n>>>',
      'Pour chaque scène, donne un objet {"debut": numéro du premier paragraphe de la scène, '
          '"titre": titre court de 2 à 6 mots qui résume la scène}. '
          '${suite ? '' : 'La première scène commence au paragraphe [$premier]. '}'
          'Exemple : [{"debut": $premier, "titre": "Arrivée au port"}, {"debut": ${premier + 7}, "titre": "La lettre"}]',
    ].join('\n\n')),
  ];
}

/// Lit la réponse : numéro du premier paragraphe de chaque scène → titre, entre
/// [premier] et [dernier] inclus, dans l'ordre.
List<(int, String)> lireDecoupageScenes(String reponse, int premier, int dernier) {
  final debut = reponse.indexOf('[');
  final fin = reponse.lastIndexOf(']');
  if (debut < 0 || fin < debut) throw const IaException("L'IA n'a pas répondu sous la forme attendue. Réessayez.");
  List brut;
  try {
    brut = jsonDecode(reponse.substring(debut, fin + 1)) as List;
  } catch (_) {
    throw const IaException("La réponse de l'IA est incomplète ou mal formée. Réessayez, ou choisissez un modèle plus grand.");
  }
  final vus = <int, String>{};
  for (final e in brut) {
    if (e is! Map) continue;
    final n = e['debut'] is num ? (e['debut'] as num).toInt() : int.tryParse('${e['debut'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), ''));
    if (n == null || n < premier || n > dernier) continue;
    vus.putIfAbsent(n, () => '${e['titre'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim());
  }
  return [for (final k in vus.keys.toList()..sort()) (k, vus[k]!)];
}

/// Suivi d'un travail de l'IA : message d'étape, et demande d'arrêt.
class SuiviIa {
  SuiviIa(this.etape);
  final void Function(String) etape;
  bool arrete = false;
}

/// Découpe en scènes la section [i] du manuscrit (un chapitre sans scènes, ou une
/// longue scène) ; renvoie le nombre de sections ajoutées.
Future<int> decouperSectionIa(ManuscritImporte m, int i, SuiviIa suivi, {String nom = ''}) async {
  final section = m.sections[i];
  final blocs = section.blocs;
  if (blocs.length < 4) return 0;
  final place = AssistantIa.instance.placePourTexte(reponse: 800).clamp(800, 24000);
  // Morceaux de paragraphes qui tiennent dans la mémoire de lecture.
  final morceaux = <(int, int)>[];
  var debut = 0, taille = 0;
  for (var j = 0; j < blocs.length; j++) {
    final t = jetonsEstimes(texteSimple(blocs[j].texte).length > _carParagraphe
            ? texteSimple(blocs[j].texte).substring(0, _carParagraphe)
            : texteSimple(blocs[j].texte)) +
        4;
    if (taille + t > place && j > debut) {
      morceaux.add((debut, j));
      debut = j;
      taille = 0;
    }
    taille += t;
  }
  morceaux.add((debut, blocs.length));
  final coupes = <(int, String)>[];
  for (final (k, (a, b)) in morceaux.indexed) {
    if (suivi.arrete) break;
    suivi.etape(morceaux.length > 1 ? 'Scènes de « $nom » (partie ${k + 1} sur ${morceaux.length})…' : 'Scènes de « $nom »…');
    final reponse = await AssistantIa.instance.completer(
      consigneDecoupageScenes([for (final x in blocs.sublist(a, b)) x.texte], a + 1, suite: k > 0),
      maxJetons: 800,
      temperature: 0.1,
    );
    for (final (n, titre) in lireDecoupageScenes(reponse, a + 1, b)) {
      if (k > 0 && n == a + 1) continue; // début de morceau : pas forcément une scène
      coupes.add((n - 1, titre));
    }
  }
  if (suivi.arrete || coupes.where((c) => c.$1 > 0).isEmpty) return 0;
  var cible = i;
  final titrePremiere = coupes.where((c) => c.$1 == 0).firstOrNull?.$2 ?? '';
  if (section.genre == GenreSection.chapitre) {
    // Le texte du chapitre passe dans une première scène.
    m.sections.insert(i + 1, Section(GenreSection.scene, titrePremiere, blocs: [...blocs]));
    blocs.clear();
    cible = i + 1;
  } else if (section.titre.isEmpty) {
    section.titre = titrePremiere;
  }
  final avant = m.sections.length;
  for (final (n, titre) in coupes.where((c) => c.$1 > 0).toList().reversed) {
    m.couper(cible, n, GenreSection.scene, titre: titre);
  }
  return m.sections.length - avant;
}

/// Repère les personnages et lieux sans fiche dans tout le texte du manuscrit.
Future<List<FicheProposee>> reperageIa(ManuscritImporte m, List<String> existants, SuiviIa suivi) async {
  final texte = [
    for (final s in m.sections)
      for (final b in s.blocs) texteSimple(b.texte),
  ].where((t) => t.isNotEmpty && t != '[image]').join('\n\n');
  if (texte.trim().isEmpty) return [];
  final place = AssistantIa.instance.placePourTexte(reponse: 1500).clamp(800, 24000);
  final morceaux = ia.decouper(texte, place);
  final trouves = <FicheProposee>[];
  for (final (k, morceau) in morceaux.indexed) {
    if (suivi.arrete) break;
    suivi.etape(morceaux.length > 1
        ? 'Personnages et lieux (partie ${k + 1} sur ${morceaux.length})…'
        : 'Personnages et lieux…');
    final connus = [...existants, for (final f in trouves) f.nom];
    final reponse = await AssistantIa.instance.completer(
      consigneReperage(texte: morceau, existants: connus),
      maxJetons: 1500,
      temperature: 0.2,
    );
    try {
      trouves.addAll(lireReperage(reponse, connus));
    } on IaException {
      if (morceaux.length == 1) rethrow; // un morceau mal lu n'arrête pas tout
    }
  }
  return trouves;
}
