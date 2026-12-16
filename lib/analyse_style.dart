// Analyse du style, sans intelligence artificielle : répétitions, tics de
// langage, débuts de phrases répétitifs, verbes faibles, phrases très longues et
// dialogues sans incise. Tout est calculé sur le texte lu (sans les marques
// Markdown), instantanément, et fonctionne aussi sur téléphone.
//
// Les fonctions de base travaillent sur un texte brut avec des positions
// (début, longueur), ce qui permet à l'éditeur de surligner les mêmes passages.

import 'analyse.dart' show texteBrut;

// ------------------------------------------------------------------ réglages

class ParametresStyle {
  const ParametresStyle({
    this.distance = 50,
    this.phraseLongue = 40,
    this.repliques = 6,
    this.ticsPerso = const [],
  });

  /// Deux mêmes mots à moins de [distance] mots l'un de l'autre forment une répétition.
  final int distance;

  /// Une phrase d'au moins [phraseLongue] mots est signalée.
  final int phraseLongue;

  /// Au moins [repliques] répliques de suite sans incise sont signalées.
  final int repliques;

  /// Mots et expressions que l'auteur veut surveiller.
  final List<String> ticsPerso;
}

// ------------------------------------------------------------------ mots

final _lettreOuChiffre = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _motRegExp = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// Un mot du texte et sa position.
class Mot {
  const Mot(this.texte, this.debut, this.rang);
  final String texte;
  final int debut;

  /// Numéro du mot dans le texte (0, 1, 2…), pour mesurer les distances.
  final int rang;
  int get longueur => texte.length;
  int get fin => debut + texte.length;
}

List<Mot> motsDe(String texte) {
  final liste = <Mot>[];
  for (final m in _motRegExp.allMatches(texte)) {
    liste.add(Mot(m[0]!, m.start, liste.length));
  }
  return liste;
}

/// Mots outils, trop fréquents pour être des répétitions gênantes.
const motsOutils = {
  'les', 'des', 'une', 'aux', 'ces', 'ses', 'mes', 'tes', 'nos', 'vos', 'leur', 'leurs', 'cette', 'cet',
  'elle', 'elles', 'ils', 'nous', 'vous', 'lui', 'eux', 'moi', 'toi', 'soi', 'même', 'mêmes',
  'qui', 'que', 'quoi', 'dont', 'où', 'quel', 'quelle', 'quels', 'quelles', 'lequel', 'laquelle',
  'pour', 'dans', 'avec', 'sans', 'sous', 'sur', 'vers', 'chez', 'entre', 'depuis', 'pendant', 'avant',
  'après', 'contre', 'parmi', 'selon', 'malgré', 'jusque', 'jusqu', 'comme', 'mais', 'donc', 'puis',
  'car', 'quand', 'lorsque', 'lorsqu', 'puisque', 'puisqu', 'quoique', 'parce', 'ainsi', 'aussi', 'alors',
  'pas', 'plus', 'moins', 'très', 'trop', 'peu', 'bien', 'tout', 'tous', 'toute', 'toutes', 'rien',
  'jamais', 'toujours', 'encore', 'déjà', 'ici', 'là', 'non', 'oui', 'certes', 'cela', 'ceci', 'celui',
  'celle', 'ceux', 'celles', 'quelque', 'quelques', 'chaque', 'autre', 'autres', 'aucun', 'aucune',
  'est', 'sont', 'était', 'étaient', 'été', 'être', 'sera', 'seront', 'serait', 'seraient', 'fut', 'furent',
  'suis', 'sommes', 'êtes', 'étais', 'étions', 'étiez', 'avait', 'avaient', 'avoir', 'avons', 'avez',
  'ont', 'eut', 'eurent', 'aura', 'auront', 'aurait', 'auraient', 'avais', 'avions', 'aviez', 'ai',
  'fait', 'faire', 'dit', 'dire', 'peut', 'peuvent', 'pouvait', 'pouvaient',
};

