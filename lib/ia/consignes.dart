// Consignes (« prompts ») envoyées à l'IA, modifiables par l'utilisateur.
//
// Chaque action de l'assistant (Reformuler, Développer, Corriger…) a une consigne
// par défaut, faite de deux textes : le rôle donné à l'IA (message « système ») et
// la demande elle-même. Ces textes contiennent des variables entre accolades,
// remplacées au moment de l'envoi : {passage}, {style}, {ton}, {format}…
//
// Parties facultatives : [[ … ]] disparaît si une variable qu'il contient est vide
// (par exemple les extraits du manuscrit quand « Imiter mon style » est décoché).
// [[ A || B ]] donne A si toutes ses variables ont une valeur, sinon B.
//
// Deux niveaux de modifications, qui ne gardent que ce qui diffère :
//  - pour tous les romans : <dossier des romans>/_consignes-ia/consignes.json
//    (dans le dossier des romans, donc synchronisé avec le cloud) ;
//  - pour un roman : <roman>/consignes-ia.json (synchronisé avec le roman).
// Le roman l'emporte sur l'application, qui l'emporte sur la consigne par défaut.
// L'utilisateur peut aussi créer ses propres actions (« Passer au présent »…).
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import '../src/rust/api/ia.dart';
import '../stockage.dart';

/// Une variable utilisable dans les consignes.
class VariableIa {
  const VariableIa(this.nom, this.description);
  final String nom;
  final String description;
  String get balise => '{$nom}';
}

const variablesIa = <String, VariableIa>{
  'passage': VariableIa('passage', 'Le texte à traiter (sélection, paragraphe, chapitre…)'),
  'style': VariableIa('style', 'Réglage Style, en minuscules (« littéraire », « poétique »…)'),
  'ton': VariableIa('ton', 'Réglage Ton, en minuscules (« neutre », « dramatique »…)'),
  'format': VariableIa('format', 'Réglage Format, en une phrase (« Écris-le sous forme de scène dialoguée… ») ; vide si « Inchangée »'),
  'longueur': VariableIa('longueur', 'Réglage Longueur, en une phrase (« … environ 180 mots (l\'original en compte 120) »)'),
  'mots': VariableIa('mots', 'Nombre de mots du passage'),
  'mots_cible': VariableIa('mots_cible', 'Nombre de mots voulu (d\'après le réglage Longueur ou les réglages de l\'assistant)'),
  'extraits_style': VariableIa('extraits_style', 'Extraits de votre manuscrit si « Imiter mon style » est coché ; vide sinon'),
  'contexte': VariableIa('contexte', 'Le texte qui précède le passage (Développer)'),
  'demande': VariableIa('demande', 'Ce que vous avez demandé dans la fenêtre (Décrire une image)'),
  'sujet': VariableIa('sujet', 'Nom de la fiche (Décrire une image)'),
  'titre': VariableIa('titre', 'Titre du chapitre ou du roman'),
  'nombre': VariableIa('nombre', 'Nombre de moments clés voulus'),
  'expression': VariableIa('expression', 'Mot ou expression dont on cherche des synonymes'),
  'phrase': VariableIa('phrase', 'Phrase qui contient l\'expression (Synonymes)'),
  'description': VariableIa('description', 'Description prévue du chapitre (Cohérence)'),
  'objectifs': VariableIa('objectifs', 'Objectifs du récit pour le chapitre (Cohérence)'),
  'plan': VariableIa('plan', 'Plan du roman, chapitre par chapitre (cohérence d\'ensemble, synopsis…)'),
};

/// Rôle donné à l'IA dans la plupart des actions.
const roleAuteur = "Tu es un assistant d'écriture pour un romancier francophone. Tu réponds toujours en français, "
    "sans commentaire ni introduction : seulement le texte demandé. Tu respectes les noms propres, "
    "la typographie française (guillemets « », tirets de dialogue) et le temps du récit.";

