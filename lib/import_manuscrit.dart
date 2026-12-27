// Import d'un manuscrit structuré (Word .docx, LibreOffice .odt, Markdown).
//
// 1. Lecture : chaque format donne une liste de paragraphes (titres avec leur niveau,
//    séparateurs, sauts de page, images, commentaires, notes de bas de page), le texte
//    étant déjà en Markdown (gras, italique, souligné, barré).
// 2. Découpage ([decouper]) : une liste plate de « sections » (regroupement, chapitre,
//    scène), d'après les styles de titre s'il y en a, sinon d'après les motifs courants
//    (« Chapitre 3 », « CHAPITRE III », « 3. », « Partie II », ligne courte en
//    majuscules, ⁂ / *** / ~, sauts de page).
// 3. Aperçu : l'auteur corrige le plan (fusionner, couper, renommer, changer de niveau,
//    hors récit) ; les opérations sont des méthodes de [ManuscritImporte].
// 4. Création ([creerRomanImporte], [ajouterAuRoman]) selon la structure choisie.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'commentaires.dart';
import 'reglages.dart';
import 'src/rust/api/projet.dart';
import 'stockage.dart';
import 'typographie.dart';

/// Extensions acceptées par l'import d'un manuscrit.
const extensionsManuscrit = ['docx', 'odt', 'md', 'markdown'];

/// Les mêmes, sous la forme demandée par iOS (déclarés aussi dans ios/Runner/Info.plist).
const typesIosManuscrit = [
  'org.openxmlformats.wordprocessingml.document',
  'org.oasis-open.opendocument.text',
  'net.daringfireball.markdown',
];

/// Commentaire de relecture trouvé dans le document (Word, LibreOffice).
class CommentaireImporte {
  CommentaireImporte(this.extrait, this.texte);
  final String extrait;
  final String texte;
}

/// Un paragraphe du document lu : un titre (niveau 1, 2…), un séparateur de scènes,
/// ou du texte (en Markdown). [sautDePage] : il commence une nouvelle page.
class Paragraphe {
  Paragraphe(this.texte, {this.titre = 0, this.separateur = false, this.sautDePage = false, List<CommentaireImporte>? commentaires})
      : commentaires = commentaires ?? [];
  final String texte;
  final int titre;
  final bool separateur;
  bool sautDePage;
  final List<CommentaireImporte> commentaires;
}

/// Un paragraphe de texte d'une section, avec ses commentaires.
class Bloc {
  Bloc(this.texte, [List<CommentaireImporte>? commentaires]) : commentaires = commentaires ?? [];
  final String texte;
  final List<CommentaireImporte> commentaires;
}

enum GenreSection { groupe, chapitre, scene }

/// Morceau du plan : un regroupement (partie, livre…), un chapitre ou une scène, avec
/// le texte qui le suit jusqu'au morceau suivant.
class Section {
  Section(this.genre, this.titre, {this.profondeur = 0, this.horsRecit = false, List<Bloc>? blocs}) : blocs = blocs ?? [];
  GenreSection genre;

  /// Vide : titre automatique (« Scène 2 », « Chapitre 3 »).
  String titre;

  /// Profondeur d'un regroupement (0 : le plus grand).
  int profondeur;
  bool horsRecit;
  final List<Bloc> blocs;

  int get mots => blocs.fold(0, (n, b) => n + compterMots(b.texte));

  /// Début du texte, pour l'aperçu.
  String get debut {
    final t = blocs.map((b) => texteSimple(b.texte)).where((t) => t.isNotEmpty).join(' ');
    return t.length > 160 ? '${t.substring(0, 160)}…' : t;
  }
}

class SceneImportee {
  SceneImportee(this.titre);
  String titre;
  final blocs = <Bloc>[];
  String get corps => blocs.map((b) => b.texte).join('\n\n').trim();
}

class ChapitreImporte {
  ChapitreImporte(this.titre, {this.horsRecit = false, this.groupes = const []});
  String titre;
  bool horsRecit;

  /// Regroupements qui le contiennent, du plus grand au plus petit (titres).
  final List<String> groupes;
  final scenes = <SceneImportee>[];
}

class ManuscritImporte {
  ManuscritImporte(this.titre, this.sections, {Map<String, List<int>>? images}) : images = images ?? {};
  String titre;
  final List<Section> sections;

  /// Images du document : nom (« image1.png ») → octets. Le texte les appelle par
  /// `![légende](import:image1.png){fiche=}`.
  final Map<String, List<int>> images;

  bool get avecScenes => sections.any((s) => s.genre == GenreSection.scene);
  bool get avecGroupes => sections.any((s) => s.genre == GenreSection.groupe);
  int get nombreChapitres => sections.where((s) => s.genre == GenreSection.chapitre).length;
  int get mots => sections.fold(0, (n, s) => n + s.mots);

  /// Nombre de niveaux de regroupement trouvés.
  int get niveauxGroupes =>
      sections.where((s) => s.genre == GenreSection.groupe).fold(0, (n, s) => s.profondeur + 1 > n ? s.profondeur + 1 : n);

  /// Le texte d'un chapitre suivi de scènes forme sa première scène : elle est rendue
  /// visible (et corrigeable) dans le plan, comme les autres.
  void normaliser() {
    for (var i = sections.length - 2; i >= 0; i--) {
      final s = sections[i];
      if (s.genre == GenreSection.chapitre && s.blocs.isNotEmpty && sections[i + 1].genre == GenreSection.scene) {
        sections.insert(i + 1, Section(GenreSection.scene, '', blocs: [...s.blocs]));
        s.blocs.clear();
      }
    }
  }

  // ---------------------------------------------------------------- corrections du plan

  /// Réunit la section [i] à celle qui la précède (son texte va à la fin de la précédente).
  void fusionner(int i) {
    if (i <= 0 || i >= sections.length) return;
    sections[i - 1].blocs.addAll(sections[i].blocs);
    sections.removeAt(i);
    normaliser();
  }

  /// Coupe la section [i] avant son bloc [bloc] : le reste devient une nouvelle section.
  void couper(int i, int bloc, GenreSection genre, {String titre = ''}) {
    final s = sections[i];
    if (bloc <= 0 || bloc >= s.blocs.length) return;
    final reste = s.blocs.sublist(bloc);
    s.blocs.removeRange(bloc, s.blocs.length);
    sections.insert(i + 1, Section(genre, titre, blocs: reste, horsRecit: genre == GenreSection.chapitre && estHorsRecit(titre)));
    normaliser();
  }