/// Forme réduite d'un mot pour reconnaître ses variantes (pluriel).
String racine(String mot) {
  final m = mot.toLowerCase();
  if (m.length > 4 && (m.endsWith('s') || m.endsWith('x'))) return m.substring(0, m.length - 1);
  return m;
}

bool _commencePhrase(String texte, int debut) {
  var i = debut - 1;
  while (i >= 0 && !_lettreOuChiffre.hasMatch(texte[i])) {
    final c = texte[i];
    if ('.!?…\n—–«:'.contains(c)) return true;
    i--;
  }
  return i < 0;
}

/// Noms propres d'un texte : mots écrits avec une majuscule au milieu d'une phrase.
Set<String> nomsPropres(String texte, List<Mot> mots) => {
      for (final m in mots)
        if (m.texte[0] != m.texte[0].toLowerCase() && !_commencePhrase(texte, m.debut)) m.texte.toLowerCase(),
    };

/// Un mot qui compte pour les répétitions : assez long, pas un mot outil, pas un nom propre.
bool motPlein(String texte, Mot m, [Set<String> noms = const {}]) {
  if (m.texte.length < 4) return false;
  final bas = m.texte.toLowerCase();
  if (motsOutils.contains(bas)) return false;
  if (RegExp(r'^\p{N}+$', unicode: true).hasMatch(bas)) return false;
  final majuscule = m.texte[0] != bas[0];
  if (majuscule && (noms.contains(bas) || !_commencePhrase(texte, m.debut))) return false;
  return true;
}

// ------------------------------------------------------------------ répétitions

/// Deux occurrences proches d'un même mot.
class Repetition {
  const Repetition(this.premier, this.second);
  final Mot premier;
  final Mot second;
  int get ecart => second.rang - premier.rang;
}

/// Répétitions d'un texte : chaque mot plein comparé à sa dernière occurrence.
List<Repetition> repetitionsDans(String texte, int distance, {List<Mot>? mots}) {
  final liste = mots ?? motsDe(texte);
  final noms = nomsPropres(texte, liste);
  final dernier = <String, Mot>{};
  final sortie = <Repetition>[];
  for (final m in liste) {
    if (!motPlein(texte, m, noms)) continue;
    final r = racine(m.texte);
    final avant = dernier[r];
    if (avant != null && m.rang - avant.rang <= distance) sortie.add(Repetition(avant, m));
    dernier[r] = m;
  }
  return sortie;
}

// ------------------------------------------------------------------ tics

/// Un tic de langage : une expression, et sa fréquence habituelle pour 10 000 mots.
class Tic {
  const Tic(this.libelle, this.motif, this.habituel, {this.perso = false});
  final String libelle;
  final String motif;
  final double habituel;
  final bool perso;

  RegExp get regexp => RegExp('(?<![\\p{L}\\p{N}])(?:$motif)(?![\\p{L}\\p{N}])', unicode: true, caseSensitive: false);
}

const _apo = "['’]";

/// Tics courants en français, avec une fréquence habituelle prudente (pour 10 000 mots).
const ticsCourants = <Tic>[
  Tic('soudain, soudainement', 'soudain|soudainement', 3),
  Tic('tout à coup, d’un coup', 'tout à coup|d$_apo' 'un coup', 3),
  Tic('alors', 'alors', 15),
  Tic('sembler', 'sembl(?:e|es|ent|ait|aient|a|èrent|er|é|ée|és|ées|ions|iez)', 8),
  Tic('paraître', 'para[iî]t|paraissai(?:t|ent)|parut|parurent|para[iî]tre', 4),
  Tic('il y avait, il y a, il y eut', 'il y (?:avait|a|eut|aura|aurait)', 8),
  Tic('c’était', 'c$_apo' 'était', 10),
  Tic('commencer à, se mettre à', '(?:commen[cç]\\p{L}*|(?:se |s$_apo)?(?:mit|mirent|mettait|mettaient|met|mettent|mis|mise)) à', 4),
  Tic('pouvoir voir / sentir / entendre', '(?:pouv\\p{L}*|put|purent|peut|peux) (?:voir|sentir|entendre|apercevoir)', 2),
  Tic('vraiment', 'vraiment', 5),
  Tic('juste', 'juste', 6),
  Tic('un peu', 'un peu', 8),
  Tic('très', 'très', 15),
  Tic('encore', 'encore', 12),
  Tic('puis', 'puis', 15),
  Tic('lentement', 'lentement', 3),
  Tic('doucement', 'doucement', 3),
  Tic('brusquement', 'brusquement', 2),
  Tic('en train de', 'en train d(?:e|$_apo)', 3),
  Tic('quelque chose', 'quelque chose', 6),
];