const _imiterStyle = "[[\n\nVoici des extraits du manuscrit de l'auteur. Imite fidèlement sa voix, son vocabulaire, "
    "la longueur de ses phrases et son rythme :\n<<<\n{extraits_style}\n>>>]]";

const _roleEditeur = "Tu es un éditeur attentif qui relit un manuscrit de roman. Tu réponds en français, de façon brève et concrète.";

const _roleEditeurLitteraire = "Tu es un éditeur littéraire français expérimenté. Tu réponds en français, sans préambule ni commentaire, "
    "dans une langue sobre et vivante, sans inventer d'événement absent du plan.";

/// Consigne d'une action : rôle (message système, facultatif) et demande.
class Consigne {
  const Consigne({required this.systeme, required this.demande});
  final String systeme;
  final String demande;

  factory Consigne.depuisJson(Map j) => Consigne(systeme: '${j['systeme'] ?? ''}', demande: '${j['demande'] ?? ''}');
  Map<String, dynamic> versJson() => {'systeme': systeme, 'demande': demande};

  @override
  bool operator ==(Object other) => other is Consigne && other.systeme == systeme && other.demande == demande;
  @override
  int get hashCode => Object.hash(systeme, demande);
}

/// Une action de l'assistant et sa consigne par défaut.
class ActionConsigne {
  const ActionConsigne({
    required this.id,
    required this.nom,
    required this.description,
    required this.defaut,
    required this.variables,
    this.obligatoires = const ['passage'],
    this.reglages = false,
    this.avertissement,
  });
  final String id;
  final String nom;
  final String description;
  final Consigne defaut;

  /// Variables connues de cette action.
  final List<String> variables;

  /// Variables sans lesquelles l'IA ne reçoit pas ce qu'elle doit traiter.
  final List<String> obligatoires;

  /// L'action utilise les cinq réglages (style, ton, format, longueur, imiter).
  final bool reglages;

  /// Ce que Graphiarium attend de la réponse (à respecter si on modifie la consigne).
  final String? avertissement;
}

const _cinqReglages = ['style', 'ton', 'format', 'longueur', 'mots', 'mots_cible', 'extraits_style'];