  void changerGenre(int i, GenreSection genre) {
    final s = sections[i];
    s.genre = genre;
    if (genre != GenreSection.chapitre) s.horsRecit = false;
    if (genre == GenreSection.groupe) s.profondeur = 0;
    normaliser();
  }

  // ---------------------------------------------------------------- vue selon la structure

  /// Chapitres et scènes à créer pour la structure [structure] :
  /// - regroupements au-delà de ceux de la structure : leur titre est ignoré ;
  /// - structure sans scènes : les scènes d'un chapitre sont réunies, séparées par ⁂ ;
  /// - chapitre hors récit : un seul texte.
  List<ChapitreImporte> chapitres(Niveaux structure) {
    final nbGroupes = regroupements(structure).length;
    final avecScenes = !sansScenes(structure);
    final sortie = <ChapitreImporte>[];
    var chemin = <String>[];
    ChapitreImporte? courant;

    ChapitreImporte chapitre() => courant ??= (sortie..add(ChapitreImporte('Début', groupes: [...chemin]))).last;

    void ajouterScene(String titre, List<Bloc> blocs, {bool forcer = false}) {
      final c = chapitre();
      if (c.scenes.isEmpty || (avecScenes && !c.horsRecit && forcer)) {
        c.scenes.add(SceneImportee(avecScenes && !c.horsRecit ? titre : ''));
      } else if (forcer && blocs.isNotEmpty && c.scenes.last.blocs.isNotEmpty) {
        c.scenes.last.blocs.add(Bloc('---'));
      }
      c.scenes.last.blocs.addAll(blocs);
    }

    for (final s in sections) {
      switch (s.genre) {
        case GenreSection.groupe:
          if (s.profondeur < nbGroupes) {
            chemin = [...chemin.take(s.profondeur), s.titre.isEmpty ? 'Partie' : s.titre];
            courant = null;
            if (s.blocs.isNotEmpty) {
              // Texte sous le titre de la partie (épigraphe…) : une page hors récit.
              courant = ChapitreImporte(s.titre.isEmpty ? 'Ouverture' : s.titre, horsRecit: true, groupes: [...chemin]);
              sortie.add(courant!);
              ajouterScene('', s.blocs);
              courant = null;
            }
          } else if (s.blocs.isNotEmpty) {
            ajouterScene('', s.blocs);
          }
        case GenreSection.chapitre:
          courant = ChapitreImporte(s.titre, horsRecit: s.horsRecit, groupes: [...chemin]);
          sortie.add(courant!);
          if (s.blocs.isNotEmpty) ajouterScene('', s.blocs);
        case GenreSection.scene:
          ajouterScene(s.titre, s.blocs, forcer: true);
      }
    }
    for (final (i, c) in sortie.indexed) {
      if (c.titre.isEmpty) c.titre = 'Chapitre ${i + 1}';
      c.scenes.removeWhere((s) => s.blocs.isEmpty && c.scenes.length > 1);
      if (c.scenes.isEmpty) c.scenes.add(SceneImportee(''));
      for (final (j, s) in c.scenes.indexed) {
        if (s.titre.isEmpty) s.titre = c.scenes.length == 1 ? c.titre : 'Scène ${j + 1}';
      }
    }
    sortie.removeWhere((c) => c.titre == 'Début' && c.scenes.every((s) => s.blocs.isEmpty));
    return sortie;
  }
}

int compterMots(String t) => RegExp(r"[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*", unicode: true).allMatches(texteSimple(t)).length;

/// Texte sans marques Markdown (pour l'aperçu et les comparaisons).
String texteSimple(String t) => t
    .replaceAll(RegExp(r'^!\[[^\]]*\]\([^)]*\)(\{[^}]*\})?$', multiLine: true), '[image]')
    .replaceAll(RegExp(r'\^\[(?:\\.|[^\]\\])*\]'), '')
    .replaceAll(RegExp(r'</?u>'), '')
    .replaceAll(RegExp(r'\\([*_~=\\#])'), r'$1')
    .replaceAllMapped(RegExp(r'(\*\*|\*|~~|==)(.+?)\1'), (m) => m[2]!)
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _separateur = RegExp(r'^\s*(⁂|\*\s*\*\s*\*[\s*]*|#{1,3}|~+|-{3,}|_{3,}|§|❦|\*|•\s*•\s*•|o\s+o\s+o)\s*$');
final _horsRecit = RegExp(
    r"^\s*(prologue|[ée]pilogue|d[ée]dicace|remerciements?|pr[ée]face|avant-propos|postface|note de l['’]auteur|notes de l['’]auteur|du m[êe]me auteur|exergue)\b",
    caseSensitive: false);
final _ligneChapitre = RegExp(
    r"^\s*(chapitre|chap\.|prologue|[ée]pilogue|d[ée]dicace|remerciements?|pr[ée]face|avant-propos|postface|note de l['’]auteur|interlude)\b.{0,70}$",
    caseSensitive: false);
final _ligneGroupe = RegExp(
    r'^\s*((partie|livre|tome|acte|volume)\s+([0-9]+|[IVXLCDM]+|premi[eè]re?|second[e]?|deuxi[eè]me|troisi[eè]me|quatri[eè]me|cinqui[eè]me|un|deux|trois|quatre|cinq)\b.{0,60}|(premi[eè]re|deuxi[eè]me|seconde|troisi[eè]me|quatri[eè]me|cinqui[eè]me|derni[eè]re)\s+partie\b.{0,60})$',
    caseSensitive: false);
final _numeroSeul = RegExp(r'^\s*([0-9]{1,3}|[IVXLC]{1,7})\s*[.)–—-]?\s*$');

/// Vrai pour un chapitre qui se classe « hors récit » (prologue, dédicace…).
bool estHorsRecit(String titre) => _horsRecit.hasMatch(titre);

String _echapper(String t) => t.replaceAllMapped(RegExp(r'([*_~=\\])'), (m) => '\\${m[1]}');