/// Noms en « -ment » qui ne sont pas des adverbes.
const _nomsEnMent = {
  'moment', 'mouvement', 'sentiment', 'vêtement', 'bâtiment', 'appartement', 'gouvernement', 'élément',
  'événement', 'évènement', 'monument', 'instrument', 'argument', 'document', 'segment', 'testament',
  'serment', 'tourment', 'aliment', 'firmament', 'ornement', 'régiment', 'parlement', 'département',
  'jugement', 'traitement', 'logement', 'changement', 'comportement', 'développement', 'commencement',
  'établissement', 'enseignement', 'rassemblement', 'raisonnement', 'battement', 'grondement',
  'frottement', 'claquement', 'gémissement', 'sifflement', 'craquement', 'hurlement', 'roulement',
  'tremblement', 'étonnement', 'émerveillement', 'soulagement', 'agacement', 'accablement',
  'froment', 'ciment', 'piment', 'aiment', 'dément', 'clément', 'filament', 'médicament',
  'compliment', 'supplément', 'complément', 'règlement', 'paiement', 'remerciement', 'engagement',
  'équipement', 'mécontentement', 'emportement', 'isolement', 'éloignement', 'rapprochement',
  'ralentissement', 'aboiement', 'chuchotement', 'murmurement', 'bruissement', 'grincement',
  'clignement', 'hochement', 'haussement', 'froncement', 'pincement', 'serrement', 'jaillissement',
  'renseignement', 'consentement', 'pressentiment', 'ressentiment', 'campement', 'gisement', 'fondement',
  'emplacement', 'déplacement', 'remplacement', 'avertissement', 'divertissement', 'investissement',
  'tempérament', 'tournoiement', 'dénouement', 'enterrement', 'accouchement', 'allaitement',
};

/// Adverbe en « -ment » (lentement, vraiment, absolument, prudemment…).
bool estAdverbeEnMent(String mot) {
  final m = mot.toLowerCase();
  if (m.length < 7 || !m.endsWith('ment') || _nomsEnMent.contains(m)) return false;
  if (m.endsWith('amment') || m.endsWith('emment')) return true;
  final avant = m[m.length - 5];
  return 'eéiuû'.contains(avant);
}

/// Seuil habituel des adverbes en -ment, pour 10 000 mots.
const habituelAdverbes = 80.0;

/// Occurrences d'un tic dans un texte.
List<(int, int)> occurrencesTic(String texte, Tic tic) => [
      for (final m in tic.regexp.allMatches(texte))
        if (m.end > m.start) (m.start, m.end - m.start),
    ];

/// Tics personnels : chaque ligne est un mot ou une expression.
List<Tic> ticsPersonnels(List<String> liste) => [
      for (final t in liste)
        if (t.trim().isNotEmpty)
          Tic(t.trim(), RegExp.escape(t.trim()).replaceAll(RegExp("['’]"), _apo), 0, perso: true),
    ];

/// Positions à surligner dans l'éditeur : répétitions, puis tics (courants en excès et personnels).
({List<(int, int)> repetitions, List<(int, int)> tics}) plagesStyle(String texte, ParametresStyle p) {
  final mots = motsDe(texte);
  final rep = <(int, int)>{};
  for (final r in repetitionsDans(texte, p.distance, mots: mots)) {
    rep.add((r.premier.debut, r.premier.longueur));
    rep.add((r.second.debut, r.second.longueur));
  }
  final tics = <(int, int)>[];
  for (final t in ticsPersonnels(p.ticsPerso)) {
    tics.addAll(occurrencesTic(texte, t));
  }
  return (repetitions: rep.toList()..sort((a, b) => a.$1.compareTo(b.$1)), tics: tics);
}

