// L'IA au service des fiches de l'Univers : générer ou compléter une fiche
// d'après une description et le manuscrit, et questionner un personnage (Q&A).
import 'dart:convert';

import '../analyse.dart' show texteBrut;
import '../modele.dart';
import '../src/rust/api/ia.dart';
import '../src/rust/api/projet.dart';
import 'assistant.dart';

MessageIa _sys(String t) => MessageIa(role: 'system', contenu: t);
MessageIa _user(String t) => MessageIa(role: 'user', contenu: t);
MessageIa _assistant(String t) => MessageIa(role: 'assistant', contenu: t);

/// Nom d'une fiche sans précision d'époque : « Marguerite Bronté (28 ans) » → « Marguerite Bronté ».
String nomSansPrecision(String nom) => nom.replaceAll(RegExp(r'\s*[(\[].*?[)\]]'), '').trim();

/// Formes du nom cherchées dans le manuscrit : nom complet, prénom, nom de famille.
List<String> formesDuNom(String nom) {
  final propre = nomSansPrecision(nom);
  final mots = propre.split(RegExp(r'\s+')).where((m) => m.length >= 3).toList();
  return {
    if (propre.isNotEmpty) propre,
    if (mots.isNotEmpty) mots.first,
    if (mots.length > 1) mots.last,
  }.toList();
}

/// Extraits du manuscrit où la fiche apparaît (paragraphes qui citent son nom),
/// précédés des résumés de chapitres s'il y en a, dans la limite de [jetonsMax].
Future<String> extraitsPourFiche(ProjetInfo projet, String nom, int jetonsMax) async {
  final formes = formesDuNom(nom);
  if (formes.isEmpty) return '';
  final motif = RegExp(
    '(?<![\\p{L}])(?:${formes.map(RegExp.escape).join('|')})(?![\\p{L}])',
    caseSensitive: false,
    unicode: true,
  );
  final maxCar = (jetonsMax * 3.4).floor();
  final resumes = StringBuffer();
  final extraits = StringBuffer();
  for (final (i, ch) in projet.chapitres.indexed) {
    try {
      final d = await lireDocument(racine: projet.racine, chemin: '${ch.chemin}/_chapitre.md');
      final meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
      final r = '${meta['resume'] ?? ''}'.trim();
      if (r.isNotEmpty) resumes.writeln('- Chapitre ${i + 1} « ${ch.titre} » : $r');
    } catch (_) {}
    var entete = false;
    for (final sc in ch.scenes) {
      String corps;
      try {
        corps = (await lireDocument(racine: projet.racine, chemin: sc.chemin)).corps;
      } catch (_) {
        continue;
      }
      for (final ligne in corps.split('\n')) {
        final t = texteBrut(ligne.trim());
        if (t.isEmpty || t.startsWith('![') || !motif.hasMatch(t)) continue;
        if (extraits.length + resumes.length + t.length > maxCar) break;
        if (!entete) {
          extraits.writeln('\n[Chapitre ${i + 1} « ${ch.titre} »]');
          entete = true;
        }
        extraits.writeln(t);
      }
    }
  }
  final sortie = StringBuffer();
  if (resumes.isNotEmpty) sortie.writeln('Résumés des chapitres :\n$resumes');
  if (extraits.isNotEmpty) sortie.writeln('Passages du manuscrit où « ${formes.first} » apparaît :$extraits');
  final s = sortie.toString().trim();
  return s.length > maxCar ? s.substring(0, maxCar) : s;
}

/// Champs que l'IA peut remplir (ni image, ni lien vers une autre fiche).
List<Champ> champsPourIa(Modele modele) =>
    [for (final c in modele.champs) if (!c.estImage && !c.estLienFiche) c];

String _descriptionChamp(Champ c) {
  final type = c.estNombre
      ? 'nombre'
      : c.estCase
          ? 'true ou false'
          : c.estDate
              ? 'date AAAA-MM-JJ si elle est connue, sinon texte'
              : c.estDateSouple
              ? 'date en toutes lettres (« 12 mars 1908 ») ou approximative (« vers 1908 », « printemps 1912 »)'
              : c.estChoix
                  ? 'une valeur parmi : ${c.choix.map((e) => '"$e"').join(', ')}'
                  : c.estTexteLong
                      ? 'texte de quelques phrases'
                      : 'texte court';
  return '- "${c.cle}" (${c.titre}${c.description.isEmpty ? '' : ' : ${c.description}'}) : $type';
}