/// Entoure un morceau de texte de sa mise en forme Markdown (les espaces restent dehors).
String _forme(String t, {bool gras = false, bool italique = false, bool souligne = false, bool barre = false}) {
  if (t.trim().isEmpty) return t;
  final debut = RegExp(r'^\s*').firstMatch(t)![0]!;
  final fin = RegExp(r'\s*$').firstMatch(t)![0]!;
  var c = _echapper(t.trim());
  if (barre) c = '~~$c~~';
  if (souligne) c = '<u>$c</u>';
  if (italique) c = '*$c*';
  if (gras) c = '**$c**';
  return '$debut$c$fin';
}

/// Note de bas de page au format Markdown (Graphiarium : `^[texte]`).
String _note(String t) {
  final n = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  return n.isEmpty ? '' : '^[${n.replaceAllMapped(RegExp(r'([\\\[\]])'), (m) => '\\${m[1]}')}]';
}

String _image(String nom, String legende) => '![${legende.replaceAll(RegExp(r'[\]\n]'), ' ').trim()}](import:$nom){fiche=}';

/// Ajoute à la fin de [sortie] les images trouvées dans un paragraphe, en paragraphes à part.
void _ajouterImages(List<Paragraphe> sortie, List<String> images) {
  for (final i in images) {
    sortie.add(Paragraphe(i));
  }
}

/// Une ligne de texte trop longue pour être un titre, ou finie par une ponctuation de phrase.
bool _ligneCourte(String t, {int max = 70}) {
  final s = texteSimple(t);
  return s.isNotEmpty && s.length <= max && !RegExp(r'[.,;:!?…»"]$').hasMatch(s) || RegExp(r'^\s*[0-9IVXLC]+\.$').hasMatch(s);
}

// ------------------------------------------------------------------ Word (.docx)

bool _actif(XmlElement? rPr, String nom) {
  final e = rPr?.getElement('w:$nom');
  if (e == null) return false;
  final v = e.getAttribute('w:val') ?? e.getAttribute('val');
  return v == null || !(v == '0' || v == 'false' || v == 'none');
}

/// Lit un document Word. [images] reçoit les images du document (nom → octets).
List<Paragraphe> lireDocx(List<int> octets, [Map<String, List<int>>? images]) {
  final zip = ZipDecoder().decodeBytes(octets);
  String? lire(String nom) {
    final f = zip.findFile(nom);
    return f == null ? null : utf8.decode(f.content, allowMalformed: true);
  }

  // Niveau de titre de chaque style (par son nom « heading 1 », « Titre 1 », « Title »).
  final niveaux = <String, int>{};
  final sautsAvant = <String>{};
  final styles = lire('word/styles.xml');
  if (styles != null) {
    for (final s in XmlDocument.parse(styles).findAllElements('w:style')) {
      final id = s.getAttribute('w:styleId') ?? '';
      final nom = (s.getElement('w:name')?.getAttribute('w:val') ?? id).toLowerCase();
      final pPr = s.getElement('w:pPr');
      final niveau = pPr?.getElement('w:outlineLvl')?.getAttribute('w:val');
      if (pPr?.getElement('w:pageBreakBefore') != null) sautsAvant.add(id);
      final m = RegExp(r'(heading|titre|überschrift|titolo|título)\s*(\d)').firstMatch(nom);
      if (m != null) {
        niveaux[id] = int.parse(m[2]!) + 1;
      } else if (nom == 'title' || nom == 'titre') {
        // Le style « Titre » (du livre) passe au-dessus de « Titre 1 ».
        niveaux[id] = 1;
      } else if (niveau != null && (int.tryParse(niveau) ?? 9) < 9) {
        niveaux[id] = (int.tryParse(niveau) ?? 8) + 2;
      }
    }
  }

  // Liens vers les images (word/_rels/document.xml.rels).
  final cibles = <String, String>{};
  final rels = lire('word/_rels/document.xml.rels');
  if (rels != null) {
    for (final r in XmlDocument.parse(rels).findAllElements('Relationship')) {
      cibles[r.getAttribute('Id') ?? ''] = r.getAttribute('Target') ?? '';
    }
  }
  String? image(String? id) {
    final cible = cibles[id ?? ''];
    if (cible == null || images == null) return null;
    final chemin = cible.startsWith('/') ? cible.substring(1) : 'word/${cible.replaceFirst(RegExp(r'^\./'), '')}';
    final f = zip.findFile(chemin);
    if (f == null) return null;
    final nom = chemin.split('/').last;
    images[nom] = f.content;
    return nom;
  }

  // Commentaires et notes de bas de page.
  String texteDe(XmlElement e) => [
        for (final p in e.findAllElements('w:p')) [for (final t in p.findAllElements('w:t')) t.innerText].join(),
      ].where((t) => t.trim().isNotEmpty).join(' ');
  final remarques = <String, String>{};
  final com = lire('word/comments.xml');
  if (com != null) {
    for (final c in XmlDocument.parse(com).findAllElements('w:comment')) {
      remarques[c.getAttribute('w:id') ?? ''] = texteDe(c);
    }
  }
  final notes = <String, String>{};
  for (final (fichier, balise) in [('word/footnotes.xml', 'w:footnote'), ('word/endnotes.xml', 'w:endnote')]) {
    final x = lire(fichier);
    if (x == null) continue;
    for (final n in XmlDocument.parse(x).findAllElements(balise)) {
      notes['$balise:${n.getAttribute('w:id')}'] = texteDe(n);
    }
  }

  final doc = XmlDocument.parse(lire('word/document.xml') ?? '<w:document/>');
  final sortie = <Paragraphe>[];
  var sautEnAttente = false;
  // Commentaires ouverts : id → texte couvert (brut).
  final ouverts = <String, StringBuffer>{};
  for (final p in doc.findAllElements('w:p')) {
    if (p.ancestors.whereType<XmlElement>().any((a) => a.name.qualified == 'w:txbxContent')) continue;
    final pPr = p.getElement('w:pPr');
    final style = pPr?.getElement('w:pStyle')?.getAttribute('w:val') ?? '';
    var saut = sautEnAttente || pPr?.getElement('w:pageBreakBefore') != null || sautsAvant.contains(style);
    sautEnAttente = false;
    final b = StringBuffer();
    final brut = StringBuffer();
    final imgs = <String>[];
    final commentaires = <CommentaireImporte>[];
    for (final e in p.descendants.whereType<XmlElement>()) {
      switch (e.name.qualified) {
        case 'w:commentRangeStart':
          ouverts[e.getAttribute('w:id') ?? ''] = StringBuffer();
        case 'w:commentRangeEnd':
          final id = e.getAttribute('w:id') ?? '';
          final couvert = ouverts.remove(id)?.toString().trim() ?? '';
          final texte = remarques[id];
          if (texte != null && texte.isNotEmpty) {
            commentaires.add(CommentaireImporte(couvert.isNotEmpty ? couvert : brut.toString().trim(), texte));
          }
        case 'w:r':
          if (e.ancestors.whereType<XmlElement>().any((a) => a.name.qualified == 'w:del')) continue;
          final rPr = e.getElement('w:rPr');
          final t = StringBuffer();
          void vider() {
            if (t.isEmpty) return;
            for (final o in ouverts.values) {
              o.write(t);
            }
            brut.write(t);
            b.write(_forme(t.toString(),
                gras: _actif(rPr, 'b'), italique: _actif(rPr, 'i'), souligne: _actif(rPr, 'u'), barre: _actif(rPr, 'strike')));
            t.clear();
          }

          for (final c in e.childElements) {
            switch (c.name.local) {
              case 't':
                t.write(c.innerText);
              case 'tab':
                t.write(' ');
              case 'br':
                if (c.getAttribute('w:type') == 'page') {
                  // Saut de page en fin de paragraphe : il vaut pour le suivant.
                  sautEnAttente = true;
                } else {
                  t.write('\n');
                }
              case 'cr':
                t.write('\n');
              case 'footnoteReference':
                vider();
                b.write(_note(notes['w:footnote:${c.getAttribute('w:id')}'] ?? ''));
              case 'endnoteReference':
                vider();
                b.write(_note(notes['w:endnote:${c.getAttribute('w:id')}'] ?? ''));
              case 'drawing' || 'pict' || 'object':
                for (final blip in [...c.findAllElements('a:blip'), ...c.findAllElements('v:imagedata')]) {
                  final nom = image(blip.getAttribute('r:embed') ?? blip.getAttribute('r:id'));
                  final alt = c.findAllElements('wp:docPr').firstOrNull?.getAttribute('descr') ?? '';
                  if (nom != null) imgs.add(_image(nom, alt));
                }
            }
          }
          vider();
      }
    }
    // Commentaire encore ouvert à la fin du paragraphe : il porte sur ce qui en a été lu.
    for (final e in ouverts.entries.toList()) {
      final texte = remarques[e.key];
      final couvert = e.value.toString().trim();
      if (texte != null && texte.isNotEmpty && couvert.isNotEmpty) {
        commentaires.add(CommentaireImporte(couvert, texte));
        ouverts.remove(e.key);
      }
    }
    final texte = b.toString().replaceAll('\n', '  \n');
    final niveau = niveaux[style] ?? 0;
    sortie.add(Paragraphe(niveau > 0 ? texteSimple(texte) : texte,
        titre: niveau, sautDePage: saut, commentaires: commentaires));
    _ajouterImages(sortie, imgs);
    if (pPr?.getElement('w:sectPr') != null) sautEnAttente = true;
  }
  return sortie;
}