// ------------------------------------------------------------------ texte d'une scène

/// Un paragraphe lisible d'une scène, et s'il s'agit d'une réplique.
class Paragraphe {
  const Paragraphe(this.texte, this.dialogue);
  final String texte;
  final bool dialogue;
}

final _image = RegExp(r'^!\[[^\]\n]*\]\([^)\s]+\)(\{[^}]*\})?\s*$');

/// Paragraphes lisibles d'une scène en Markdown (sans images ni séparateurs).
List<Paragraphe> paragraphesDe(String markdown) {
  final sortie = <Paragraphe>[];
  for (final brute in markdown.split('\n')) {
    final ligne = brute.trim();
    if (ligne.isEmpty || _image.hasMatch(ligne) || RegExp(r'^(-{3,}|\*{3,}|⁂|\* \* \*)$').hasMatch(ligne)) continue;
    final dialogue = RegExp(r'^([—–«]|- )').hasMatch(ligne);
    final texte = texteBrut(ligne).trim();
    if (texte.isEmpty) continue;
    sortie.add(Paragraphe(texte, dialogue));
  }
  return sortie;
}

// ------------------------------------------------------------------ phrases

class Phrase {
  const Phrase(this.texte, this.paragraphe, this.dialogue);
  final String texte;
  final int paragraphe;
  final bool dialogue;
  int get mots => _motRegExp.allMatches(texte).length;
  String get premierMot =>
      RegExp(r"[\p{L}\p{N}]+(?:['’][\p{L}\p{N}]+)?", unicode: true).firstMatch(texte)?[0]?.toLowerCase().replaceAll('’', "'") ?? '';
}

List<Phrase> phrasesDe(List<Paragraphe> paragraphes) => [
      for (final (i, p) in paragraphes.indexed)
        for (final t in p.texte.split(RegExp(r'(?<=[.!?…])\s+')))
          if (_lettreOuChiffre.hasMatch(t)) Phrase(t.trim(), i, p.dialogue),
    ];

// ------------------------------------------------------------------ verbes faibles

/// Formes courantes des verbes ternes (être, avoir, faire, mettre, prendre, aller, voir, donner).
const _verbesFaibles = <String, String>{
  'être': 'être|suis|es|est|sommes|êtes|sont|étais|était|étions|étiez|étaient|fus|fut|fûmes|furent|serai|sera|serons|seront|serais|serait|seraient|été',
  'avoir': 'avoir|ai|as|a|avons|avez|ont|avais|avait|avions|aviez|avaient|eus|eut|eûmes|eurent|aurai|aura|aurons|auront|aurais|aurait|auraient|eu',
  'faire': 'faire|fais|fait|faisons|faites|font|faisais|faisait|faisaient|fis|fit|firent|ferai|fera|feront|ferais|ferait|feraient',
  'mettre': 'mettre|mets|met|mettons|mettez|mettent|mettais|mettait|mettaient|mis|mit|mirent|mettra|mettrait',
  'prendre': 'prendre|prends|prend|prenons|prenez|prennent|prenais|prenait|prenaient|pris|prit|prirent|prendra|prendrait',
  'aller': 'aller|vais|vas|va|allons|allez|vont|allais|allait|allaient|alla|allèrent|ira|irait|iraient',
  'voir': 'voir|vois|voit|voyons|voyez|voient|voyais|voyait|voyaient|vis|vit|virent|verra|verrait|vu|vue',
  'donner': 'donner|donne|donnes|donnons|donnez|donnent|donnais|donnait|donnaient|donna|donnèrent|donnera|donnerait|donné',
};

final _regVerbes = {
  for (final e in _verbesFaibles.entries)
    e.key: RegExp('(?<![\\p{L}\\p{N}])(?:${e.value})(?![\\p{L}\\p{N}])', unicode: true, caseSensitive: false),
};

