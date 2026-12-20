// Structures narratives (trois actes, voyage du héros, Flocon, sept points, Save the Cat…),
// arcs de personnages et grille de scène POEDEM.
//
// Fichier du roman (donc synchronisé) : `structure.json`
//   {"structure": "save-the-cat",
//    "notes": {"save-the-cat/catalyseur": "…"},
//    "arcs": [{"id": "…", "personnage": "fiches/personnages/alice.md", "arc": "positif",
//              "notes": {"mensonge": "…"}, "scenes": {"mensonge": "manuscrit/…/scene.md"}}]}
// En-tête des scènes : `etape` (« structure/étape ») et `poedem` ({personnage, objectif…}).
import 'dart:convert';
import 'dart:io';

/// Une étape d'une structure ou d'un arc.
class Etape {
  const Etape(this.id, this.nom, this.description, {this.position, this.questions = const []});
  final String id;
  final String nom;
  final String description;

  /// Place visée dans le roman, de 0 à 1 (null : étape de travail, sans place dans le texte).
  final double? position;

  /// Questions pour guider l'écriture de l'étape.
  final List<String> questions;
}

class StructureNarrative {
  const StructureNarrative(this.id, this.nom, this.auteur, this.resume, this.etapes, {this.methode = false});
  final String id;
  final String nom;
  final String auteur;
  final String resume;
  final List<Etape> etapes;

  /// Méthode de travail (Flocon) : des étapes de préparation, pas des moments du récit.
  final bool methode;

  Etape? etape(String id) => etapes.where((e) => e.id == id).firstOrNull;
}