// ------------------------------------------------------------------ LibreOffice (.odt)

typedef _Formes = ({bool g, bool i, bool u, bool b});

List<Paragraphe> lireOdt(List<int> octets, [Map<String, List<int>>? images]) {
  final zip = ZipDecoder().decodeBytes(octets);
  final contenu = zip.findFile('content.xml');
  if (contenu == null) return [];
  final doc = XmlDocument.parse(utf8.decode(contenu.content, allowMalformed: true));
  final stylesFichier = zip.findFile('styles.xml');
  final stylesDoc = stylesFichier == null ? null : XmlDocument.parse(utf8.decode(stylesFichier.content, allowMalformed: true));

  // Styles : gras, italique, souligné, barré ; sauts de page avant ; niveau de plan.
  final formes = <String, _Formes>{};
  final sautsAvant = <String>{};
  final niveauxStyle = <String, int>{};
  final parents = <String, String>{};
  for (final d in [?stylesDoc, doc]) {
    for (final s in d.findAllElements('style:style')) {
      final nom = s.getAttribute('style:name') ?? '';
      final parent = s.getAttribute('style:parent-style-name');
      if (parent != null) parents[nom] = parent;
      final niveau = int.tryParse(s.getAttribute('style:default-outline-level') ?? '');
      if (niveau != null && niveau > 0) niveauxStyle[nom] = niveau;
      final pp = s.getElement('style:paragraph-properties');
      if (pp?.getAttribute('fo:break-before') == 'page') sautsAvant.add(nom);
      final tp = s.getElement('style:text-properties');
      if (tp == null) continue;
      final souligne = tp.getAttribute('style:text-underline-style');
      final barre = tp.getAttribute('style:text-line-through-style');
      formes[nom] = (
        g: tp.getAttribute('fo:font-weight') == 'bold',
        i: tp.getAttribute('fo:font-style') == 'italic',
        u: souligne != null && souligne != 'none',
        b: barre != null && barre != 'none',
      );
    }
  }
  // Niveaux décalés d'un cran : le style « Titre » (du livre) passe au-dessus de « Titre 1 ».
  int? niveauDe(String? style) {
    for (var s = style, n = 0; s != null && n < 10; s = parents[s], n++) {
      if (niveauxStyle[s] != null) return niveauxStyle[s]! + 1;
      if (s == 'Title' || s == 'Titre') return 1;
    }
    return null;
  }

  bool sautDe(String? style) {
    // Un style automatique (P1…) hérite du style de l'auteur ; seul le saut écrit compte.
    return style != null && sautsAvant.contains(style);
  }

  String brutDe(XmlNode n) {
    final b = StringBuffer();
    for (final c in n.children) {
      if (c is XmlText) {
        b.write(c.value);
      } else if (c is XmlElement) {
        switch (c.name.qualified) {
          case 'text:s':
            b.write(' ');
          case 'text:tab' || 'text:line-break':
            b.write(' ');
          case 'text:note' || 'office:annotation' || 'office:annotation-end':
            break;
          default:
            b.write(brutDe(c));
        }
      }
    }
    return b.toString();
  }

  final sortie = <Paragraphe>[];
  final corps = doc.findAllElements('office:text').firstOrNull;
  if (corps == null) return [];

  void paragraphe(XmlElement e, int niveau) {
    final style = e.getAttribute('text:style-name');
    final imgs = <String>[];
    final commentaires = <CommentaireImporte>[];
    // Commentaires ouverts dans ce paragraphe : nom → (texte, position dans le texte brut).
    final ouverts = <String, (String, int)>{};
    final brut = StringBuffer();

    String texteDe(XmlNode n, _Formes f) {
      final b = StringBuffer();
      for (final c in n.children) {
        if (c is XmlText) {
          b.write(_forme(c.value, gras: f.g, italique: f.i, souligne: f.u, barre: f.b));
          brut.write(c.value);
        } else if (c is XmlElement) {
          switch (c.name.qualified) {
            case 'text:s':
              final n = int.tryParse(c.getAttribute('text:c') ?? '1') ?? 1;
              b.write(' ' * n);
              brut.write(' ' * n);
            case 'text:tab':
              b.write(' ');
              brut.write(' ');
            case 'text:line-break':
              b.write('  \n');
              brut.write(' ');
            case 'text:note':
              b.write(_note(brutDe(c.getElement('text:note-body') ?? c)));
            case 'office:annotation':
              final texte = [for (final p in c.findElements('text:p')) brutDe(p)].join(' ').trim();
              final nom = c.getAttribute('office:name');
              if (texte.isEmpty) break;
              if (nom == null) {
                commentaires.add(CommentaireImporte('', texte));
              } else {
                ouverts[nom] = (texte, brut.length);
              }
            case 'office:annotation-end':
              final o = ouverts.remove(c.getAttribute('office:name') ?? '');
              if (o != null) commentaires.add(CommentaireImporte(brut.toString().substring(o.$2).trim(), o.$1));
            case 'draw:frame':
              final img = c.findAllElements('draw:image').firstOrNull;
              final href = img?.getAttribute('xlink:href');
              final f = href == null ? null : zip.findFile(href);
              if (f != null && images != null) {
                final nom = href!.split('/').last;
                images[nom] = f.content;
                final alt = c.getElement('svg:desc')?.innerText ?? c.getElement('svg:title')?.innerText ?? '';
                imgs.add(_image(nom, alt));
              }
            case 'text:span':
              final s = formes[c.getAttribute('text:style-name') ?? ''];
              b.write(texteDe(c, s == null ? f : (g: f.g || s.g, i: f.i || s.i, u: f.u || s.u, b: f.b || s.b)));
            default:
              b.write(texteDe(c, f));
          }
        }
      }
      return b.toString();
    }

    final s = formes[style ?? ''];
    final texte = texteDe(e, s ?? (g: false, i: false, u: false, b: false));
    final complet = brut.toString().trim();
    for (final o in ouverts.values) {
      commentaires.add(CommentaireImporte(brut.toString().substring(o.$2).trim(), o.$1));
    }
    sortie.add(Paragraphe(
      niveau > 0 ? texteSimple(texte) : texte,
      titre: niveau,
      sautDePage: sautDe(style),
      commentaires: [
        for (final c in commentaires) CommentaireImporte(c.extrait.isEmpty ? complet : c.extrait, c.texte),
      ],
    ));
    _ajouterImages(sortie, imgs);
  }

  void parcourir(XmlElement parent) {
    for (final e in parent.childElements) {
      switch (e.name.qualified) {
        case 'text:h':
          paragraphe(e, (int.tryParse(e.getAttribute('text:outline-level') ?? '1') ?? 1) + 1);
        case 'text:p':
          paragraphe(e, niveauDe(e.getAttribute('text:style-name')) ?? 0);
        case 'text:section' || 'text:list' || 'text:list-item' || 'text:list-header':
          parcourir(e);
        case 'table:table':
          for (final p in e.findAllElements('text:p')) {
            paragraphe(p, 0);
          }
      }
    }
  }

  parcourir(corps);
  return sortie;
}