/// Consigne pour générer ou compléter une fiche ; la réponse attendue est un objet JSON.
List<MessageIa> consigneFiche({
  required Modele modele,
  required Map<String, dynamic> actuel,
  required String notes,
  required String description,
  required String extraits,
  required bool preserver,
}) {
  final champs = champsPourIa(modele);
  final remplis = {
    for (final c in champs)
      if (actuel[c.cle] != null && '${actuel[c.cle]}'.trim().isNotEmpty) c.cle: actuel[c.cle],
  };
  return [
    _sys("Tu aides un romancier francophone à tenir les fiches de son roman (${modele.titre.toLowerCase()}). "
        "Tu réponds uniquement par un objet JSON valide, sans texte autour, sans bloc de code. "
        "Tu écris en français. Tu restes fidèle au manuscrit : quand il dit quelque chose, tu le reprends ; "
        "quand il ne dit rien, tu proposes ce qui est plausible et cohérent avec lui."),
    _user([
      'Fiche : ${modele.titreSingulier}.',
      'Champs possibles (clé, sens, valeur attendue) :\n${champs.map(_descriptionChamp).join('\n')}',
      if (remplis.isNotEmpty) 'Ce que la fiche contient déjà :\n${const JsonEncoder.withIndent('  ').convert(remplis)}',
      if (notes.trim().isNotEmpty) 'Notes de l\'auteur sur la fiche :\n<<<\n${notes.trim()}\n>>>',
      if (description.trim().isNotEmpty) 'Ce que l\'auteur demande :\n<<<\n${description.trim()}\n>>>',
      if (extraits.trim().isNotEmpty) 'Ce que dit le manuscrit :\n<<<\n${extraits.trim()}\n>>>',
      preserver
          ? 'Remplis seulement les champs vides. Ne mets pas dans ta réponse les champs déjà remplis.'
          : 'Remplis tous les champs : tu peux améliorer ou corriger ceux qui sont déjà remplis.',
      'Réponds par un objet JSON dont les clés sont celles des champs ci-dessus.',
    ].join('\n\n')),
  ];
}

/// Lit la réponse JSON de l'IA et la convertit selon les champs du modèle.
/// Les clés inconnues et les valeurs impossibles sont ignorées.
Map<String, dynamic> lireReponseFiche(String reponse, Modele modele) {
  final debut = reponse.indexOf('{');
  final fin = reponse.lastIndexOf('}');
  if (debut < 0 || fin <= debut) throw const IaException("L'IA n'a pas répondu sous la forme attendue. Réessayez.");
  Map<String, dynamic> brut;
  try {
    brut = (jsonDecode(reponse.substring(debut, fin + 1)) as Map).cast<String, dynamic>();
  } catch (_) {
    throw const IaException("La réponse de l'IA est incomplète ou mal formée. Réessayez, ou choisissez un modèle plus grand.");
  }
  final sortie = <String, dynamic>{};
  for (final c in champsPourIa(modele)) {
    final v = brut[c.cle];
    if (v == null) continue;
    if (c.estNombre) {
      final n = v is num ? v : num.tryParse('$v'.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.\-]'), ''));
      if (n != null) sortie[c.cle] = n;
    } else if (c.estCase) {
      if (v == true || '$v'.toLowerCase() == 'true' || '$v'.toLowerCase() == 'oui') sortie[c.cle] = true;
    } else if (c.estChoix) {
      final t = '$v'.trim().toLowerCase();
      final choix = c.choix.where((e) => e.toLowerCase() == t).firstOrNull;
      if (choix != null) sortie[c.cle] = choix;
    } else {
      final t = (v is List ? v.join(', ') : '$v').trim();
      if (t.isNotEmpty && t != 'null') sortie[c.cle] = t;
    }
  }
  return sortie;
}

/// Une question posée à un personnage et sa réponse.
class EchangeQa {
  EchangeQa(this.question, this.reponse, {DateTime? date}) : date = date ?? DateTime.now();
  final String question;
  String reponse;
  final DateTime date;

  Map<String, dynamic> versJson() => {
        'question': question,
        'reponse': reponse,
        'date': date.toIso8601String().substring(0, 10),
      };

  static EchangeQa? depuisJson(Object? j) {
    if (j is! Map) return null;
    final q = '${j['question'] ?? ''}'.trim();
    if (q.isEmpty) return null;
    return EchangeQa(q, '${j['reponse'] ?? ''}', date: DateTime.tryParse('${j['date'] ?? ''}'));
  }
}