const structuresNarratives = <StructureNarrative>[
  StructureNarrative(
    'trois-actes',
    'Structure en trois actes',
    'Aristote, Syd Field',
    "Exposition (environ 25 %), confrontation (50 %), résolution (25 %). La plus répandue : "
        "elle sert de squelette à presque toutes les autres.",
    [
      Etape('exposition', 'Exposition', 'Le monde, le héros, ce qui lui manque. Le lecteur doit s\'attacher avant que tout bascule.',
          position: 0, questions: ['Qui est le héros, et que veut-il ?', 'Quel est son quotidien, et qu\'est-ce qui cloche ?']),
      Etape('declencheur', 'Élément déclencheur', 'Un événement rompt l\'équilibre et lance l\'histoire.',
          position: 0.1, questions: ['Qu\'est-ce qui force le héros à sortir de sa routine ?']),
      Etape('premier-noeud', 'Premier nœud (fin de l\'acte I)', 'Le héros s\'engage : il ne peut plus revenir en arrière.',
          position: 0.25, questions: ['Quel choix irréversible fait-il ?', 'Quel est désormais son objectif ?']),
      Etape('complications', 'Complications', 'Obstacles de plus en plus durs ; alliés et adversaires se dévoilent.',
          position: 0.35, questions: ['Qu\'est-ce qui s\'oppose au héros ?', 'Comment les enjeux montent-ils ?']),
      Etape('point-median', 'Point médian', 'Retournement au milieu du livre : une révélation, une victoire trompeuse ou une défaite qui change la donne.',
          position: 0.5, questions: ['Qu\'apprend le héros qui change sa façon d\'agir ?']),
      Etape('crise', 'Crise (deuxième nœud)', 'Le moment le plus sombre : tout semble perdu.',
          position: 0.75, questions: ['Que perd le héros ?', 'Quelle leçon lui reste-t-il à comprendre ?']),
      Etape('climax', 'Climax', 'L\'affrontement final, où le héros met en jeu tout ce qu\'il a appris.',
          position: 0.88, questions: ['Comment le héros affronte-t-il l\'obstacle principal ?']),
      Etape('denouement', 'Dénouement', 'Le nouvel équilibre : ce qui a changé, pour le héros et son monde.',
          position: 0.96, questions: ['À quoi ressemble le monde après l\'histoire ?']),
    ],
  ),
  StructureNarrative(
    'voyage-heros',
    'Le voyage du héros',
    'Joseph Campbell, Christopher Vogler',
    "Douze étapes en trois temps : le monde ordinaire, le monde extraordinaire, le retour. "
        "Idéale pour l'aventure, la fantasy et les récits initiatiques.",
    [
      Etape('monde-ordinaire', 'Le monde ordinaire', 'Le héros dans son quotidien, avec ses manques.', position: 0,
          questions: ['Qu\'est-ce qui lui manque, sans qu\'il le sache ?']),
      Etape('appel', 'L\'appel à l\'aventure', 'Un problème, un défi ou une rencontre lui propose de partir.', position: 0.08),
      Etape('refus', 'Le refus de l\'appel', 'La peur ou le devoir le retiennent.', position: 0.12,
          questions: ['De quoi a-t-il peur ?']),
      Etape('mentor', 'La rencontre du mentor', 'Un guide lui donne un conseil, un objet, du courage.', position: 0.17),
      Etape('seuil', 'Le passage du seuil', 'Il entre dans le monde extraordinaire : plus de retour possible.', position: 0.25),
      Etape('epreuves', 'Épreuves, alliés et ennemis', 'Il apprend les règles du nouveau monde.', position: 0.35,
          questions: ['Qui l\'aide ? Qui le trahit ?']),
      Etape('approche', 'L\'approche de la caverne', 'Préparatifs avant l\'épreuve majeure ; la tension monte.', position: 0.45),
      Etape('epreuve-supreme', 'L\'épreuve suprême', 'Face à sa plus grande peur, le héros frôle la mort (réelle ou symbolique).',
          position: 0.55),
      Etape('recompense', 'La récompense', 'Il obtient ce qu\'il cherchait : trésor, savoir, réconciliation.', position: 0.65),
      Etape('retour', 'Le chemin du retour', 'Les conséquences le rattrapent ; il faut rentrer.', position: 0.75),
      Etape('resurrection', 'La résurrection', 'Dernière épreuve, la plus dure : il prouve qu\'il a changé.', position: 0.87),
      Etape('elixir', 'Le retour avec l\'élixir', 'Il revient transformé, avec de quoi guérir son monde.', position: 0.96),
    ],
  ),
  StructureNarrative(
    'flocon',
    'La méthode Flocon',
    'Randy Ingermanson',
    "Une méthode de préparation : partir d'une phrase et la développer, étape par étape, jusqu'à "
        "la liste des scènes. Chaque étape a sa zone de notes.",
    [
      Etape('phrase', '1. Une phrase', 'Résumez le roman en une phrase de quinze mots au plus, sans noms propres.',
          questions: ['Qui ? Que veut-il ? Qu\'est-ce qui l\'en empêche ?']),
      Etape('paragraphe', '2. Un paragraphe', 'Cinq phrases : la situation, trois catastrophes, la fin.'),
      Etape('personnages', '3. Les personnages', 'Pour chaque personnage important : nom, motivation, but, conflit, épiphanie, résumé en une phrase.',
          questions: ['Astuce : créez une fiche par personnage dans l\'Univers.']),
      Etape('page', '4. Une page', 'Chaque phrase du paragraphe devient un paragraphe : une page en tout.'),
      Etape('fiches', '5. Une page par personnage', 'L\'histoire racontée du point de vue de chaque personnage principal.'),
      Etape('synopsis', '6. Le synopsis', 'Chaque paragraphe de la page devient une page : quatre pages.'),
      Etape('bible', '7. La bible des personnages', 'Fiches complètes : passé, apparence, habitudes, évolution.'),
      Etape('scenes', '8. La liste des scènes', 'À partir du synopsis, une ligne par scène : point de vue, ce qui s\'y passe.',
          questions: ['Astuce : créez les scènes dans le manuscrit et remplissez leur résumé (Plan du roman).']),
      Etape('description', '9. La description des scènes', 'Quelques paragraphes par scène : dialogues clés, conflit, issue.'),
      Etape('premier-jet', '10. Le premier jet', 'Écrire, scène après scène, en suivant le plan.'),
    ],
    methode: true,
  ),
  StructureNarrative(
    'sept-points',
    'La structure en sept points',
    'Dan Wells',
    "On part de la fin (l'état opposé au début), puis on place les deux pivots, les deux pincements "
        "et le point médian. Conseil : écrivez la résolution en premier.",
    [
      Etape('accroche', 'Accroche', 'L\'état de départ, à l\'opposé de la résolution.', position: 0,
          questions: ['Où en est le héros, à l\'opposé de la fin ?']),
      Etape('pivot-1', 'Premier pivot', 'L\'événement qui lance l\'intrigue et fait passer de l\'accroche au conflit.', position: 0.2),
      Etape('pincement-1', 'Premier pincement', 'La pression de l\'adversaire : le héros doit agir.', position: 0.37),
      Etape('point-median', 'Point médian', 'Le héros passe de la réaction à l\'action.', position: 0.5),
      Etape('pincement-2', 'Second pincement', 'Tout va mal : le plan échoue, un allié tombe, le héros est seul.', position: 0.62),
      Etape('pivot-2', 'Second pivot', 'Le héros trouve la dernière pièce : il a ce qu\'il faut pour gagner.', position: 0.78),
      Etape('resolution', 'Résolution', 'L\'aboutissement : tout ce qui précède y mène.', position: 0.95),
    ],
  ),
  StructureNarrative(
    'save-the-cat',
    'Save the Cat',
    'Blake Snyder, Jessica Brody',
    "Quinze « battements » placés à des pourcentages précis du récit. Très efficace pour le rythme.",
    [
      Etape('image-ouverture', 'Image d\'ouverture', 'Un instantané du héros et de son monde avant l\'histoire.', position: 0),
      Etape('theme', 'Thème énoncé', 'Quelqu\'un dit, sans le savoir, la leçon que le héros devra apprendre.', position: 0.05),
      Etape('mise-en-place', 'Mise en place', 'Le héros, ses manques, son entourage, ce qui doit changer.', position: 0.06),
      Etape('catalyseur', 'Catalyseur', 'L\'événement qui bouleverse tout.', position: 0.1),
      Etape('debat', 'Débat', 'Le héros hésite : doit-il y aller ?', position: 0.12),
      Etape('acte-2', 'Passage à l\'acte II', 'Il choisit d\'agir et entre dans un monde nouveau.', position: 0.2),
      Etape('intrigue-b', 'Intrigue secondaire', 'Une relation (amour, amitié, mentor) qui portera le thème.', position: 0.22),
      Etape('promesse', 'Promesse du concept', 'Ce que le lecteur est venu chercher : le cœur ludique de l\'histoire.', position: 0.3),
      Etape('point-median', 'Point médian', 'Fausse victoire ou fausse défaite ; les enjeux montent.', position: 0.5),
      Etape('mechants', 'Les méchants se rapprochent', 'Pressions extérieures et doutes intérieurs s\'accumulent.', position: 0.55),
      Etape('tout-est-perdu', 'Tout est perdu', 'Le point le plus bas ; souvent une « odeur de mort ».', position: 0.75),
      Etape('nuit-noire', 'Nuit noire de l\'âme', 'Le héros touche le fond, puis comprend enfin.', position: 0.77),
      Etape('acte-3', 'Passage à l\'acte III', 'L\'idée qui sauve, née de l\'intrigue principale et de la secondaire.', position: 0.8),
      Etape('final', 'Final', 'Le héros applique la leçon et triomphe ; le monde change.', position: 0.82),
      Etape('image-finale', 'Image finale', 'Le miroir de l\'image d\'ouverture : la preuve du changement.', position: 0.99),
    ],
  ),
  StructureNarrative(
    'quinaire',
    'Le schéma quinaire',
    'Paul Larivaille',
    "Le schéma narratif classique de l'école française, en cinq temps.",
    [
      Etape('situation-initiale', 'Situation initiale', 'Le monde en équilibre : personnages, lieu, époque.', position: 0),
      Etape('perturbateur', 'Élément perturbateur', 'Ce qui rompt l\'équilibre.', position: 0.1),
      Etape('peripeties', 'Péripéties', 'Les actions et rebondissements pour rétablir l\'équilibre.', position: 0.2),
      Etape('resolution', 'Élément de résolution', 'Ce qui met fin aux péripéties.', position: 0.85),
      Etape('situation-finale', 'Situation finale', 'Le nouvel équilibre.', position: 0.95),
    ],
  ),
  StructureNarrative(
    'kishotenketsu',
    'Kishōtenketsu',
    'Tradition chinoise et japonaise',
    "Quatre temps, sans conflit obligatoire : l'intérêt naît d'un rebondissement qui éclaire "
        "autrement ce qui précède.",
    [
      Etape('ki', 'Ki — introduction', 'Les personnages et leur monde.', position: 0),
      Etape('sho', 'Shō — développement', 'L\'histoire s\'approfondit, sans grand changement.', position: 0.25),
      Etape('ten', 'Ten — retournement', 'Un élément inattendu, parfois sans lien apparent.', position: 0.5),
      Etape('ketsu', 'Ketsu — conclusion', 'Les deux fils se rejoignent : le sens apparaît.', position: 0.75),
    ],
  ),
];