// ------------------------------------------------------------------ Markdown

/// Lit du Markdown (ou, avec `markdown: false`, du texte brut : une ligne = un paragraphe).
/// [dossier] : dossier du fichier, pour retrouver les images qu'il appelle.
List<Paragraphe> lireTexte(String texte, {required bool markdown, String? dossier, Map<String, List<int>>? images}) {
  final sortie = <Paragraphe>[];
  final lignes = texte.replaceAll('\r\n', '\n').split('\n');
  final courant = <String>[];
  void fermer() {
    if (courant.isNotEmpty) sortie.add(Paragraphe(courant.join(markdown ? '\n' : ' ').trim()));
    courant.clear();
  }

  final motifImage = RegExp(r'^\s*!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)\s*$');
  for (final l in lignes) {
    final titre = markdown ? RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(l) : null;
    final img = markdown ? motifImage.firstMatch(l) : null;
    if (titre != null) {
      fermer();
      sortie.add(Paragraphe(titre[2]!.replaceAll(RegExp(r'\s#+\s*$'), '').trim(), titre: titre[1]!.length));
    } else if (img != null && dossier != null && images != null && !img[2]!.contains('://')) {
      fermer();
      final f = File('$dossier${Platform.pathSeparator}${Uri.decodeFull(img[2]!).replaceAll('/', Platform.pathSeparator)}');
      if (f.existsSync()) {
        var nom = f.uri.pathSegments.last;
        if (images.containsKey(nom)) nom = '${images.length}-$nom';
        images[nom] = f.readAsBytesSync();
        sortie.add(Paragraphe(_image(nom, img[1]!)));
      } else {
        sortie.add(Paragraphe(l.trim()));
      }
    } else if (l.trim().isEmpty) {
      fermer();
    } else if (!markdown) {
      fermer();
      courant.add(_echapper(l.trim()));
      fermer();
    } else {
      courant.add(l);
    }
  }
  fermer();
  return sortie;
}

// ------------------------------------------------------------------ découpage