/// Questions proposées pour lancer la conversation.
const questionsQa = [
  'Qu\'est-ce que tu veux plus que tout ?',
  'De quoi as-tu peur ?',
  'Quel est ton pire souvenir ?',
  'Qui comptes-tu parmi tes proches ?',
  'Que caches-tu aux autres ?',
  'Si tu pouvais changer une chose dans ton passé, laquelle ?',
];

/// Conversation avec un personnage : il répond à la première personne, d'après sa fiche et le manuscrit.
List<MessageIa> consigneQa({
  required String nom,
  required Map<String, dynamic> fiche,
  required String notes,
  required String extraits,
  required String situation,
  required List<EchangeQa> historique,
  required String question,
}) {
  final champs = {
    for (final e in fiche.entries)
      if (e.key != 'qa' && e.key != 'relations' && e.value != null && '${e.value}'.trim().isNotEmpty) e.key: e.value,
  };
  return [
    _sys([
      'Tu es $nom, personnage d\'un roman. L\'auteur du roman t\'interroge pour mieux te connaître. '
          'Réponds à la première personne, avec ta voix, ton caractère et ce que tu sais à ce moment de ta vie, '
          'en quelques phrases. Tu peux indiquer un geste ou un silence entre parenthèses. '
          'Ne sors jamais du personnage, ne parle pas d\'intelligence artificielle. Réponds en français.',
      'Ta fiche :\n${const JsonEncoder.withIndent('  ').convert(champs)}',
      if (notes.trim().isNotEmpty) 'Notes de l\'auteur :\n${notes.trim()}',
      if (extraits.trim().isNotEmpty) 'Ce que raconte le roman à ton sujet :\n${extraits.trim()}',
      if (situation.trim().isNotEmpty) 'Situation de la conversation : ${situation.trim()}',
    ].join('\n\n')),
    for (final e in historique) ...[_user(e.question), _assistant(e.reponse)],
    _user(question),
  ];
}

/// Personnage ou lieu repéré par l'IA dans un passage, sans fiche dans l'Univers.
class FicheProposee {
  FicheProposee({required this.type, required this.nom, required this.description});

  /// 'personnage' ou 'lieu'.
  final String type;
  final String nom;
  final String description;
}

/// Consigne : repérer dans [texte] les personnages et lieux nommés qui n'ont pas de fiche.
List<MessageIa> consigneReperage({required String texte, required List<String> existants}) => [
      _sys("Tu aides un romancier francophone à tenir les fiches de son roman. "
          "Tu réponds uniquement par un tableau JSON valide, sans texte autour, sans bloc de code. Tu écris en français."),
      _user([
        'Repère dans le passage ci-dessous les personnages et les lieux qui portent un nom propre '
            '(ou une désignation stable, comme « le vieux phare »).',
        if (existants.isNotEmpty) 'Ils ont déjà une fiche, ne les propose pas :\n${existants.join(', ')}',
        'Passage :\n<<<\n${texte.trim()}\n>>>',
        'Pour chacun, donne un objet {"type": "personnage" ou "lieu", "nom": nom tel qu\'écrit dans le texte, '
            '"description": une ou deux phrases tirées du passage seulement}. '
            'N\'invente rien que le passage ne dise. Si tu ne trouves rien, réponds [].',
      ].join('\n\n')),
    ];

/// Lit la réponse de l'IA ; écarte les doublons et les noms qui ont déjà une fiche.
List<FicheProposee> lireReperage(String reponse, List<String> existants) {
  final debut = reponse.indexOf('[');
  final fin = reponse.lastIndexOf(']');
  if (debut < 0 || fin < debut) throw const IaException("L'IA n'a pas répondu sous la forme attendue. Réessayez.");
  List brut;
  try {
    brut = jsonDecode(reponse.substring(debut, fin + 1)) as List;
  } catch (_) {
    throw const IaException("La réponse de l'IA est incomplète ou mal formée. Réessayez, ou choisissez un modèle plus grand.");
  }
  String cle(String n) => texteBrut(nomSansPrecision(n)).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  final vus = {for (final e in existants) cle(e)};
  final sortie = <FicheProposee>[];
  for (final e in brut) {
    if (e is! Map) continue;
    final nom = '${e['nom'] ?? ''}'.trim();
    final type = '${e['type'] ?? ''}'.toLowerCase().contains('lieu') ? 'lieu' : 'personnage';
    if (nom.isEmpty || !vus.add(cle(nom))) continue;
    sortie.add(FicheProposee(type: type, nom: nom, description: '${e['description'] ?? ''}'.trim()));
  }
  return sortie;
}