StructureNarrative? structureParId(String? id) => structuresNarratives.where((s) => s.id == id).firstOrNull;

/// Nom lisible d'une étape inscrite dans une scène (« save-the-cat/catalyseur » → « Catalyseur »).
String? nomEtape(String? reference) {
  if (reference == null || !reference.contains('/')) return null;
  final [s, e] = [reference.substring(0, reference.indexOf('/')), reference.substring(reference.indexOf('/') + 1)];
  return structureParId(s)?.etape(e)?.nom;
}

/// Types d'arcs de personnage (d'après K. M. Weiland).
const arcsPersonnages = <StructureNarrative>[
  StructureNarrative(
    'positif',
    'Arc positif (transformation)',
    'K. M. Weiland',
    'Le personnage croit un mensonge sur lui-même ou le monde, et finit par embrasser la vérité.',
    [
      Etape('mensonge', 'Le mensonge', 'Ce qu\'il croit à tort, et qui le limite.', position: 0),
      Etape('besoin', 'Désir et besoin', 'Ce qu\'il veut (désir) et ce dont il a vraiment besoin.', position: 0.05),
      Etape('blessure', 'La blessure', 'L\'événement passé qui a fait naître le mensonge.', position: 0.08),
      Etape('premier-pivot', 'Premier pivot', 'Les événements le forcent à quitter sa zone de confort.', position: 0.25),
      Etape('verite-entrevue', 'La vérité entrevue', 'Au milieu, il aperçoit la vérité sans encore l\'accepter.', position: 0.5),
      Etape('crise', 'La crise', 'Le mensonge lui coûte tout : il doit choisir.', position: 0.75),
      Etape('choix', 'Le choix de la vérité', 'Il rejette le mensonge et agit selon la vérité.', position: 0.88),
      Etape('nouveau', 'Le personnage nouveau', 'Ce qu\'il est devenu, montré par ses actes.', position: 0.97),
    ],
  ),
  StructureNarrative(
    'plat',
    'Arc plat (inébranlable)',
    'K. M. Weiland',
    'Le personnage connaît déjà la vérité ; c\'est le monde autour de lui qu\'il change.',
    [
      Etape('verite', 'La vérité', 'Ce que le personnage sait et défend.', position: 0),
      Etape('monde-mensonge', 'Le monde du mensonge', 'L\'entourage vit selon un mensonge.', position: 0.1),
      Etape('epreuve', 'L\'épreuve de la vérité', 'Le monde résiste : le personnage doute, mais tient bon.', position: 0.5),
      Etape('transformation', 'Le monde transformé', 'Les autres personnages changent grâce à lui.', position: 0.9),
    ],
  ),
  StructureNarrative(
    'desillusion',
    'Arc de désillusion',
    'K. M. Weiland',
    'Le personnage découvre une vérité amère : il gagne en lucidité ce qu\'il perd en bonheur.',
    [
      Etape('illusion', 'L\'illusion', 'Ce qu\'il croit, et qui le rend heureux.', position: 0),
      Etape('fissure', 'La fissure', 'Les premiers signes que le monde n\'est pas ce qu\'il croyait.', position: 0.25),
      Etape('revelation', 'La révélation', 'La vérité s\'impose.', position: 0.5),
      Etape('lucidite', 'La lucidité amère', 'Il accepte la vérité, à ses dépens.', position: 0.9),
    ],
  ),
  StructureNarrative(
    'chute',
    'Arc de chute',
    'K. M. Weiland',
    'Le personnage refuse la vérité et s\'enfonce dans le mensonge, jusqu\'à sa perte.',
    [
      Etape('mensonge', 'Le mensonge', 'Ce qu\'il croit déjà, et qui le ronge.', position: 0),
      Etape('refus', 'Le refus', 'On lui montre la vérité ; il la rejette.', position: 0.3),
      Etape('engrenage', 'L\'engrenage', 'Chaque choix l\'enfonce davantage.', position: 0.6),
      Etape('perte', 'La perte', 'Il perd tout, et souvent entraîne les autres.', position: 0.92),
    ],
  ),
  StructureNarrative(
    'corruption',
    'Arc de corruption',
    'K. M. Weiland',
    'Le personnage connaît la vérité, mais choisit le mensonge.',
    [
      Etape('verite', 'La vérité connue', 'Ce qu\'il sait de juste au départ.', position: 0),
      Etape('tentation', 'La tentation', 'Le mensonge lui promet ce qu\'il désire.', position: 0.3),
      Etape('compromission', 'La compromission', 'Il trahit ses valeurs, un pas après l\'autre.', position: 0.6),
      Etape('corruption', 'La corruption', 'Il a embrassé le mensonge.', position: 0.92),
    ],
  ),
];