/// « Chapitre 3 – La tempête » → « La tempête » : Graphiarium numérote lui-même les chapitres.
/// Un titre fait du seul numéro (« Chapitre 3 ») est gardé tel quel.
String sansNumeroDeChapitre(String titre) {
  final m = RegExp(r'^\s*(chapitre|chap\.)\s+([0-9]+|[IVXLCDM]+|[\p{L}-]+)\s*[–—:.\-]\s*(.+)$', caseSensitive: false, unicode: true)
      .firstMatch(titre);
  if (m != null) return m.group(3)!.trim();
  final n = RegExp(r'^\s*([0-9]{1,3}|[IVXLC]{1,7})\s*[.)–—-]\s*(\S.*)$').firstMatch(titre);
  return n == null ? titre.trim() : n.group(2)!.trim();
}

/// Titre fait d'un numéro seul (« Chapitre 3 », « III », « 12. »).
bool _numeroSeulement(String titre) =>
    _numeroSeul.hasMatch(titre) || RegExp(r'^\s*(chapitre|chap\.)\s+\S+\s*$', caseSensitive: false).hasMatch(titre);

/// Ligne en majuscules, courte, isolée : un titre de chapitre probable.
bool _majuscules(String t) {
  final s = texteSimple(t);
  final lettres = s.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
  return lettres.length >= 3 &&
      s.length <= 60 &&
      lettres == lettres.toUpperCase() &&
      !_separateur.hasMatch(s) &&
      !RegExp(r'[.,;:!?…]$').hasMatch(s) && // « NON ! » : une réplique
      !RegExp(r'^[—–«"-]').hasMatch(s);
}