const actionsParDefaut = <ActionConsigne>[
  ActionConsigne(
    id: 'reformuler',
    nom: 'Reformuler',
    description: 'Réécrit le passage dans le style et le ton choisis.',
    reglages: true,
    variables: ['passage', ..._cinqReglages],
    defaut: Consigne(
      systeme: roleAuteur + _imiterStyle,
      demande: 'Reformule ce passage dans un style {style}, sur un ton {ton}.[[ {format}]] {longueur} '
          'Garde le sens, les personnages et les événements.\n\nPassage :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'developper',
    nom: 'Développer',
    description: 'Enrichit le passage de détails, de pensées et de gestes.',
    reglages: true,
    variables: ['passage', 'contexte', ..._cinqReglages],
    defaut: Consigne(
      systeme: roleAuteur + _imiterStyle,
      demande: 'Développe ce passage : ajoute des détails sensoriels, les pensées et les gestes des personnages, '
          "sans inventer d'événement qui change l'histoire. {longueur} "
          'Style {style}, ton {ton}.[[ {format}]]'
          '[[\n\nCe qui précède (pour le contexte, à ne pas réécrire) :\n<<<\n{contexte}\n>>>]]'
          '\n\nPassage à développer :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'corriger',
    nom: 'Corriger',
    description: "Corrige l'orthographe, la grammaire et la ponctuation, sans toucher au style.",
    variables: ['passage'],
    defaut: Consigne(
      systeme: roleAuteur,
      demande: "Corrige l'orthographe, la grammaire, la conjugaison et la ponctuation de ce passage. "
          'Ne change ni le style, ni le vocabulaire, ni le sens : seulement les fautes. '
          'Rends le passage corrigé en entier.\n\nPassage :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'synonymes',
    nom: 'Synonymes',
    description: "Propose des synonymes du mot ou de l'expression choisis.",
    variables: ['expression', 'phrase'],
    obligatoires: ['expression'],
    avertissement: 'Graphiarium attend un synonyme par ligne.',
    defaut: Consigne(
      systeme: roleAuteur,
      demande: 'Propose 10 synonymes ou expressions équivalentes de « {expression} », qui conviennent dans cette phrase '
          'et qui sont accordés comme dans la phrase (genre, nombre, temps). Du plus courant au plus littéraire. '
          'Réponds avec un synonyme par ligne, sans numéro, sans tiret, sans explication.\n\n'
          'Phrase :\n<<<\n{phrase}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'decrire_image',
    nom: 'Décrire une image',
    description: "Décrit l'image d'une fiche (portrait, lieu, objet).",
    reglages: true,
    variables: ['demande', 'sujet', ..._cinqReglages],
    obligatoires: [],
    defaut: Consigne(
      systeme: roleAuteur + _imiterStyle,
      demande: "[[Voici ce que l'auteur attend de la description : {demande}||"
          'Décris ce que montre cette image, comme le ferait un romancier qui la prend pour modèle : '
          'apparence, détails marquants, couleurs, lumière, atmosphère.]]'
          '[[\nCette image illustre la fiche « {sujet} » du roman.]]\n'
          'Écris la description en {mots_cible} mots environ, dans un style {style}, sur un ton {ton}.[[ {format}]] '
          "Décris seulement ce qui se voit, sans inventer de nom ni d'histoire, et sans parler de « l'image » ou de « la photo ».",
    ),
  ),
  ActionConsigne(
    id: 'resumer',
    nom: 'Résumer un chapitre',
    description: 'Résumé de chapitre (Assistant IA → Résumés).',
    variables: ['titre', 'passage', 'mots_cible'],
    defaut: Consigne(
      systeme: roleAuteur,
      demande: 'Résume ce chapitre de roman en {mots_cible} mots au plus, au présent, en un seul paragraphe : '
          'qui fait quoi, ce qui change, comment le chapitre se termine.\n\nChapitre « {titre} » :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'moments_cles',
    nom: 'Moments clés',
    description: "Moments clés d'un chapitre.",
    variables: ['titre', 'passage', 'nombre'],
    avertissement: 'Graphiarium attend un moment par ligne, commençant par « - ».',
    defaut: Consigne(
      systeme: roleAuteur,
      demande: "Relève les {nombre} moments clés de ce chapitre, dans l'ordre du récit : "
          'un moment par ligne, commençant par « - », en une phrase courte chacun.\n\n'
          'Chapitre « {titre} » :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'audit_chapitre',
    nom: "Cohérence d'un chapitre",
    description: 'Compare un chapitre à ce qui était prévu et relève ses incohérences.',
    variables: ['titre', 'passage', 'description', 'objectifs'],
    defaut: Consigne(
      systeme: _roleEditeur,
      demande: "Voici un chapitre, avec ce que l'auteur avait prévu.\n"
          'Description prévue : [[{description}||(aucune)]]\n'
          'Objectifs du récit : [[{objectifs}||(aucun)]]\n\n'
          "Indique : 1) si le chapitre réalise la description et les objectifs (ce qui manque, ce qui s'en écarte) ; "
          "2) les incohérences internes (noms, lieux, moments de la journée, objets, personnages qui savent ce qu'ils ne "
          'devraient pas savoir). Liste à puces « - », 8 points au plus. Si tout est cohérent, dis-le en une phrase.\n\n'
          'Chapitre « {titre} » :\n<<<\n{passage}\n>>>',
    ),
  ),
  ActionConsigne(
    id: 'audit_global',
    nom: "Cohérence d'ensemble",
    description: "Relève les incohérences d'un chapitre à l'autre.",
    variables: ['plan'],
    obligatoires: ['plan'],
    defaut: Consigne(
      systeme: _roleEditeur,
      demande: "Voici le plan du roman, chapitre par chapitre (description prévue, objectifs et résumé de ce qui est écrit). "
          "Relève les incohérences d'un chapitre à l'autre (chronologie, personnages, lieux, intrigues abandonnées ou "
          "résolues trop tôt) et les écarts entre ce qui était prévu et ce qui est écrit. Liste à puces « - », en citant "
          'les chapitres concernés, 12 points au plus.\n\n{plan}',
    ),
  ),
  ActionConsigne(
    id: 'synopsis',
    nom: 'Synopsis',
    description: "Synopsis du roman pour une maison d'édition.",
    variables: ['titre', 'plan'],
    obligatoires: ['plan'],
    defaut: Consigne(
      systeme: _roleEditeurLitteraire,
      demande: "Rédige le synopsis du roman « {titre} » à envoyer à une maison d'édition : 500 à 800 mots, "
          "au présent, à la troisième personne, en suivant l'intrigue du début à la fin, fin comprise (un synopsis "
          'dévoile le dénouement). Présente les personnages principaux à leur première apparition. Paragraphes, sans titres.'
          '\n\nPlan du roman, chapitre par chapitre :\n\n{plan}',
    ),
  ),
  ActionConsigne(
    id: 'pitch',
    nom: 'Pitch',
    description: 'Trois pitchs du roman en une phrase.',
    variables: ['titre', 'plan'],
    obligatoires: ['plan'],
    defaut: Consigne(
      systeme: _roleEditeurLitteraire,
      demande: 'Propose trois pitchs du roman « {titre} », chacun en une seule phrase de 35 mots au plus, qui '
          "donne le héros, son but, l'obstacle et l'enjeu. Un par ligne, précédé de « - »."
          '\n\nPlan du roman, chapitre par chapitre :\n\n{plan}',
    ),
  ),
  ActionConsigne(
    id: 'quatrieme',
    nom: 'Quatrième de couverture',
    description: 'Deux textes de quatrième de couverture.',
    variables: ['titre', 'plan'],
    obligatoires: ['plan'],
    avertissement: 'Graphiarium sépare les propositions sur une ligne « *** ».',
    defaut: Consigne(
      systeme: _roleEditeurLitteraire,
      demande: 'Propose deux textes de quatrième de couverture pour le roman « {titre} », de 120 à 180 '
          'mots chacun : accrocheurs, sans dévoiler la fin, terminés par une question ou une phrase qui donne envie de '
          'lire. Sépare les deux textes par une ligne contenant seulement « *** ».'
          '\n\nPlan du roman, chapitre par chapitre :\n\n{plan}',
    ),
  ),
  ActionConsigne(
    id: 'transcrire',
    nom: 'Lire une page photographiée',
    description: "Recopie le texte d'une page de manuscrit (import depuis une image).",
    variables: [],
    obligatoires: [],
    defaut: Consigne(
      systeme: '',
      demande: "Cette image est une page de manuscrit (écrite à la main ou imprimée). Recopie exactement tout le texte, "
          "dans l'ordre de lecture, en gardant les paragraphes. Ne corrige rien, n'ajoute aucun commentaire. "
          'Si un mot est illisible, écris [illisible].',
    ),
  ),
];

ActionConsigne? actionParDefaut(String id) => actionsParDefaut.where((a) => a.id == id).firstOrNull;

/// Action créée par l'utilisateur (bouton de l'éditeur, appliqué au passage choisi).
class ActionPerso {
  ActionPerso({required this.id, required this.nom, required this.consigne, this.reglages = true});
  final String id;
  String nom;
  Consigne consigne;

  /// Proposer les cinq réglages avant de lancer.
  bool reglages;

  factory ActionPerso.depuisJson(Map j) => ActionPerso(
        id: '${j['id']}',
        nom: '${j['nom'] ?? 'Action'}',
        consigne: Consigne.depuisJson(j),
        reglages: j['reglages'] != false,
      );
  Map<String, dynamic> versJson() => {'id': id, 'nom': nom, ...consigne.versJson(), 'reglages': reglages};

  ActionConsigne get commeAction => ActionConsigne(
        id: id,
        nom: nom,
        description: 'Action personnelle',
        defaut: consigne,
        variables: ['passage', 'contexte', ..._cinqReglages],
        reglages: reglages,
      );

  static String nouvelId() => 'perso-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
}

/// Contenu d'un fichier de consignes (application ou roman).
class FichierConsignes {
  final Map<String, Consigne> modifiees = {};
  final List<ActionPerso> actions = [];

  bool get vide => modifiees.isEmpty && actions.isEmpty;

  void lire(Map j) {
    modifiees.clear();
    actions.clear();
    final m = j['consignes'];
    if (m is Map) {
      for (final e in m.entries) {
        if (e.value is Map) modifiees['${e.key}'] = Consigne.depuisJson(e.value as Map);
      }
    }
    final a = j['actions'];
    if (a is List) {
      for (final x in a) {
        if (x is Map && x['id'] != null) actions.add(ActionPerso.depuisJson(x));
      }
    }
  }

  Map<String, dynamic> versJson() => {
        'graphiarium': 'consignes-ia',
        'version': 1,
        'consignes': {for (final e in modifiees.entries) e.key: e.value.versJson()},
        'actions': [for (final a in actions) a.versJson()],
      };
}

/// Niveau où une consigne est modifiée.
enum NiveauConsigne { application, roman }

/// Les consignes en vigueur : celles par défaut, modifiées pour tous les romans
/// ou pour le roman ouvert. Les fichiers sont relus dès qu'ils changent sur le
/// disque (par exemple après une synchronisation).
class ConsignesIa extends ChangeNotifier {
  ConsignesIa._();
  static final ConsignesIa instance = ConsignesIa._();

  static const nomDossier = '_consignes-ia';
  static const nomFichierRoman = 'consignes-ia.json';

  final _cache = <String, (DateTime, FichierConsignes)>{};

  String? get _sep => Platform.pathSeparator;

  /// Fichier des consignes de l'application (dans le dossier des romans).
  String? get cheminApplication {
    final romans = dernierDossierRomans;
    return romans == null ? null : '$romans$_sep$nomDossier${_sep}consignes.json';
  }

  /// Fichier des consignes du roman ouvert.
  String? get cheminRoman {
    final r = Reglages.instance.racineRoman;
    return r == null ? null : '$r$_sep$nomFichierRoman';
  }

  String? chemin(NiveauConsigne n) => n == NiveauConsigne.application ? cheminApplication : cheminRoman;

  FichierConsignes _lire(String? chemin) {
    if (chemin == null) return FichierConsignes();
    try {
      final f = File(chemin);
      if (!f.existsSync()) {
        _cache.remove(chemin);
        return FichierConsignes();
      }
      final date = f.lastModifiedSync();
      final connu = _cache[chemin];
      if (connu != null && connu.$1 == date) return connu.$2;
      final c = FichierConsignes()..lire(jsonDecode(f.readAsStringSync()) as Map);
      _cache[chemin] = (date, c);
      return c;
    } catch (_) {
      return FichierConsignes();
    }
  }

  FichierConsignes fichier(NiveauConsigne n) => _lire(chemin(n));

  Future<void> _ecrire(NiveauConsigne n, FichierConsignes c) async {
    final ch = chemin(n);
    if (ch == null) return;
    final f = File(ch);
    if (c.vide) {
      if (await f.exists()) await f.delete();
      _cache.remove(ch);
    } else {
      await f.parent.create(recursive: true);
      final tmp = File('$ch.tmp');
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(c.versJson()), flush: true);
      await tmp.rename(ch);
      _cache.remove(ch);
    }
    notifyListeners();
  }

  /// Toutes les actions : celles de Graphiarium, puis celles de l'utilisateur
  /// (de l'application, puis du roman ouvert).
  List<ActionConsigne> get actions => [...actionsParDefaut, for (final a in actionsPerso) a.commeAction];

  /// Actions de l'utilisateur (application puis roman ouvert ; le roman l'emporte à identifiant égal).
  List<ActionPerso> get actionsPerso {
    final roman = fichier(NiveauConsigne.roman).actions;
    return [
      for (final a in fichier(NiveauConsigne.application).actions)
        if (!roman.any((r) => r.id == a.id)) a,
      ...roman,
    ];
  }

  /// Niveau où une action personnelle est rangée.
  NiveauConsigne? niveauDeAction(String id) {
    if (fichier(NiveauConsigne.roman).actions.any((a) => a.id == id)) return NiveauConsigne.roman;
    if (fichier(NiveauConsigne.application).actions.any((a) => a.id == id)) return NiveauConsigne.application;
    return null;
  }

  /// Consigne par défaut d'une action (pour une action personnelle : sa consigne au niveau où elle est rangée).
  Consigne? defaut(String id) => actionParDefaut(id)?.defaut ?? actionsPerso.where((a) => a.id == id).firstOrNull?.consigne;

  /// Consigne en vigueur à un niveau : celle du roman (si [n] est roman), sinon celle
  /// de l'application, sinon celle par défaut.
  Consigne? effective(String id, {NiveauConsigne n = NiveauConsigne.roman}) {
    if (n == NiveauConsigne.roman) {
      final r = fichier(NiveauConsigne.roman).modifiees[id];
      if (r != null) return r;
    }
    return fichier(NiveauConsigne.application).modifiees[id] ?? defaut(id);
  }

  /// Consigne de référence d'un niveau (ce qu'on retrouve en rétablissant à ce niveau).
  Consigne? reference(String id, NiveauConsigne n) =>
      n == NiveauConsigne.roman ? effective(id, n: NiveauConsigne.application) : defaut(id);

  /// La consigne est modifiée à ce niveau.
  bool modifiee(String id, NiveauConsigne n) => fichier(n).modifiees.containsKey(id);

  /// Enregistre une consigne modifiée (null, ou identique à la référence : rétablit).
  Future<void> modifier(String id, NiveauConsigne n, Consigne? c) async {
    final f = fichier(n);
    if (c == null || c == reference(id, n)) {
      f.modifiees.remove(id);
    } else {
      f.modifiees[id] = c;
    }
    await _ecrire(n, f);
  }

  /// Rétablit toutes les consignes d'un niveau (les actions personnelles restent).
  Future<void> toutRetablir(NiveauConsigne n) async {
    final f = fichier(n);
    f.modifiees.clear();
    await _ecrire(n, f);
  }

  Future<void> enregistrerAction(ActionPerso a, NiveauConsigne n) async {
    final f = fichier(n);
    final i = f.actions.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      f.actions[i] = a;
    } else {
      f.actions.add(a);
    }
    await _ecrire(n, f);
  }

  Future<void> supprimerAction(String id) async {
    for (final n in NiveauConsigne.values) {
      final f = fichier(n);
      if (f.actions.any((a) => a.id == id) || f.modifiees.containsKey(id)) {
        f.actions.removeWhere((a) => a.id == id);
        f.modifiees.remove(id);
        await _ecrire(n, f);
      }
    }
  }

  /// Texte d'export des consignes d'un niveau.
  String exporter(NiveauConsigne n) => const JsonEncoder.withIndent('  ').convert(fichier(n).versJson());

  /// Importe des consignes (elles remplacent celles du même nom ; les autres restent).
  /// Renvoie le nombre de consignes et d'actions importées.
  Future<int> importer(String texte, NiveauConsigne n) async {
    final j = jsonDecode(texte);
    if (j is! Map || (j['consignes'] == null && j['actions'] == null)) {
      throw const FormatException("Ce fichier ne contient pas de consignes de Graphiarium.");
    }
    final lu = FichierConsignes()..lire(j);
    final f = fichier(n);
    f.modifiees.addAll(lu.modifiees);
    for (final a in lu.actions) {
      f.actions.removeWhere((x) => x.id == a.id);
      f.actions.add(a);
    }
    await _ecrire(n, f);
    return lu.modifiees.length + lu.actions.length;
  }

  /// Messages à envoyer pour une action, avec les valeurs des variables.
  List<MessageIa> messages(String id, Map<String, String> valeurs) {
    final c = effective(id) ?? const Consigne(systeme: '', demande: '');
    return messagesDe(c, valeurs);
  }
}

/// Messages d'une consigne remplie.
List<MessageIa> messagesDe(Consigne c, Map<String, String> valeurs) {
  final sys = remplirConsigne(c.systeme, valeurs).trim();
  return [
    if (sys.isNotEmpty) MessageIa(role: 'system', contenu: sys),
    MessageIa(role: 'user', contenu: remplirConsigne(c.demande, valeurs)),
  ];
}

final _variable = RegExp(r'\{([a-z_]+)\}');

/// Remplace les variables d'une consigne. Parties facultatives : « [[…]] » disparaît
/// si l'une de ses variables est vide ; « [[A||B]] » donne A si toutes les variables
/// de A ont une valeur, sinon B. Une variable inconnue reste telle quelle.
String remplirConsigne(String modele, Map<String, String> valeurs) {
  String variables(String t) => t.replaceAllMapped(_variable, (m) => valeurs[m[1]!] ?? m[0]!);
  bool complet(String t) => _variable.allMatches(t).every((m) => !valeurs.containsKey(m[1]) || valeurs[m[1]]!.trim().isNotEmpty);
  final sortie = StringBuffer();
  var i = 0;
  while (i < modele.length) {
    final debut = modele.indexOf('[[', i);
    if (debut < 0) break;
    final fin = modele.indexOf(']]', debut + 2);
    if (fin < 0) break;
    sortie.write(variables(modele.substring(i, debut)));
    final dedans = modele.substring(debut + 2, fin);
    final sep = dedans.indexOf('||');
    final (oui, non) = sep < 0 ? (dedans, '') : (dedans.substring(0, sep), dedans.substring(sep + 2));
    sortie.write(variables(complet(oui) ? oui : non));
    i = fin + 2;
  }
  sortie.write(variables(modele.substring(i)));
  return sortie.toString();
}

/// Variables d'une consigne (dans l'ordre, sans doublon).
List<String> variablesDe(Consigne c) =>
    {for (final m in _variable.allMatches('${c.systeme}\n${c.demande}')) m[1]!}.toList();

/// Différences mot à mot entre deux textes : (texte, 0 = commun, -1 = retiré, 1 = ajouté).
List<(String, int)> differences(String avant, String apres) {
  final a = RegExp(r'\s+|[^\s]+').allMatches(avant).map((m) => m[0]!).toList();
  final b = RegExp(r'\s+|[^\s]+').allMatches(apres).map((m) => m[0]!).toList();
  // Plus longue sous-suite commune (textes courts : tableau complet).
  if (a.length * b.length > 4000000) return [(avant, -1), (apres, 1)];
  final l = List.generate(a.length + 1, (_) => List<int>.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      l[i][j] = a[i] == b[j] ? l[i + 1][j + 1] + 1 : (l[i + 1][j] >= l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
    }
  }
  final sortie = <(String, int)>[];
  void ajouter(String t, int genre) {
    if (sortie.isNotEmpty && sortie.last.$2 == genre) {
      sortie[sortie.length - 1] = (sortie.last.$1 + t, genre);
    } else {
      sortie.add((t, genre));
    }
  }

  var i = 0, j = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      ajouter(a[i], 0);
      i++;
      j++;
    } else if (l[i + 1][j] >= l[i][j + 1]) {
      ajouter(a[i++], -1);
    } else {
      ajouter(b[j++], 1);
    }
  }
  while (i < a.length) {
    ajouter(a[i++], -1);
  }
  while (j < b.length) {
    ajouter(b[j++], 1);
  }
  return sortie;
}