StructureNarrative? arcParId(String? id) => arcsPersonnages.where((s) => s.id == id).firstOrNull;

/// Grille POEDEM : six questions pour vérifier qu'une scène « travaille ».
const grillePoedem = <(String, String, String)>[
  ('personnage', 'Personnage', 'Qui vit la scène ?'),
  ('objectif', 'Objectif', 'Que veut-il, ici et maintenant ?'),
  ('enjeu', 'Enjeu', 'Que se passe-t-il s\'il échoue ?'),
  ('decision', 'Décision', 'Quel choix fait-il ?'),
  ('emotion', 'Émotion', 'Que ressent-il (et le lecteur) ?'),
  ('manque', 'Manque', 'Qu\'est-ce que la scène ne résout pas encore, qui pousse à lire la suite ?'),
];

/// Nombre de cases POEDEM remplies dans l'en-tête d'une scène.
int casesPoedem(Map<String, dynamic> meta) {
  final p = meta['poedem'];
  if (p is! Map) return 0;
  return grillePoedem.where((c) => '${p[c.$1] ?? ''}'.trim().isNotEmpty).length;
}

/// Un arc suivi pour un personnage.
class ArcSuivi {
  ArcSuivi({required this.id, this.personnage, required this.arc, Map<String, String>? notes, Map<String, String>? scenes})
      : notes = notes ?? {},
        scenes = scenes ?? {};
  final String id;
  String? personnage;
  String arc;
  final Map<String, String> notes;
  final Map<String, String> scenes;