final _participe = RegExp(r'(é|ée|és|ées|i|ie|is|ies|u|ue|us|ues|it|ite|its|ites|ert|erte|erts|ort|orte|ait)$');
const _entreAuxiliaire = {'ne', 'pas', 'plus', 'jamais', 'déjà', 'toujours', 'bien', 'encore', 'tout', 'presque', 'même', 'point', 'guère', 'aussi'};

/// Verbes ternes d'une phrase (hors auxiliaires) : liste des infinitifs trouvés.
List<String> verbesFaiblesDe(String phrase) {
  final sortie = <String>[];
  for (final e in _regVerbes.entries) {
    for (final m in e.value.allMatches(phrase)) {
      if (e.key == 'être' || e.key == 'avoir') {
        // Auxiliaire : suivi (à quelques mots près) d'un participe passé.
        final suite = motsDe(phrase.substring(m.end)).map((w) => w.texte.toLowerCase()).toList();
        var k = 0;
        while (k < suite.length && _entreAuxiliaire.contains(suite[k])) {
          k++;
        }
        if (k < suite.length && suite[k].length > 2 && _participe.hasMatch(suite[k])) continue;
      }
      sortie.add(e.key);
    }
  }
  return sortie;
}

// ------------------------------------------------------------------ dialogues

final _verbeParole = RegExp(
  r'(?<![\p{L}])(dit|dis|disait|dirent|demanda|demandait|répondit|répondait|répliqua|murmura|murmurait|chuchota|cria|criait|'
  r'hurla|lança|souffla|ajouta|reprit|fit|s’exclama|s.exclama|s’écria|s.écria|soupira|grommela|marmonna|observa|remarqua|'
  r'expliqua|poursuivit|continua|protesta|insista|interrompit|coupa|rétorqua|bredouilla|balbutia|articula|annonça|déclara|'
  r'affirma|avoua|admit|conclut|railla|gronda|tonna|ordonna|supplia|plaida|objecta|précisa|rectifia|nota|glissa|lâcha|jeta|'
  r'confia|questionna|s’enquit|s.enquit|rit|sourit|ricana)(?![\p{L}])',
  unicode: true,
  caseSensitive: false,
);

/// Une réplique a une incise si un verbe de parole l'accompagne, ou du récit après les guillemets.
bool aUneIncise(String replique) {
  if (_verbeParole.hasMatch(replique)) return true;
  final fin = replique.lastIndexOf('»');
  return fin >= 0 && _lettreOuChiffre.hasMatch(replique.substring(fin + 1));
}

// ------------------------------------------------------------------ rapport

/// Une scène à analyser.
class SceneAAnalyser {
  const SceneAAnalyser(this.chemin, this.titre, this.markdown, {this.chapitre = ''});
  final String chemin;
  final String titre;
  final String chapitre;
  final String markdown;
}

/// Un endroit du manuscrit : la scène, et un extrait exact pour le retrouver.
class Passage {
  const Passage(this.scene, this.extrait, {this.titre = ''});
  final String scene;
  final String extrait;
  final String titre;
}

/// Une remarque de l'analyse, liée à un passage.
class Constat {
  Constat(this.categorie, this.message, [this.passage]);
  final String categorie;
  final String message;
  final Passage? passage;
}

/// Statistique d'un tic : nombre d'occurrences, fréquence et passages.
class StatTic {
  StatTic(this.tic);
  final Tic tic;
  final List<Passage> passages = [];
  int get nombre => passages.length;
  double frequence(int mots) => mots == 0 ? 0 : nombre * 10000 / mots;
  bool excessif(int mots) => tic.perso ? nombre > 0 : frequence(mots) > tic.habituel && nombre >= 3;

  /// Rapport à la fréquence habituelle (pour classer).
  double rapport(int mots) => tic.habituel == 0 ? nombre.toDouble() : frequence(mots) / tic.habituel;
}