/// Tout le document en un seul chapitre (pas de découpage).
ManuscritImporte sansDecoupage(List<Paragraphe> paragraphes, String titre, {Map<String, List<int>>? images}) {
  final s = Section(GenreSection.chapitre, titre);
  for (final p in paragraphes.where((p) => p.texte.trim().isNotEmpty || p.separateur)) {
    if (p.titre > 0) {
      s.blocs.add(Bloc('### ${p.texte}'));
    } else if (p.separateur || _separateur.hasMatch(p.texte.replaceAll(r'\', ''))) {
      s.blocs.add(Bloc('---'));
    } else {
      s.blocs.add(Bloc(p.texte, p.commentaires));
    }
  }
  return ManuscritImporte(titre, [s], images: images);
}

/// Découpe les paragraphes en regroupements, chapitres et scènes.
ManuscritImporte decouper(List<Paragraphe> paragraphes, String titreParDefaut, {Map<String, List<int>>? images}) {
  // Paragraphes vides retirés ; leur saut de page passe au suivant.
  final ps = <Paragraphe>[];
  var saut = false;
  for (final p in paragraphes) {
    if (p.texte.trim().isEmpty && !p.separateur) {
      saut = saut || p.sautDePage;
      continue;
    }
    final sep = p.separateur || (p.titre == 0 && _separateur.hasMatch(p.texte.replaceAll(r'\', '')));
    ps.add(sep
        ? Paragraphe('', separateur: true, sautDePage: p.sautDePage || saut)
        : Paragraphe(p.texte, titre: p.titre, sautDePage: p.sautDePage || saut, commentaires: p.commentaires));
    saut = false;
  }
  var titreRoman = titreParDefaut;
  final genres = List<GenreSection?>.filled(ps.length, null);
  final profondeurs = List<int>.filled(ps.length, 0);
  final titres = <int, String>{};

  // 1. Les styles de titre.
  final compte = <int, int>{};
  for (final p in ps.where((p) => p.titre > 0)) {
    compte[p.titre] = (compte[p.titre] ?? 0) + 1;
  }
  final niveaux = compte.keys.toList()..sort();
  bool titresDeGroupe(int n) => ps.where((p) => p.titre == n).every((p) => _ligneGroupe.hasMatch(p.texte));
  final candidats = niveaux.where((n) => compte[n]! >= 2).toList();
  int? niveauChapitre = candidats.where((n) => !titresDeGroupe(n)).firstOrNull ?? candidats.firstOrNull;
  if (niveauChapitre == null && niveaux.isNotEmpty) {
    // Un seul titre de chaque niveau : le plus bas sert de chapitre, s'il ne reste pas seul en tête.
    final premierTexte = ps.indexWhere((p) => p.titre == 0 && !p.separateur);
    final apres = ps.indexed.where((e) => e.$2.titre > 0 && e.$1 > premierTexte && premierTexte >= 0).toList();
    if (apres.isNotEmpty) niveauChapitre = apres.first.$2.titre;
  }
  if (niveauChapitre != null) {
    final dessus = [for (final (i, p) in ps.indexed) if (p.titre > 0 && p.titre < niveauChapitre) i];
    final premierChapitre = ps.indexWhere((p) => p.titre == niveauChapitre);
    // Un titre unique au-dessus des chapitres, en tête : le titre du livre.
    if (dessus.length == 1 && dessus.first < premierChapitre) {
      titreRoman = ps[dessus.first].texte;
      dessus.clear();
      genres[ps.indexWhere((p) => p.titre > 0 && p.titre < niveauChapitre!)] = GenreSection.groupe;
      profondeurs[ps.indexWhere((p) => p.titre > 0 && p.titre < niveauChapitre!)] = -1; // ignoré
    }
    final niveauxGroupes = {for (final i in dessus) ps[i].titre}.toList()..sort();
    for (final (i, p) in ps.indexed) {
      if (p.titre == 0 || genres[i] != null) continue;
      if (p.titre < niveauChapitre) {
        genres[i] = GenreSection.groupe;
        profondeurs[i] = niveauxGroupes.indexOf(p.titre);
      } else if (p.titre == niveauChapitre) {
        genres[i] = _ligneGroupe.hasMatch(p.texte) && !titresDeGroupe(niveauChapitre) ? GenreSection.groupe : GenreSection.chapitre;
      } else {
        genres[i] = GenreSection.scene;
      }
    }
  } else {
    // 2. Les motifs : « Chapitre 3 », « Prologue », « Partie II », « 3. », majuscules.
    String nu(Paragraphe p) => texteSimple(p.texte);
    final lignesChapitre = [for (final (i, p) in ps.indexed) if (!p.separateur && _ligneChapitre.hasMatch(nu(p))) i];
    final lignesNumero = [for (final (i, p) in ps.indexed) if (!p.separateur && _numeroSeul.hasMatch(nu(p))) i];
    final lignesGroupe = [for (final (i, p) in ps.indexed) if (!p.separateur && _ligneGroupe.hasMatch(nu(p))) i];
    for (final i in lignesGroupe) {
      genres[i] = GenreSection.groupe;
    }
    var chapitres = [...lignesChapitre, if (lignesNumero.length >= 2) ...lignesNumero].where((i) => genres[i] == null).toList();
    if (chapitres.length < 2) {
      final caps = [
        for (final (i, p) in ps.indexed)
          if (!p.separateur && genres[i] == null && _majuscules(p.texte) && (i + 1 >= ps.length || !_majuscules(ps[i + 1].texte))) i
      ];
      if (caps.length >= 2) chapitres = {...chapitres, ...caps}.toList();
    }
    for (final i in chapitres) {
      genres[i] = GenreSection.chapitre;
    }
    // 3. Les sauts de page, s'il n'y a rien d'autre.
    if (chapitres.isEmpty) {
      for (final (i, p) in ps.indexed) {
        if (i > 0 && p.sautDePage && genres[i] == null) {
          genres[i] = GenreSection.chapitre;
          if (!_ligneCourte(p.texte)) titres[i] = ''; // le paragraphe reste dans le texte
        }
      }
    }
  }

  // Construction des sections.
  final sections = <Section>[];
  for (var i = 0; i < ps.length; i++) {
    final p = ps[i];
    final g = genres[i];
    if (g != null) {
      if (profondeurs[i] < 0) continue; // titre du livre
      var titre = titres.containsKey(i) ? '' : texteSimple(p.texte);
      final garde = titres.containsKey(i);
      if (g == GenreSection.chapitre && !garde) {
        // « CHAPITRE III » suivi d'une ligne courte : c'est le vrai titre.
        if (_numeroSeulement(titre) &&
            i + 1 < ps.length &&
            genres[i + 1] == null &&
            !ps[i + 1].separateur &&
            ps[i + 1].titre == 0 &&
            _ligneCourte(ps[i + 1].texte, max: 60)) {
          titre = texteSimple(ps[i + 1].texte);
          i++;
        } else if (_numeroSeul.hasMatch(titre)) {
          titre = 'Chapitre ${titre.replaceAll(RegExp(r'[.)–—\-\s]'), '')}';
        } else {
          titre = sansNumeroDeChapitre(titre);
        }
      }
      final s = Section(g, titre, profondeur: profondeurs[i], horsRecit: g == GenreSection.chapitre && estHorsRecit(titre));
      if (garde) s.blocs.add(Bloc(p.texte, p.commentaires));
      sections.add(s);
    } else if (p.separateur) {
      sections.add(Section(GenreSection.scene, ''));
    } else {
      if (sections.isEmpty) {
        final titre = !genres.contains(GenreSection.chapitre) ? titreRoman : (niveauChapitre == null ? '' : 'Début');
        sections.add(Section(GenreSection.chapitre, titre));
      }
      sections.last.blocs.add(Bloc(p.texte, p.commentaires));
    }
  }
  // Séparateur juste après un titre : inutile.
  for (var i = sections.length - 1; i > 0; i--) {
    final s = sections[i];
    if (s.genre == GenreSection.scene && s.titre.isEmpty && sections[i - 1].blocs.isEmpty && sections[i - 1].genre != GenreSection.groupe) {
      sections[i - 1].blocs.addAll(s.blocs);
      sections.removeAt(i);
    }
  }
  // Séparateur en fin de document.
  while (sections.isNotEmpty && sections.last.genre == GenreSection.scene && sections.last.blocs.isEmpty && sections.last.titre.isEmpty) {
    sections.removeLast();
  }
  if (sections.isEmpty) sections.add(Section(GenreSection.chapitre, titreRoman));
  return ManuscritImporte(titreRoman, sections, images: images)..normaliser();
}

/// Un manuscrit lu, avant découpage.
class DocumentLu {
  DocumentLu(this.titre, this.paragraphes, this.images);
  final String titre;
  final List<Paragraphe> paragraphes;
  final Map<String, List<int>> images;

  ManuscritImporte decoupe() => decouper(paragraphes, titre, images: images);
  ManuscritImporte entier() => sansDecoupage(paragraphes, titre, images: images);
}

/// Lit un fichier de manuscrit (DOCX, ODT, Markdown) selon son extension.
Future<DocumentLu> lireDocumentManuscrit(String chemin) async {
  final f = File(chemin);
  final nom = f.uri.pathSegments.last;
  final titre = nom.replaceAll(RegExp(r'\.[^.]+$'), '');
  final ext = nom.split('.').last.toLowerCase();
  final images = <String, List<int>>{};
  final paragraphes = switch (ext) {
    'docx' => lireDocx(await f.readAsBytes(), images),
    'odt' => lireOdt(await f.readAsBytes(), images),
    'md' || 'markdown' => lireTexte(await f.readAsString(), markdown: true, dossier: f.parent.path, images: images),
    _ => throw const FormatException('format non pris en charge : choisissez un fichier DOCX, ODT ou Markdown (.md).'),
  };
  return DocumentLu(titre, paragraphes, images);
}

// ------------------------------------------------------------------ création

/// Nettoyage typographique d'un texte importé (règles « corrections automatiques »).
String nettoyerTexte(String t) => corrigerImport(t, Reglages.instance.typoCorriger).trim();

/// Corps final d'une scène (nettoyé si demandé) et ses commentaires.
(String, List<Commentaire>) corpsEtCommentaires(SceneImportee s, {required bool nettoyer, Map<String, String> medias = const {}}) {
  var corps = s.corps;
  medias.forEach((nom, chemin) => corps = corps.replaceAll('(import:$nom)', '($chemin)'));
  // Image introuvable : la marque est retirée.
  corps = corps.replaceAll(RegExp(r'^!\[[^\]]*\]\(import:[^)]*\)\{fiche=\}\s*$', multiLine: true), '').trim();
  if (nettoyer) corps = nettoyerTexte(corps);
  final liste = <Commentaire>[];
  var n = 0;
  for (final b in s.blocs) {
    for (final c in b.commentaires) {
      var extrait = nettoyer ? nettoyerTexte(c.extrait) : c.extrait;
      if (extrait.length > 300) extrait = extrait.substring(0, 300);
      if (extrait.isEmpty) continue;
      final pos = corps.indexOf(extrait);
      liste.add(Commentaire(
        id: '${DateTime.now().microsecondsSinceEpoch}-${n++}',
        extrait: extrait,
        texte: c.texte,
        position: pos < 0 ? 0 : pos,
      ));
    }
  }
  return (corps, liste);
}

/// Range les images du manuscrit dans `medias/` du roman ; renvoie nom → chemin dans le roman.
Future<Map<String, String>> importerImages(String racine, ManuscritImporte m) async {
  if (m.images.isEmpty) return const {};
  final tmp = await Directory.systemTemp.createTemp('graphiarium-import');
  final sortie = <String, String>{};
  try {
    for (final e in m.images.entries) {
      if (!m.sections.any((s) => s.blocs.any((b) => b.texte.contains('(import:${e.key})')))) continue;
      final f = File('${tmp.path}${Platform.pathSeparator}${e.key}');
      await f.writeAsBytes(e.value);
      try {
        sortie[e.key] = await importerMedia(racine: racine, source: f.path);
      } catch (_) {}
    }
  } finally {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  }
  return sortie;
}

String _joindre(String racine, String chemin) => '$racine${Platform.pathSeparator}${chemin.replaceAll('/', Platform.pathSeparator)}';

/// Scènes déjà présentes dans un dossier de chapitre (créées avec lui).
Future<List<String>> _scenesDe(String racine, String chapitre) async {
  final d = Directory(_joindre(racine, chapitre));
  if (!await d.exists()) return [];
  final noms = [
    await for (final e in d.list())
      if (e is File && e.path.endsWith('.md') && !e.uri.pathSegments.last.startsWith('_')) e.uri.pathSegments.last
  ]..sort();
  return [for (final n in noms) '$chapitre/$n'];
}

/// Écrit une scène importée (corps, commentaires) dans le fichier [chemin].
Future<void> _ecrireScene(String racine, String chemin, SceneImportee s, {required bool nettoyer, required Map<String, String> medias}) async {
  final doc = await lireDocument(racine: racine, chemin: chemin);
  final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
  final (corps, commentaires) = corpsEtCommentaires(s, nettoyer: nettoyer, medias: medias);
  // Pas de statut : une scène qui a du texte prend le deuxième (« Premier jet »).
  if (corps.isNotEmpty) meta.remove('statut');
  poserCommentaires(meta, commentaires);
  await ecrireDocument(racine: racine, chemin: chemin, metaJson: jsonEncode(meta), corps: corps.isEmpty ? '' : '$corps\n');
}

/// Ajoute des scènes à un chapitre existant.
Future<List<String>> ajouterScenes(String racine, String chapitre, List<SceneImportee> scenes,
    {required bool nettoyer, Map<String, String> medias = const {}, bool reutiliserPremiere = false}) async {
  final existantes = reutiliserPremiere ? await _scenesDe(racine, chapitre) : const <String>[];
  final crees = <String>[];
  for (final (j, s) in scenes.indexed) {
    final titre = nettoyer ? nettoyerTexte(s.titre) : s.titre;
    final String chemin;
    if (j == 0 && existantes.isNotEmpty) {
      chemin = await renommerElement(racine: racine, element: existantes.first, titre: titre);
    } else {
      chemin = await creerScene(racine: racine, chapitre: chapitre, titre: titre);
    }
    await _ecrireScene(racine, chemin, s, nettoyer: nettoyer, medias: medias);
    crees.add(chemin);
  }
  return crees;
}

/// Ajoute des chapitres au manuscrit d'un roman, dans [parent] (vide : à la racine) ;
/// leurs regroupements sont créés dans [parent]. Renvoie le chemin de la première scène.
Future<String?> ajouterAuRoman(String racine, List<ChapitreImporte> chapitres,
    {String parent = '', required bool nettoyer, Map<String, String> medias = const {}}) async {
  final livres = <String, String>{}; // « Partie I/Chapitre… » → chemin
  String? premiere;
  for (final c in chapitres) {
    var dans = parent;
    for (var k = 0; k < c.groupes.length; k++) {
      final cle = c.groupes.take(k + 1).join('\u0000');
      dans = livres[cle] ??= await creerLivreDans(
          racine: racine, parent: dans, titre: nettoyer ? nettoyerTexte(c.groupes[k]) : c.groupes[k]);
    }
    final chemin = await creerChapitreDans(racine: racine, parent: dans, titre: nettoyer ? nettoyerTexte(c.titre) : c.titre);
    if (c.horsRecit) {
      final fichier = '$chemin/_chapitre.md';
      var meta = <String, dynamic>{'titre': c.titre};
      var corps = '';
      try {
        final d = await lireDocument(racine: racine, chemin: fichier);
        meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
        corps = d.corps;
      } catch (_) {}
      meta['hors_recit'] = true;
      await ecrireDocument(racine: racine, chemin: fichier, metaJson: jsonEncode(meta), corps: corps);
    }
    final crees = await ajouterScenes(racine, chemin, c.scenes, nettoyer: nettoyer, medias: medias, reutiliserPremiere: true);
    premiere ??= crees.firstOrNull;
  }
  return premiere;
}

/// Crée un nouveau roman dans [racine] avec le manuscrit importé, selon [structure].
Future<ProjetInfo> creerRomanImporte(String racine, ManuscritImporte m,
    {required String titre, required Niveaux structure, bool nettoyer = false}) async {
  final modeles = await dossierModelesAppli();
  await creerProjet(dossier: racine, titre: titre, modelesAppli: modeles);
  await copierModelesDansRoman(modeles, racine);
  // Le premier chapitre du roman neuf est retiré : l'import crée tout.
  final neuf = await ouvrirRoman(racine);
  for (final c in neuf.chapitres) {
    await Directory(_joindre(racine, c.chemin)).delete(recursive: true);
  }
  await definirNiveaux(racine: racine, propres: structure, avant: const [], apres: regroupements(structure));
  final medias = await importerImages(racine, m);
  await ajouterAuRoman(racine, m.chapitres(structure), nettoyer: nettoyer, medias: medias);
  return ouvrirRoman(racine);
}