  factory ArcSuivi.lire(Map<String, dynamic> j) => ArcSuivi(
        id: '${j['id'] ?? DateTime.now().microsecondsSinceEpoch}',
        personnage: j['personnage'] as String?,
        arc: '${j['arc'] ?? 'positif'}',
        notes: {for (final e in ((j['notes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        scenes: {for (final e in ((j['scenes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
      );

  Map<String, dynamic> versJson() => {
        'id': id,
        if (personnage != null) 'personnage': personnage,
        'arc': arc,
        if (notes.isNotEmpty) 'notes': notes,
        if (scenes.isNotEmpty) 'scenes': scenes,
      };
}

/// Contenu de `structure.json`.
class StructureRoman {
  StructureRoman({this.structure, Map<String, String>? notes, List<ArcSuivi>? arcs})
      : notes = notes ?? {},
        arcs = arcs ?? [];
  String? structure;
  final Map<String, String> notes;
  final List<ArcSuivi> arcs;

  static const nomFichier = 'structure.json';

  factory StructureRoman.lire(Map<String, dynamic> j) => StructureRoman(
        structure: j['structure'] as String?,
        notes: {for (final e in ((j['notes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        arcs: [for (final a in (j['arcs'] as List?) ?? const []) if (a is Map) ArcSuivi.lire(a.cast<String, dynamic>())],
      );

  Map<String, dynamic> versJson() => {
        if (structure != null) 'structure': structure,
        if (notes.isNotEmpty) 'notes': notes,
        if (arcs.isNotEmpty) 'arcs': [for (final a in arcs) a.versJson()],
      };

  static File _fichier(String racine) => File('$racine${Platform.pathSeparator}$nomFichier');

  static Future<StructureRoman> charger(String racine) async {
    try {
      final f = _fichier(racine);
      if (await f.exists()) return StructureRoman.lire((jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>());
    } catch (_) {}
    return StructureRoman();
  }

  Future<void> enregistrer(String racine) async {
    await _fichier(racine).writeAsString(const JsonEncoder.withIndent('  ').convert(versJson()));
  }
}

/// Place réelle d'une scène dans le roman (0 à 1) : les mots qui la précèdent sur le total.
double placeDansLeRoman(List<int> motsDesScenes, int indice) {
  final total = motsDesScenes.fold<int>(0, (n, m) => n + m);
  if (total == 0) return motsDesScenes.isEmpty ? 0 : indice / motsDesScenes.length;
  return motsDesScenes.take(indice).fold<int>(0, (n, m) => n + m) / total;
}