const categorieRepetitions = 'Répétitions';
const categorieTics = 'Tics de langage';
const categorieDebuts = 'Débuts de phrases';
const categorieVerbes = 'Verbes faibles';
const categorieLongues = 'Phrases très longues';
const categorieIncises = 'Dialogues sans incise';
const categoriesStyle = [categorieRepetitions, categorieTics, categorieDebuts, categorieVerbes, categorieLongues, categorieIncises];

class RapportStyle {
  int mots = 0;
  int phrases = 0;
  int repliques = 0;
  int repliquesSansIncise = 0;
  int verbesFaibles = 0;
  final Map<String, int> formesFaibles = {};
  final Map<String, int> premiersMots = {};
  final List<Constat> repetitions = [];
  final Map<String, int> motsRepetes = {};
  final List<StatTic> tics = [];
  final List<Constat> debuts = [];
  final List<Constat> verbes = [];
  final List<Constat> longues = [];
  final List<Constat> incises = [];
  final Map<String, int> expressions = {};

  /// Tics classés, du plus excessif au moins excessif.
  List<StatTic> get ticsClasses => [...tics.where((t) => t.nombre > 0)]
    ..sort((a, b) => a.excessif(mots) != b.excessif(mots) ? (a.excessif(mots) ? -1 : 1) : b.rapport(mots).compareTo(a.rapport(mots)));

  List<StatTic> get ticsExcessifs => [for (final t in ticsClasses) if (t.excessif(mots)) t];

  /// Expressions de trois mots qui reviennent souvent, les plus fréquentes d'abord.
  List<MapEntry<String, int>> get expressionsRepetees =>
      ([...expressions.entries.where((e) => e.value >= 3)]..sort((a, b) => b.value.compareTo(a.value))).take(20).toList();

  /// Nombre de constats par catégorie (pour l'historique et la progression).
  Map<String, int> get resume => {
        categorieRepetitions: repetitions.length,
        categorieTics: ticsExcessifs.fold(0, (s, t) => s + t.nombre),
        categorieDebuts: debuts.length,
        categorieVerbes: verbes.length,
        categorieLongues: longues.length,
        categorieIncises: incises.length,
      };

  /// Tous les constats, pour l'historique et l'export.
  List<Constat> get constats => [
        ...repetitions,
        for (final t in ticsExcessifs)
          for (final p in t.passages) Constat(categorieTics, '« ${t.tic.libelle} »', p),
        ...debuts,
        ...verbes,
        ...longues,
        ...incises,
      ];
}

/// Extrait autour d'une position : quelques mots avant et après, sans changer de ligne.
String extraitAutour(String texte, int debut, int fin, {int avant = 4, int apres = 4}) {
  var a = debut;
  var n = 0;
  while (a > 0 && texte[a - 1] != '\n') {
    if (texte[a - 1] == ' ' && ++n > avant) break;
    a--;
  }
  var b = fin;
  n = 0;
  while (b < texte.length && texte[b] != '\n') {
    if (texte[b] == ' ' && ++n > apres) break;
    b++;
  }
  return texte.substring(a, b).trim();
}

String _debutDe(String phrase, int mots) {
  final m = motsDe(phrase);
  if (m.length <= mots) return phrase;
  return '${phrase.substring(0, m[mots - 1].fin)}…';
}

/// Analyse le style d'un ensemble de scènes.
RapportStyle analyserStyle(List<SceneAAnalyser> scenes, ParametresStyle p) {
  final r = RapportStyle();
  final tics = {for (final t in [...ticsCourants, ...ticsPersonnels(p.ticsPerso)]) t.libelle: StatTic(t)};
  final adverbes = StatTic(const Tic('adverbes en -ment', '', habituelAdverbes));
  for (final sc in scenes) {
    final paragraphes = paragraphesDe(sc.markdown);
    final texte = paragraphes.map((e) => e.texte).join('\n');
    final mots = motsDe(texte);
    r.mots += mots.length;
    Passage passage(String extrait) => Passage(sc.chemin, extrait, titre: sc.titre);

    // Répétitions.
    for (final rep in repetitionsDans(texte, p.distance, mots: mots)) {
      final cle = racine(rep.second.texte);
      r.motsRepetes[cle] = (r.motsRepetes[cle] ?? 0) + 1;
      final memeLigne = !texte.substring(rep.premier.debut, rep.second.fin).contains('\n');
      final extrait = memeLigne && rep.second.fin - rep.premier.debut < 160
          ? extraitAutour(texte, rep.premier.debut, rep.second.fin, avant: 2, apres: 2)
          : extraitAutour(texte, rep.second.debut, rep.second.fin);
      r.repetitions.add(Constat(
        categorieRepetitions,
        '« ${rep.second.texte.toLowerCase()} » répété à ${rep.ecart} mot${rep.ecart > 1 ? 's' : ''} d’intervalle',
        passage(extrait),
      ));
    }

    // Tics.
    for (final st in tics.values) {
      for (final (d, l) in occurrencesTic(texte, st.tic)) {
        st.passages.add(passage(extraitAutour(texte, d, d + l)));
      }
    }
    for (final m in mots) {
      if (estAdverbeEnMent(m.texte)) adverbes.passages.add(passage(extraitAutour(texte, m.debut, m.fin)));
    }

    // Expressions de trois mots.
    for (var i = 0; i + 2 < mots.length; i++) {
      final trois = mots.sublist(i, i + 3);
      if (texte.substring(trois.first.debut, trois.last.fin).contains(RegExp(r'[\n.!?…;:]'))) continue;
      if (!trois.any((m) => motPlein(texte, m))) continue;
      final cle = trois.map((m) => m.texte.toLowerCase()).join(' ');
      r.expressions[cle] = (r.expressions[cle] ?? 0) + 1;
    }

    // Phrases : débuts répétitifs, verbes faibles, longueur.
    final phrases = phrasesDe(paragraphes);
    r.phrases += phrases.length;
    var serie = <Phrase>[];
    void finSerie() {
      if (serie.length >= 3) {
        r.debuts.add(Constat(
          categorieDebuts,
          '${serie.length} phrases de suite commencent par « ${serie.first.premierMot} »',
          passage(_debutDe(serie.first.texte, 8)),
        ));
      }
    }

    for (final ph in phrases) {
      if (!ph.dialogue) {
        final premier = ph.premierMot;
        r.premiersMots[premier] = (r.premiersMots[premier] ?? 0) + 1;
        if (serie.isNotEmpty && serie.first.premierMot == premier) {
          serie.add(ph);
        } else {
          finSerie();
          serie = [ph];
        }
        final faibles = verbesFaiblesDe(ph.texte);
        r.verbesFaibles += faibles.length;
        for (final v in faibles) {
          r.formesFaibles[v] = (r.formesFaibles[v] ?? 0) + 1;
        }
        if (faibles.length >= 3) {
          r.verbes.add(Constat(categorieVerbes, '${faibles.length} verbes ternes (${faibles.toSet().join(', ')})',
              passage(_debutDe(ph.texte, 10))));
        }
      }
      final n = ph.mots;
      if (n >= p.phraseLongue) {
        r.longues.add(Constat(categorieLongues, 'Phrase de $n mots', passage(_debutDe(ph.texte, 10))));
      }
    }
    finSerie();

    // Dialogues sans incise.
    var sansIncise = <Paragraphe>[];
    void finRepliques() {
      if (sansIncise.length >= p.repliques) {
        r.incises.add(Constat(
          categorieIncises,
          '${sansIncise.length} répliques de suite sans incise : le lecteur peut perdre qui parle',
          passage(_debutDe(sansIncise.first.texte, 8)),
        ));
      }
      sansIncise = [];
    }

    for (final par in paragraphes) {
      if (!par.dialogue) {
        finRepliques();
        continue;
      }
      r.repliques++;
      if (aUneIncise(par.texte)) {
        finRepliques();
      } else {
        r.repliquesSansIncise++;
        sansIncise.add(par);
      }
    }
    finRepliques();
  }
  r.tics
    ..addAll(tics.values)
    ..add(adverbes);
  return r;
}
