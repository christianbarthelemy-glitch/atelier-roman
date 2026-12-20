// Export du livre : Markdown, DOCX (Word, LibreOffice), ePub 3 et PDF.
// La mise en pages (format, taille, interligne, alignement, alinéa) vient
// des réglages « Format et typographie ».
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
// Dates et textes du dictionnaire d'informations (PDF/A : ils doivent concorder avec le XMP).
// ignore: implementation_imports
import 'package:pdf/src/pdf/format/string.dart' show PdfString;
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import 'livre.dart';
import 'profil_srgb.dart';

/// Réglages de mise en pages utilisés par l'export.
class MiseEnPage {
  const MiseEnPage({
    this.largeurCm = 11,
    this.hauteurCm = 17.8,
    this.margeCm = 1.3,
    this.taillePt = 10,
    this.interligne = 1.4,
    this.alignement = 'justifie',
    this.alineaCm = 0.5,
    this.police = 'serif',
    this.bellePage = false,
    this.sommaire = 'aucun',
    this.notes = 'bas',
    this.cesure = true,
    this.lettrine = false,
    this.titres = 'numero_titre',
    this.garde = const [],
  });
  final double largeurCm;
  final double hauteurCm;
  final double margeCm;
  final double taillePt;
  final double interligne;

  /// 'editeur', 'justifie' ou 'gauche'.
  final String alignement;
  final double alineaCm;

  /// Nom de la police, pour DOCX et ePub (le lecteur choisit si elle manque).
  final String police;

  /// Chaque chapitre (et chaque regroupement) commence sur une page impaire (« belle page »).
  final bool bellePage;

  /// Sommaire : 'aucun', 'debut' (après la page de titre) ou 'fin'.
  final String sommaire;

  /// Notes : 'bas' (bas de page), 'chapitre' (fin de chapitre) ou 'livre' (fin du livre).
  final String notes;

  /// Coupure des mots en fin de ligne (Word, LibreOffice, ePub ; le PDF n'en fait pas).
  final bool cesure;

  /// Lettrine au premier paragraphe de chaque chapitre.
  final bool lettrine;

  /// Titres de chapitre : 'numero_titre', 'titre' ou 'numero'.
  final String titres;

  /// Lignes ajoutées sous l'auteur sur la page de titre (manuscrit pour éditeur : contact, signes).
  final List<String> garde;

  /// Mise en pages normalisée d'un manuscrit envoyé à un éditeur : A4, Times 12, double
  /// interligne, texte aligné à gauche, alinéas, pages numérotées, sans lettrine ni césure.
  MiseEnPage pourEditeur(List<String> garde) => MiseEnPage(
        largeurCm: 21,
        hauteurCm: 29.7,
        margeCm: 2.5,
        taillePt: 12,
        interligne: 2,
        alignement: 'gauche',
        alineaCm: 1.25,
        police: 'Liberation Serif',
        bellePage: false,
        sommaire: 'aucun',
        notes: notes == 'bas' ? 'bas' : 'livre',
        cesure: false,
        lettrine: false,
        titres: titres,
        garde: garde,
      );

  /// Lignes du titre d'un chapitre : le numéro (« Chapitre 3 ») et le titre, l'un ou l'autre absent.
  (String?, String?) entete(ChapitreLivre c) {
    final titre = c.titre.trim().isEmpty ? null : c.titre;
    if (c.numero == 0) return (null, titre); // page hors récit
    final numero = _titreChapitre(c);
    return switch (titres) {
      'titre' => titre == null ? (numero, null) : (null, titre),
      'numero' => (numero, null),
      _ => (numero, titre),
    };
  }

  /// Lettrine du chapitre : index du premier paragraphe de texte et longueur de son
  /// initiale (guillemet ou tiret d'ouverture compris) ; null s'il n'y en a pas.
  (int, int)? lettrineDe(ChapitreLivre c) {
    if (!lettrine) return null;
    for (final (i, b) in c.blocs.indexed) {
      // Exergue, image ou ligne vide en tête de chapitre : la lettrine va au paragraphe suivant.
      if (b.nature == NatureBloc.citation || b.nature == NatureBloc.image) continue;
      if (b.nature != NatureBloc.paragraphe || b.segments.isEmpty) return null;
      final t = b.segments.first.texte;
      if (b.segments.first.note == null && t.replaceAll('\u00a0', '').trim().isEmpty) {
        if (b.texte.replaceAll('\u00a0', '').trim().isEmpty) continue;
        return null;
      }
      final m = RegExp(r'^[«“"‘—–\s\u00a0]*[\p{L}\p{N}]', unicode: true).firstMatch(t);
      if (m == null || b.align != null) return null;
      return (i, m.end);
    }
    return null;
  }

  /// Les notes repartent de 1 à chaque chapitre (notes de fin de chapitre) ; sinon numérotation continue.
  bool get notesParChapitre => notes == 'chapitre';

  /// Alignement d'un bloc : 'left', 'center', 'right' ou 'justify'.
  String aligner(BlocLivre b) {
    switch (b.nature) {
      case NatureBloc.separateur || NatureBloc.image:
        return 'center';
      default:
    }
    switch (b.align) {
      case 'center':
        return 'center';
      case 'right':
        return 'right';
      case 'justify':
        return alignement == 'gauche' ? 'left' : 'justify';
    }
    return alignement == 'justifie' && b.nature != NatureBloc.intertitre ? 'justify' : 'left';
  }

  bool avecAlinea(BlocLivre b) => alineaCm > 0 && b.nature == NatureBloc.paragraphe && b.align == null;

  /// Espace entre deux paragraphes, en lignes : aucun s'il y a un alinéa.
  double get espaceParagraphe => alineaCm > 0 ? 0 : 0.5;
}

String _x(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Le premier segment privé de son initiale (lettrine).
List<Segment> sansInitiale(BlocLivre b, int n) {
  final p = b.segments.first;
  return [
    Segment(p.texte.substring(n), gras: p.gras, italique: p.italique, souligne: p.souligne, barre: p.barre, surligne: p.surligne),
    ...b.segments.skip(1),
  ];
}

String _titreChapitre(ChapitreLivre c) => 'Chapitre ${c.numero}';

String _titreComplet(ChapitreLivre c) =>
    c.numero == 0 ? c.titre : '${_titreChapitre(c)}${c.titre.isEmpty ? '' : '. ${c.titre}'}';

/// Une ligne du sommaire : un regroupement (Tome, Partie…) ou un chapitre.
typedef EntreeSommaire = ({String libelle, bool regroupement});

/// Lignes du sommaire, dans l'ordre du livre.
List<EntreeSommaire> entreesSommaire(Livre livre) => [
      for (final c in livre.chapitres) ...[
        for (final p in c.parties) (libelle: p, regroupement: true),
        (libelle: _titreComplet(c), regroupement: false),
      ],
    ];

/// Titre des pages de notes et du sommaire.
const _titreNotes = 'Notes';
const _titreSommaire = 'Table des matières';

/// Nom de fichier sans caractères gênants.
String nomDeFichier(String titre) {
  final s = titre.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '').replaceAll(RegExp(r'\s+'), ' ');
  return s.isEmpty ? 'livre' : s;
}

// ------------------------------------------------------------------ Markdown

/// Le livre en un seul fichier Markdown. Les images sont référencées dans
/// le dossier [dossierImages] (à côté du fichier) : voir [imagesDuLivre].
String exporterMarkdown(Livre livre, {String dossierImages = 'images', MiseEnPage mp = const MiseEnPage()}) {
  final sb = StringBuffer('# ${livre.titre}\n\n');
  if (livre.auteur.isNotEmpty) sb.write('*${livre.auteur}*\n\n');
  String sommaire() => '## $_titreSommaire\n\n'
      '${entreesSommaire(livre).map((e) => e.regroupement ? '- **${e.libelle}**\n' : '- ${e.libelle}\n').join()}\n';
  if (mp.sommaire == 'debut') sb.write(sommaire());
  // Notes au format des notes Markdown : [^1] dans le texte, [^1]: texte en fin de chapitre ou de livre.
  var n = 0;
  final notesLivre = StringBuffer();
  for (final (ic, c) in livre.chapitres.indexed) {
    if (mp.notesParChapitre) n = 0;
    final notesChapitre = StringBuffer();
    String appel(String texte) {
      n++;
      final etiquette = mp.notesParChapitre ? '${ic + 1}-$n' : '$n';
      (mp.notes == 'livre' ? notesLivre : notesChapitre).write('[^$etiquette]: ${texte.replaceAll('\n', ' ')}\n');
      return '[^$etiquette]';
    }

    for (final partie in c.parties) {
      sb.write('## ${partie.toUpperCase()}\n\n');
    }
    final (numeroMd, titreMd) = mp.entete(c);
    sb.write('## ${[?numeroMd, ?titreMd].join('. ')}\n\n');
    var numero = 0;
    for (final b in c.blocs) {
      if (b.nature != NatureBloc.numero) numero = 0;
      switch (b.nature) {
        case NatureBloc.separateur:
          sb.write('* * *\n\n');
        case NatureBloc.image:
          sb.write('![${b.legende}]($dossierImages/${b.image!.split('/').last})\n\n');
        case NatureBloc.intertitre:
          sb.write('${'#' * (b.niveau + 2).clamp(3, 6)} ${_mdEnLigne(b, appel)}\n\n');
        case NatureBloc.citation:
          sb.write('> ${_mdEnLigne(b, appel)}\n\n');
        case NatureBloc.puce:
          sb.write('- ${_mdEnLigne(b, appel)}\n');
        case NatureBloc.numero:
          numero++;
          sb.write('$numero. ${_mdEnLigne(b, appel)}\n');
        case NatureBloc.paragraphe:
          sb.write(b.texte == '\u00a0' && b.segments.every((s) => s.note == null) ? '&nbsp;\n\n' : '${_mdEnLigne(b, appel)}\n\n');
      }
    }
    if (notesChapitre.isNotEmpty) sb.write('$notesChapitre\n');
  }
  if (notesLivre.isNotEmpty) sb.write('## $_titreNotes\n\n$notesLivre\n');
  if (mp.sommaire == 'fin') sb.write(sommaire());
  return '${sb.toString().trimRight()}\n';
}

String _mdEnLigne(BlocLivre b, [String Function(String note)? appel]) {
  final sb = StringBuffer();
  for (final s in b.segments) {
    if (s.note != null) {
      sb.write(appel?.call(s.note!) ?? '');
      continue;
    }
    var t = s.texte.replaceAllMapped(RegExp(r'([\\*_~=<>\[\]])'), (m) => '\\${m[1]}');
    // Les marques ne doivent pas toucher d'espaces.
    final debut = RegExp(r'^\s*').stringMatch(t)!;
    final fin = RegExp(r'\s*$').stringMatch(t.substring(debut.length))!;
    t = t.substring(debut.length, t.length - fin.length);
    if (t.isEmpty) {
      sb.write(debut + fin);
      continue;
    }
    if (s.surligne) t = '==$t==';
    if (s.barre) t = '~~$t~~';
    if (s.souligne) t = '<u>$t</u>';
    if (s.gras && s.italique) {
      t = '***$t***';
    } else if (s.gras) {
      t = '**$t**';
    } else if (s.italique) {
      t = '*$t*';
    }
    sb.write('$debut$t$fin');
  }
  return sb.toString();
}

/// Images utilisées par le livre (chemins relatifs au roman), sans doublon.
List<String> imagesDuLivre(Livre livre) =>
    {for (final b in livre.tousLesBlocs) if (b.nature == NatureBloc.image && b.image != null) b.image!}.toList();

// ---------------------------------------------------------------------- DOCX

const _twipsParCm = 1440 / 2.54;
const _emuParCm = 360000;

/// Le livre au format Word (.docx), lisible aussi par LibreOffice.
/// [pagesSommaire] : page de chaque ligne du sommaire (voir [pagesDuSommaire]), affichées
/// en attendant que Word les recalcule à l'ouverture.
Uint8List exporterDocx(Livre livre, MiseEnPage mp, {List<int>? pagesSommaire}) {
  final images = <String, (int, Uint8List, String)>{}; // chemin → (n°, octets, extension)
  final corps = StringBuffer();
  final taille = (mp.taillePt * 2).round(); // demi-points
  final ligne = (mp.interligne * 240).round();
  final apres = (mp.espaceParagraphe * mp.taillePt * mp.interligne * 20).round();

  // Notes : vraies notes de bas de page de Word, ou numéros en exposant et liste en fin de
  // chapitre ou de livre.
  final notesBas = StringBuffer(); // contenu de footnotes.xml
  var idNote = 0;
  var n = 0;
  final notesChapitre = <(int, String)>[];
  final notesLivre = <(int, String)>[];
  String appel(String texte) {
    n++;
    if (mp.notes == 'bas') {
      idNote++;
      notesBas.write('<w:footnote w:id="$idNote"><w:p><w:pPr><w:pStyle w:val="FootnoteText"/></w:pPr>'
          '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteRef/></w:r>'
          '<w:r><w:t xml:space="preserve"> ${_x(texte)}</w:t></w:r></w:p></w:footnote>');
      return '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/></w:rPr><w:footnoteReference w:id="$idNote"/></w:r>';
    }
    (mp.notes == 'livre' ? notesLivre : notesChapitre).add((n, texte));
    return '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:t>$n</w:t></w:r>';
  }

  String run(Segment s, {bool gras = false, double? echelle}) {
    if (s.note != null) return appel(s.note!);
    final props = StringBuffer();
    if (s.gras || gras) props.write('<w:b/>');
    if (s.italique) props.write('<w:i/>');
    if (s.barre) props.write('<w:strike/>');
    if (s.souligne) props.write('<w:u w:val="single"/>');
    if (s.surligne) props.write('<w:highlight w:val="yellow"/>');
    if (echelle != null) props.write('<w:sz w:val="${(taille * echelle).round()}"/>');
    return '<w:r>${props.isEmpty ? '' : '<w:rPr>$props</w:rPr>'}<w:t xml:space="preserve">${_x(s.texte)}</w:t></w:r>';
  }

  String para(String contenu, {String align = 'left', bool alinea = false, int avant = 0, int? apresP, bool saut = false, String? style}) {
    final jc = switch (align) { 'center' => 'center', 'right' => 'right', 'justify' => 'both', _ => 'left' };
    final ind = alinea ? '<w:ind w:firstLine="${(mp.alineaCm * _twipsParCm).round()}"/>' : '';
    return '<w:p><w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}'
        '${saut ? '<w:pageBreakBefore/>' : ''}<w:spacing w:before="$avant" w:after="${apresP ?? apres}" w:line="$ligne" w:lineRule="auto"/>'
        '$ind<w:jc w:val="$jc"/></w:pPr>$contenu</w:p>';
  }

  final w = (mp.largeurCm * _twipsParCm).round(), h = (mp.hauteurCm * _twipsParCm).round(), m = (mp.margeCm * _twipsParCm).round();
  // Sections : une seule, sauf avec la « belle page », où chaque chapitre (et chaque regroupement)
  // ouvre une section qui commence sur une page impaire.
  var premiereSection = true;
  String sectPr(String type) {
    final s = '<w:sectPr><w:footerReference w:type="default" r:id="rIdPied"/><w:type w:val="$type"/>'
        '<w:pgSz w:w="$w" w:h="$h"/><w:pgMar w:top="$m" w:right="$m" w:bottom="$m" w:left="$m" w:header="0" w:footer="${(m / 2).round()}" w:gutter="0"/>'
        '${premiereSection ? '<w:titlePg/>' : ''}</w:sectPr>';
    premiereSection = false;
    return s;
  }

  var typeSection = 'nextPage';
  // Nouvelle page avant un chapitre ou un regroupement : saut simple, ou nouvelle section (belle page).
  bool nouvellePage() {
    if (!mp.bellePage) return true;
    corps.write('<w:p><w:pPr>${sectPr(typeSection)}</w:pPr></w:p>');
    typeSection = 'oddPage';
    return false;
  }

  String paraNotes(List<(int, String)> notes) => [
        for (final (k, t) in notes)
          para('<w:r><w:t xml:space="preserve">$k. ${_x(t)}</w:t></w:r>', align: 'left', style: 'FootnoteText'),
      ].join();

  // Sommaire : un champ TOC (Word le met à jour à l'ouverture) ; les lignes viennent des
  // repères TC placés dans les titres des chapitres et des regroupements.
  void sommaire() {
    final entrees = entreesSommaire(livre);
    final pos = ((w - 2 * m)).round();
    corps.write(para(run(const Segment(_titreSommaire), gras: true, echelle: 1.4), align: 'center', saut: nouvellePage(), avant: 1200, apresP: 480));
    for (final (i, e) in entrees.indexed) {
      final page = pagesSommaire != null && i < pagesSommaire.length ? '${pagesSommaire[i]}' : '';
      final debut = i == 0
          ? '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> TOC \\f \\l 1-1 \\h \\z </w:instrText></w:r>'
              '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
          : '';
      final fin = i == entrees.length - 1 ? '<w:r><w:fldChar w:fldCharType="end"/></w:r>' : '';
      corps.write('<w:p><w:pPr><w:pStyle w:val="TOC1"/><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="$pos"/></w:tabs></w:pPr>'
          '$debut<w:r>${e.regroupement ? '<w:rPr><w:b/></w:rPr>' : ''}<w:t xml:space="preserve">${_x(e.libelle)}</w:t></w:r>'
          '<w:r><w:tab/><w:t>$page</w:t></w:r>$fin</w:p>');
    }
  }

  String reperesSommaire(String libelle) =>
      '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> TC "${libelle.replaceAll('"', "''").replaceAll('&', '&amp;').replaceAll('<', '&lt;')}" \\l 1 </w:instrText></w:r>'
      '<w:r><w:fldChar w:fldCharType="end"/></w:r>';

  // Page de titre.
  corps.write(para(run(Segment(livre.titre), echelle: 2.2), align: 'center', avant: 2400, apresP: 400, style: 'Title'));
  if (livre.auteur.isNotEmpty) corps.write(para(run(Segment(livre.auteur), echelle: 1.3), align: 'center'));
  for (final l in mp.garde) {
    corps.write(para(run(Segment(l)), align: 'center'));
  }
  if (mp.sommaire == 'debut') sommaire();

  final largeurUtile = mp.largeurCm - 2 * mp.margeCm;
  for (final c in livre.chapitres) {
    if (mp.notesParChapitre) n = 0;
    notesChapitre.clear();
    for (final partie in c.parties) {
      corps.write(para('${reperesSommaire(partie)}${run(Segment(partie), gras: true, echelle: 2)}',
          align: 'center', saut: nouvellePage(), avant: 4000, apresP: 0, style: 'Title'));
    }
    final (numeroDocx, titreDocx) = mp.entete(c);
    corps.write(para('${reperesSommaire(_titreComplet(c))}${run(Segment(numeroDocx ?? titreDocx!), gras: numeroDocx == null, echelle: numeroDocx == null ? 1.5 : 1.2)}',
        align: 'center', saut: nouvellePage(), avant: 1600, apresP: numeroDocx != null && titreDocx != null ? 120 : 720, style: 'Heading1'));
    if (numeroDocx != null && titreDocx != null) corps.write(para(run(Segment(titreDocx), gras: true, echelle: 1.5), align: 'center', apresP: 720));
    final lettrineDocx = mp.lettrineDe(c);
    var numero = 0;
    for (final (iBloc, b) in c.blocs.indexed) {
      if (b.nature != NatureBloc.numero) numero = 0;
      switch (b.nature) {
        case NatureBloc.separateur:
          corps.write(para(run(const Segment('⁂')), align: 'center', avant: 120, apresP: 120));
        case NatureBloc.image:
          final octets = livre.lireImage(b.image!);
          final dims = octets == null ? null : tailleImage(octets);
          if (octets == null || dims == null) continue;
          final img = images.putIfAbsent(b.image!, () => (images.length + 1, octets, b.image!.split('.').last.toLowerCase()));
          final l = largeurUtile * 0.8;
          final h = l * dims.$2 / dims.$1;
          final hMax = (mp.hauteurCm - 2 * mp.margeCm) * 0.6;
          final (lf, hf) = h > hMax ? (l * hMax / h, hMax) : (l, h);
          corps.write(para(_dessinDocx(img.$1, (lf * _emuParCm).round(), (hf * _emuParCm).round(), b.legende), align: 'center', avant: 120));
          if (b.legende.isNotEmpty) corps.write(para(run(Segment(b.legende, italique: true), echelle: 0.85), align: 'center'));
        case NatureBloc.intertitre:
          final e = [1.4, 1.25, 1.1][(b.niveau - 1).clamp(0, 2)];
          corps.write(para(b.segments.map((s) => run(s, gras: true, echelle: e)).join(), align: mp.aligner(b), avant: 240, apresP: 120, style: 'Heading${(b.niveau + 1).clamp(2, 4)}'));
        case NatureBloc.citation:
          corps.write(para(b.segments.map((s) => run(Segment(s.texte, gras: s.gras, italique: !s.italique, souligne: s.souligne, barre: s.barre))).join(), align: mp.aligner(b)));
        case NatureBloc.puce || NatureBloc.numero:
          if (b.nature == NatureBloc.numero) numero++;
          final marque = b.nature == NatureBloc.puce ? '•\t' : '$numero.\t';
          corps.write(para('<w:r><w:t xml:space="preserve">$marque</w:t></w:r>${b.segments.map(run).join()}', align: 'left'));
        case NatureBloc.paragraphe when lettrineDocx != null && lettrineDocx.$1 == iBloc:
          // Lettrine sur trois lignes : un paragraphe-cadre « dropCap » pour l'initiale.
          final premier = b.segments.first;
          final hauteurLignes = (taille / 2 * mp.interligne * 3 * 20).round();
          corps.write('<w:p><w:pPr><w:framePr w:dropCap="drop" w:lines="3" w:wrap="around" w:vAnchor="text" w:hAnchor="text"/>'
              '<w:spacing w:before="0" w:after="0" w:line="$hauteurLignes" w:lineRule="exact"/><w:textAlignment w:val="baseline"/></w:pPr>'
              '<w:r><w:rPr>${premier.gras ? '<w:b/>' : ''}${premier.italique ? '<w:i/>' : ''}<w:position w:val="0"/>'
              '<w:sz w:val="${(taille * mp.interligne * 2.6).round()}"/></w:rPr>'
              '<w:t xml:space="preserve">${_x(premier.texte.substring(0, lettrineDocx.$2))}</w:t></w:r></w:p>');
          corps.write(para(sansInitiale(b, lettrineDocx.$2).map(run).join(), align: mp.aligner(b)));
        case NatureBloc.paragraphe:
          corps.write(para(b.segments.map(run).join(), align: mp.aligner(b), alinea: mp.avecAlinea(b)));
      }
    }
    if (notesChapitre.isNotEmpty) {
      corps.write(para(run(const Segment(_titreNotes), gras: true), align: 'center', avant: 360, apresP: 120));
      corps.write(paraNotes(notesChapitre));
    }
  }
  if (notesLivre.isNotEmpty) {
    corps.write(para(run(const Segment(_titreNotes), gras: true, echelle: 1.4), align: 'center', saut: nouvellePage(), avant: 1200, apresP: 480));
    corps.write(paraNotes(notesLivre));
  }
  if (mp.sommaire == 'fin') sommaire();

  final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<w:body>$corps${sectPr(typeSection)}</w:body></w:document>';

  final styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="${_x(mp.police)}" w:hAnsi="${_x(mp.police)}" w:cs="${_x(mp.police)}" w:eastAsia="${_x(mp.police)}"/>'
      '<w:sz w:val="$taille"/><w:szCs w:val="$taille"/><w:lang w:val="fr-FR"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:widowControl/></w:pPr></w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/></w:style>'
      '<w:style w:type="paragraph" w:styleId="FootnoteText"><w:name w:val="footnote text"/><w:basedOn w:val="Normal"/>'
      '<w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:rPr><w:sz w:val="${(taille * 0.8).round()}"/></w:rPr></w:style>'
      '<w:style w:type="character" w:styleId="FootnoteReference"><w:name w:val="footnote reference"/><w:rPr><w:vertAlign w:val="superscript"/></w:rPr></w:style>'
      '<w:style w:type="paragraph" w:styleId="TOC1"><w:name w:val="toc 1"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:after="80"/></w:pPr></w:style>'
      '${[for (var i = 1; i <= 4; i++) '<w:style w:type="paragraph" w:styleId="Heading$i"><w:name w:val="heading $i"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:outlineLvl w:val="${i - 1}"/></w:pPr></w:style>'].join()}'
      '</w:styles>';

  final pied = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:pPr><w:jc w:val="center"/></w:pPr>'
      '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>'
      '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>1</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p></w:ftr>';

  final extensions = {for (final i in images.values) i.$3};
  final types = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '${extensions.map((e) => '<Default Extension="$e" ContentType="${typeImage('x.$e')}"/>').join()}'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '${notesBas.isEmpty ? '' : '<Override PartName="/word/footnotes.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"/>'}'
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '</Types>';
  const relsRacine = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '</Relationships>';
  final relsDoc = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '<Relationship Id="rIdPied" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>'
      '<Relationship Id="rIdReglages" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>'
      '${notesBas.isEmpty ? '' : '<Relationship Id="rIdNotes" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes" Target="footnotes.xml"/>'}'
      '${images.values.map((i) => '<Relationship Id="rIdImg${i.$1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image${i.$1}.${i.$3}"/>').join()}'
      '</Relationships>';
  final core = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>${_x(livre.titre)}</dc:title>'
      '<dc:creator>${_x(livre.auteur)}</dc:creator><dc:language>fr-FR</dc:language></cp:coreProperties>';

  final archive = Archive();
  void ajouter(String nom, List<int> octets) => archive.addFile(ArchiveFile(nom, octets.length, octets));
  ajouter('[Content_Types].xml', utf8.encode(types));
  ajouter('_rels/.rels', utf8.encode(relsRacine));
  ajouter('docProps/core.xml', utf8.encode(core));
  ajouter('word/document.xml', utf8.encode(document));
  ajouter('word/styles.xml', utf8.encode(styles));
  ajouter('word/footer1.xml', utf8.encode(pied));
  // Word met à jour le sommaire (numéros de page) à l'ouverture, après confirmation.
  ajouter('word/settings.xml', utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '${mp.sommaire != 'aucun' ? '<w:updateFields w:val="true"/>' : ''}'
      '${notesBas.isEmpty ? '' : '<w:footnotePr><w:footnote w:id="-1"/><w:footnote w:id="0"/></w:footnotePr>'}'
      '<w:defaultTabStop w:val="709"/>${mp.cesure ? '<w:autoHyphenation/>' : ''}<w:characterSpacingControl w:val="doNotCompress"/></w:settings>'));
  if (notesBas.isNotEmpty) {
    ajouter('word/footnotes.xml', utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:footnotes xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:footnote w:type="separator" w:id="-1"><w:p><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:separator/></w:r></w:p></w:footnote>'
        '<w:footnote w:type="continuationSeparator" w:id="0"><w:p><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:r><w:continuationSeparator/></w:r></w:p></w:footnote>'
        '$notesBas</w:footnotes>'));
  }
  ajouter('word/_rels/document.xml.rels', utf8.encode(relsDoc));
  for (final i in images.values) {
    ajouter('word/media/image${i.$1}.${i.$3}', i.$2);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _dessinDocx(int n, int cx, int cy, String legende) =>
    '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="$cx" cy="$cy"/>'
    '<wp:docPr id="$n" name="Image $n" descr="${_x(legende)}"/>'
    '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
    '<pic:pic><pic:nvPicPr><pic:cNvPr id="$n" name="image$n"/><pic:cNvPicPr/></pic:nvPicPr>'
    '<pic:blipFill><a:blip r:embed="rIdImg$n"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
    '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
    '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';

// ---------------------------------------------------------------------- ePub

/// Le livre au format ePub 3 (liseuses, Calibre, Apple Livres…).
Uint8List exporterEpub(Livre livre, MiseEnPage mp, {String? identifiant}) {
  final id = identifiant ?? 'urn:uuid:${_uuid(livre.titre + livre.auteur)}';
  final images = <String, (String, Uint8List)>{}; // chemin roman → (nom dans l'ePub, octets)
  final chapitres = <String>[];

  // Notes : appel <a epub:type="noteref"> ; la note dans un <aside epub:type="footnote"> (bas de page :
  // la liseuse l'ouvre d'un toucher), en fin de chapitre, ou dans notes.xhtml (fin du livre).
  var idNote = 0; // identifiant unique dans le livre
  var n = 0; // numéro affiché
  var fichierCourant = '';
  final notesChapitre = StringBuffer();
  final notesLivre = StringBuffer();
  String appel(String texte) {
    idNote++;
    n++;
    final ici = mp.notes == 'livre' ? 'notes.xhtml' : '';
    final retour = mp.notes == 'livre' ? fichierCourant : '';
    final note = '<p><a href="$retour#r$idNote">$n.</a> ${_x(texte)}</p>';
    if (mp.notes == 'bas') {
      notesChapitre.write('<aside epub:type="footnote" id="n$idNote" class="note">$note</aside>\n');
    } else {
      (mp.notes == 'livre' ? notesLivre : notesChapitre)
          .write('<li epub:type="${mp.notes == 'livre' ? 'endnote' : 'footnote'}" id="n$idNote">$note</li>\n');
    }
    return '<a epub:type="noteref" href="$ici#n$idNote" id="r$idNote" class="appel"><sup>$n</sup></a>';
  }

  String enLigne(BlocLivre b) => b.segments.map((s) {
        if (s.note != null) return appel(s.note!);
        var t = _x(s.texte);
        if (s.surligne) t = '<mark>$t</mark>';
        if (s.barre) t = '<s>$t</s>';
        if (s.souligne) t = '<u>$t</u>';
        if (s.italique) t = '<em>$t</em>';
        if (s.gras) t = '<strong>$t</strong>';
        return t;
      }).join();

  String classes(BlocLivre b) {
    final a = mp.aligner(b);
    final c = [
      if (a != 'justify' && a != 'left') a,
      if (a == 'left' && mp.alignement == 'justifie') 'left',
      if (!mp.avecAlinea(b) && b.nature == NatureBloc.paragraphe) 'sans-alinea',
    ];
    return c.isEmpty ? '' : ' class="${c.join(' ')}"';
  }

  for (final (iChap, c) in livre.chapitres.indexed) {
    final sb = StringBuffer();
    fichierCourant = 'chapitre${iChap + 1}.xhtml';
    if (mp.notesParChapitre) n = 0;
    notesChapitre.clear();
    var liste = '';
    void fermerListe() {
      if (liste.isNotEmpty) sb.write('</$liste>\n');
      liste = '';
    }

    final lettrineEpub = mp.lettrineDe(c);
    for (final (iBloc, b) in c.blocs.indexed) {
      final voulue = switch (b.nature) { NatureBloc.puce => 'ul', NatureBloc.numero => 'ol', _ => '' };
      if (voulue != liste) {
        fermerListe();
        if (voulue.isNotEmpty) sb.write('<$voulue>\n');
        liste = voulue;
      }
      switch (b.nature) {
        case NatureBloc.separateur:
          sb.write('<p class="separateur">⁂</p>\n');
        case NatureBloc.image:
          final octets = livre.lireImage(b.image!);
          if (octets == null) continue;
          final img = images.putIfAbsent(b.image!, () => ('images/image${images.length + 1}.${b.image!.split('.').last.toLowerCase()}', octets));
          sb.write('<figure><img src="${img.$1}" alt="${_x(b.legende)}"/>'
              '${b.legende.isEmpty ? '' : '<figcaption>${_x(b.legende)}</figcaption>'}</figure>\n');
        case NatureBloc.intertitre:
          final n = (b.niveau + 1).clamp(2, 4);
          sb.write('<h$n${classes(b)}>${enLigne(b)}</h$n>\n');
        case NatureBloc.citation:
          sb.write('<blockquote><p${classes(b)}>${enLigne(b)}</p></blockquote>\n');
        case NatureBloc.puce || NatureBloc.numero:
          sb.write('<li>${enLigne(b)}</li>\n');
        case NatureBloc.paragraphe when lettrineEpub != null && lettrineEpub.$1 == iBloc:
          sb.write('<p class="lettrine${b.align == null ? '' : ' ${b.align}'}">${enLigne(b)}</p>\n');
        case NatureBloc.paragraphe:
          sb.write('<p${classes(b)}>${enLigne(b)}</p>\n');
      }
    }
    fermerListe();
    if (notesChapitre.isNotEmpty) {
      sb.write(mp.notes == 'bas'
          ? '$notesChapitre'
          : '<section epub:type="endnotes" class="notes"><h2>$_titreNotes</h2><ol>\n$notesChapitre</ol></section>\n');
    }
    chapitres.add(_xhtml(
      '${_titreChapitre(c)}${c.titre.isEmpty ? '' : '. ${c.titre}'}',
      '${c.parties.map((p) => '<section epub:type="part" class="partie"><h1>${_x(p)}</h1></section>\n').join()}'
      '<section epub:type="chapter"><h1>${[
        if (mp.entete(c).$1 != null) '<span class="numero">${_x(mp.entete(c).$1!)}</span>',
        if (mp.entete(c).$2 != null) _x(mp.entete(c).$2!),
      ].join('<br/>')}</h1>\n$sb</section>',
    ));
  }

  final titre = _xhtml(livre.titre,
      '<section epub:type="titlepage" class="titre"><h1>${_x(livre.titre)}</h1>${livre.auteur.isEmpty ? '' : '<p class="auteur">${_x(livre.auteur)}</p>'}</section>');

  final css = 'body { font-family: "${mp.police}", serif; line-height: ${mp.interligne}; margin: 0 4%; }\n'
      'p { margin: 0 0 ${mp.espaceParagraphe}em 0; text-indent: ${mp.alineaCm}cm; '
      'text-align: ${mp.alignement == 'justifie' ? 'justify' : 'left'}; ${mp.cesure ? 'hyphens: auto; -epub-hyphens: auto;' : 'hyphens: manual; -epub-hyphens: manual;'} }\n'
      'p.lettrine { text-indent: 0; }\n'
      'p.lettrine::first-letter { float: left; font-size: 3.3em; line-height: 0.85; margin: 0.06em 0.08em 0 0; }\n'
      'p.sans-alinea, figure p, li p { text-indent: 0; }\n'
      'p.center, h2.center, h3.center, h4.center { text-align: center; text-indent: 0; }\n'
      'p.right { text-align: right; text-indent: 0; }\n'
      'p.left { text-align: left; }\n'
      'h1 { text-align: center; margin: 3em 0 2em 0; font-size: 1.5em; font-weight: 600; page-break-before: always; }\n'
      'h1 .numero { font-size: 0.75em; font-weight: normal; }\n'
      'h2, h3, h4 { margin: 1.2em 0 0.6em 0; font-weight: 600; page-break-after: avoid; }\n'
      'p.separateur { text-align: center; text-indent: 0; margin: 1em 0; }\n'
      'figure { margin: 1em 0; text-align: center; }\n'
      'figure img { max-width: 80%; max-height: 60vh; }\n'
      'figcaption { font-style: italic; font-size: 0.85em; }\n'
      'blockquote { margin: 0.5em 2em; font-style: italic; }\n'
      '.titre { text-align: center; margin-top: 30%; }\n'
      '.partie { text-align: center; margin: 30% 0; page-break-after: always; }\n'
      '.titre h1 { page-break-before: avoid; font-size: 2em; }\n'
      '.auteur { text-align: center; text-indent: 0; font-size: 1.2em; }\n'
      'a.appel { text-decoration: none; }\n'
      'aside.note p, .notes p { text-indent: 0; font-size: 0.85em; }\n'
      '.notes ol { list-style: none; padding: 0; }\n'
      'nav ol { list-style: none; padding: 0; } nav li { margin: 0.3em 0; } nav li.regroupement { font-weight: 600; margin-top: 0.8em; }\n';

  final nav = _xhtml(_titreSommaire, '<nav epub:type="toc" id="toc"><h1>$_titreSommaire</h1><ol>'
      '${[for (final (i, c) in livre.chapitres.indexed) ...[
          for (final p in c.parties) '<li class="regroupement"><a href="chapitre${i + 1}.xhtml">${_x(p)}</a></li>',
          '<li><a href="chapitre${i + 1}.xhtml">${_x(_titreComplet(c))}</a></li>',
        ]].join()}'
      '${notesLivre.isEmpty ? '' : '<li><a href="notes.xhtml">$_titreNotes</a></li>'}'
      '</ol></nav>');
  final pageNotes = notesLivre.isEmpty
      ? null
      : _xhtml(_titreNotes, '<section epub:type="endnotes" class="notes"><h1>$_titreNotes</h1><ol>\n$notesLivre</ol></section>');
  // Le sommaire n'est dans le fil de lecture que si on l'a demandé (au début ou à la fin).
  final navDansLeFil = switch (mp.sommaire) { 'debut' => '<itemref idref="nav"/>', 'fin' => '', _ => '<itemref idref="nav" linear="no"/>' };

  final maintenant = DateTime.now().toUtc().toIso8601String().split('.').first;
  final opf = '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="fr">'
      '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">${_x(id)}</dc:identifier>'
      '<dc:title>${_x(livre.titre)}</dc:title>${livre.auteur.isEmpty ? '' : '<dc:creator>${_x(livre.auteur)}</dc:creator>'}'
      '<dc:language>fr</dc:language><meta property="dcterms:modified">${maintenant}Z</meta></metadata><manifest>'
      '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
      '<item id="css" href="livre.css" media-type="text/css"/>'
      '<item id="titre" href="titre.xhtml" media-type="application/xhtml+xml"/>'
      '${[for (var i = 1; i <= chapitres.length; i++) '<item id="c$i" href="chapitre$i.xhtml" media-type="application/xhtml+xml"/>'].join()}'
      '${pageNotes == null ? '' : '<item id="notes" href="notes.xhtml" media-type="application/xhtml+xml"/>'}'
      '${[for (final (i, img) in images.values.indexed) '<item id="img${i + 1}" href="${img.$1}" media-type="${typeImage(img.$1)}"/>'].join()}'
      '</manifest><spine><itemref idref="titre"/>$navDansLeFil'
      '${[for (var i = 1; i <= chapitres.length; i++) '<itemref idref="c$i"/>'].join()}'
      '${pageNotes == null ? '' : '<itemref idref="notes"/>'}'
      '${mp.sommaire == 'fin' ? '<itemref idref="nav"/>' : ''}'
      '</spine></package>';

  final archive = Archive();
  // « mimetype » doit être le premier fichier, non compressé.
  final mime = utf8.encode('application/epub+zip');
  archive.addFile(ArchiveFile.noCompress('mimetype', mime.length, mime));
  void ajouter(String nom, List<int> octets) => archive.addFile(ArchiveFile(nom, octets.length, octets));
  ajouter('META-INF/container.xml', utf8.encode('<?xml version="1.0" encoding="UTF-8"?>\n'
      '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
      '<rootfiles><rootfile full-path="OEBPS/livre.opf" media-type="application/oebps-package+xml"/></rootfiles></container>'));
  ajouter('OEBPS/livre.opf', utf8.encode(opf));
  ajouter('OEBPS/nav.xhtml', utf8.encode(nav));
  ajouter('OEBPS/livre.css', utf8.encode(css));
  ajouter('OEBPS/titre.xhtml', utf8.encode(titre));
  if (pageNotes != null) ajouter('OEBPS/notes.xhtml', utf8.encode(pageNotes));
  for (final (i, c) in chapitres.indexed) {
    ajouter('OEBPS/chapitre${i + 1}.xhtml', utf8.encode(c));
  }
  for (final img in images.values) {
    ajouter('OEBPS/${img.$1}', img.$2);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _xhtml(String titre, String corps) => '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<!DOCTYPE html>\n<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="fr" lang="fr">'
    '<head><meta charset="UTF-8"/><title>${_x(titre)}</title><link rel="stylesheet" type="text/css" href="livre.css"/></head>'
    '<body>\n$corps\n</body></html>';

/// Identifiant stable dérivé du titre (pour qu'une liseuse reconnaisse les nouvelles versions).
String _uuid(String graine) {
  var h = 0xcbf29ce484222325;
  final octets = <int>[];
  for (var tour = 0; tour < 2; tour++) {
    for (final c in utf8.encode('$graine$tour')) {
      h = ((h ^ c) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    for (var i = 0; i < 8; i++) {
      octets.add((h >> (8 * i)) & 0xff);
    }
  }
  octets[6] = (octets[6] & 0x0f) | 0x50;
  octets[8] = (octets[8] & 0x3f) | 0x80;
  final hex = octets.map((o) => o.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

// ----------------------------------------------------------------------- PDF

/// Les quatre styles d'une police TrueType, et les polices de secours.
class PolicesPdf {
  PolicesPdf({
    required this.normal,
    required this.italique,
    required this.gras,
    required this.grasItalique,
    this.secours = const [],
  });
  final ByteData normal;
  final ByteData italique;
  final ByteData gras;
  final ByteData grasItalique;

  /// Polices TrueType pour les caractères absents de la police du livre (lettres
  /// mathématiques « stylées » 𝓐 𝔄 𝔸, symboles ★ ✓ ♥…). Elles sont incorporées comme
  /// les autres, et seulement pour les caractères employés.
  final List<ByteData> secours;
}

/// Producteur inscrit dans le PDF (dictionnaire d'informations et métadonnées XMP,
/// qui doivent concorder pour la norme PDF/A).
const _producteurPdf = 'Graphiarium';

String _xmlEchappe(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Date au format XMP (UTC), à la seconde, comme celle du dictionnaire d'informations.
String _dateXmp(DateTime d) {
  final u = d.toUtc();
  String n(int v, [int l = 2]) => v.toString().padLeft(l, '0');
  return '${n(u.year, 4)}-${n(u.month)}-${n(u.day)}T${n(u.hour)}:${n(u.minute)}:${n(u.second)}Z';
}

/// Métadonnées XMP d'un PDF/A-2b : identification de la norme, et les mêmes titre,
/// auteur, producteur et dates que le dictionnaire d'informations.
XmlDocument metadonneesPdfA({required String? titre, required String? auteur, required String producteur, required DateTime date}) {
  final d = _dateXmp(date);
  return XmlDocument.parse('''<?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
<x:xmpmeta xmlns:x="adobe:ns:meta/">
<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/" xmlns:pdf="http://ns.adobe.com/pdf/1.3/" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
<pdfaid:part>2</pdfaid:part>
<pdfaid:conformance>B</pdfaid:conformance>
<pdf:Producer>${_xmlEchappe(producteur)}</pdf:Producer>
<xmp:CreatorTool>$_producteurPdf</xmp:CreatorTool>
<xmp:CreateDate>$d</xmp:CreateDate>
<xmp:ModifyDate>$d</xmp:ModifyDate>
<xmp:MetadataDate>$d</xmp:MetadataDate>
<dc:format>application/pdf</dc:format>
${titre == null ? '' : '<dc:title><rdf:Alt><rdf:li xml:lang="x-default">${_xmlEchappe(titre)}</rdf:li></rdf:Alt></dc:title>'}
${auteur == null ? '' : '<dc:creator><rdf:Seq><rdf:li>${_xmlEchappe(auteur)}</rdf:li></rdf:Seq></dc:creator>'}
</rdf:Description>
</rdf:RDF>
</x:xmpmeta>
<?xpacket end="w"?>''');
}

/// Fait du document un PDF/A-2b (archivage, imprimeurs) : métadonnées XMP concordant
/// avec le dictionnaire d'informations, et profil de couleur sRGB incorporé comme
/// intention de sortie. Les polices sont toujours incorporées (TrueType, sous-ensemble
/// des caractères employés) et les images gardent leur pleine résolution : c'est le
/// PDF « standard (publication en ligne et impression) », pas « taille minimale ».
pw.Document documentPdfA({required String titre, required String auteur, required pw.ThemeData theme, DateTime? date}) {
  // Les dates du PDF sont à la seconde : la même valeur des deux côtés.
  final maintenant = date ?? DateTime.now();
  final instant = DateTime.fromMillisecondsSinceEpoch(maintenant.millisecondsSinceEpoch ~/ 1000 * 1000, isUtc: true);
  final t = titre.trim().isEmpty ? null : titre.trim();
  final a = auteur.trim().isEmpty ? null : auteur.trim();
  final doc = pw.Document(theme: theme);
  final info = PdfInfo(doc.document, title: t, author: a, creator: _producteurPdf, producer: _producteurPdf);
  info.params['/CreationDate'] = PdfString.fromDate(instant);
  info.params['/ModDate'] = PdfString.fromDate(instant);
  // Le producteur que le paquet pdf écrit réellement (il y ajoute son nom).
  final producteur = _texteChainePdf(info.params['/Producer']);
  PdfMetadata(doc.document, metadonneesPdfA(titre: t, auteur: a, producteur: producteur, date: instant));
  PdfaColorProfile(doc.document, base64Decode(profilSrgbBase64));
  return doc;
}

/// Texte d'une chaîne PDF du dictionnaire d'informations.
String _texteChainePdf(Object? valeur) {
  if (valeur is! PdfString) return '';
  final o = valeur.value;
  if (o.length >= 2 && o[0] == 0xFE && o[1] == 0xFF) {
    return String.fromCharCodes([for (var i = 2; i + 1 < o.length; i += 2) (o[i] << 8) | o[i + 1]]);
  }
  return latin1.decode(o);
}

/// Le livre au format PDF, prêt à imprimer, au format choisi.
Future<Uint8List> exporterPdf(Livre livre, MiseEnPage mp, PolicesPdf polices) async =>
    (await _pdfStable(livre, mp, polices)).octets;

/// Page où commence chaque ligne du sommaire ([entreesSommaire]) dans le PDF : sert aussi
/// à remplir le sommaire des exports Word et LibreOffice.
Future<List<int>> pagesDuSommaire(Livre livre, MiseEnPage mp, PolicesPdf polices) async =>
    (await _pdfStable(livre, mp, polices)).pagesEntrees;

typedef _PassePdf = ({Uint8List octets, List<int> pagesEntrees, Map<int, int> pagesNotes});

/// Le sommaire (numéros de page) et les notes de bas de page (posées sous la page où se
/// trouve leur appel) dépendent de la mise en pages : on recommence jusqu'à ce qu'elle ne
/// change plus (deux ou trois passes en général).
Future<_PassePdf> _pdfStable(Livre livre, MiseEnPage mp, PolicesPdf polices) async {
  var r = await _passePdf(livre, mp, polices, null, const {});
  final plusieursPasses = mp.sommaire != 'aucun' || (mp.notes == 'bas' && livre.tousLesBlocs.any((b) => b.segments.any((s) => s.note != null)));
  if (!plusieursPasses) return r;
  for (var passe = 0; passe < 5; passe++) {
    final suivante = await _passePdf(livre, mp, polices, r.pagesEntrees, r.pagesNotes);
    final stable = _memesListes(suivante.pagesEntrees, r.pagesEntrees) && _memesTables(suivante.pagesNotes, r.pagesNotes);
    r = suivante;
    if (stable) break;
  }
  return r;
}

bool _memesListes(List<int> a, List<int> b) => a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);
bool _memesTables(Map<int, int> a, Map<int, int> b) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// Repère invisible posé à l'endroit d'un appel de note : note la page où il est dessiné.
class _ReperePage extends pw.Widget {
  _ReperePage(this.id, this.releve);
  final int id;
  final Map<int, int> releve;

  @override
  void layout(pw.Context context, pw.BoxConstraints constraints, {bool parentUsesSize = false}) {
    box = PdfRect.zero;
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    releve[id] = context.pageNumber;
  }
}

Future<_PassePdf> _passePdf(Livre livre, MiseEnPage mp, PolicesPdf polices, List<int>? pagesConnues, Map<int, int> pagesNotesConnues) async {
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(polices.normal),
    italic: pw.Font.ttf(polices.italique),
    bold: pw.Font.ttf(polices.gras),
    boldItalic: pw.Font.ttf(polices.grasItalique),
    fontFallback: [for (final s in polices.secours) pw.Font.ttf(s)],
  );
  final format = PdfPageFormat(mp.largeurCm * PdfPageFormat.cm, mp.hauteurCm * PdfPageFormat.cm, marginAll: mp.margeCm * PdfPageFormat.cm);
  final doc = documentPdfA(titre: livre.titre, auteur: livre.auteur, theme: theme);
  final t = mp.taillePt;
  final interligne = (mp.interligne - 1) * t; // espace ajouté entre les lignes
  final base = pw.TextStyle(fontSize: t, lineSpacing: interligne);
  final espace = mp.espaceParagraphe * t * mp.interligne;

  // La police embarquée n'a pas toujours l'espace fine insécable.
  String nettoyer(String s) => s.replaceAll(' ', ' ');

  final largeurUtile = format.availableWidth;

  pw.TextAlign aligne(BlocLivre b) => switch (mp.aligner(b)) {
        'center' => pw.TextAlign.center,
        'right' => pw.TextAlign.right,
        'justify' => pw.TextAlign.justify,
        _ => pw.TextAlign.left,
      };

  // Notes : numéro en exposant dans le texte ; texte en bas de la page (d'après la passe
  // précédente), à la fin du chapitre ou à la fin du livre.
  var idNote = 0;
  var n = 0;
  final textesNotes = <int, (int, String)>{}; // id → (numéro, texte)
  final pagesNotes = <int, int>{}; // id → page, relevé au dessin
  final notesChapitre = <(int, String)>[];
  final notesLivre = <(int, String)>[];
  pw.InlineSpan appel(String texte) {
    idNote++;
    n++;
    textesNotes[idNote] = (n, texte);
    if (mp.notes == 'chapitre') notesChapitre.add((n, texte));
    if (mp.notes == 'livre') notesLivre.add((n, texte));
    return pw.TextSpan(children: [
      pw.WidgetSpan(child: _ReperePage(idNote, pagesNotes)),
      pw.TextSpan(text: '$n', style: pw.TextStyle(fontSize: t * 0.6), baseline: t * 0.35),
    ]);
  }

  pw.Widget listeNotes(List<(int, String)> notes, {double taille = 0.85}) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (k, texte) in notes)
            pw.Padding(
              padding: pw.EdgeInsets.only(bottom: t * 0.2),
              child: pw.RichText(
                overflow: pw.TextOverflow.span,
                text: pw.TextSpan(style: pw.TextStyle(fontSize: t * taille), text: '$k. ${nettoyer(texte)}'),
              ),
            ),
        ],
      );

  // Pied de page : notes de la page (bas de page), puis le numéro.
  pw.Widget pied(pw.Context ctx) {
    final ici = mp.notes == 'bas'
        ? [
            for (final e in pagesNotesConnues.entries)
              if (e.value == ctx.pageNumber && textesNotes.containsKey(e.key)) textesNotes[e.key]!,
          ]
        : const <(int, String)>[];
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (ici.isNotEmpty) ...[
        pw.Container(width: largeurUtile * 0.3, height: 0.5, color: PdfColors.grey700, margin: pw.EdgeInsets.only(top: t * 0.5, bottom: t * 0.3)),
        listeNotes(ici, taille: 0.8),
      ],
      pw.Center(child: pw.Text('${ctx.pageNumber}', style: pw.TextStyle(fontSize: t * 0.8))),
    ]);
  }

  List<pw.InlineSpan> spans(BlocLivre b) => [
        for (final s in b.segments)
          if (s.note != null)
            appel(s.note!)
          else
          pw.TextSpan(
            text: nettoyer(s.texte),
            style: pw.TextStyle(
              fontWeight: s.gras ? pw.FontWeight.bold : null,
              fontStyle: s.italique ? pw.FontStyle.italic : null,
              background: s.surligne ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFFFF59D)) : null,
              decoration: pw.TextDecoration.combine([
                if (s.souligne) pw.TextDecoration.underline,
                if (s.barre) pw.TextDecoration.lineThrough,
              ]),
            ),
          ),
      ];

  // Pleine largeur (sans empêcher un long paragraphe de passer à la page suivante) :
  // nécessaire pour centrer, aligner à droite ou justifier.
  pw.Widget plein(pw.Widget enfant) => pw.ConstrainedBox(constraints: pw.BoxConstraints(minWidth: largeurUtile), child: enfant);

  // Page de titre.
  doc.addPage(pw.Page(
    pageFormat: format,
    build: (_) => pw.Column(children: [
      pw.SizedBox(height: format.availableHeight * 0.3),
      pw.Text(nettoyer(livre.titre), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 2.2, fontWeight: pw.FontWeight.bold)),
      if (livre.auteur.isNotEmpty) pw.SizedBox(height: t * 2),
      if (livre.auteur.isNotEmpty) pw.Text(nettoyer(livre.auteur), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 1.3)),
      if (mp.garde.isNotEmpty) pw.SizedBox(height: t * 3),
      for (final l in mp.garde) pw.Text(nettoyer(l), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t)),
    ]),
  ));

  int pages() => doc.document.pdfPageList.pages.length;
  // Belle page : une page blanche si la prochaine page serait paire.
  void bellePage() {
    if (mp.bellePage && pages().isOdd) doc.addPage(pw.Page(pageFormat: format, build: (_) => pw.SizedBox()));
  }

  final entrees = entreesSommaire(livre);
  final pagesEntrees = <int>[];
  void sommaire() {
    bellePage();
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      footer: pied,
      build: (_) => [
        pw.SizedBox(height: format.availableHeight * 0.1),
        pw.Center(child: pw.Text(_titreSommaire, style: pw.TextStyle(fontSize: t * 1.4, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: t * 2),
        for (final (i, e) in entrees.indexed)
          pw.Padding(
            padding: pw.EdgeInsets.only(bottom: t * 0.4, top: e.regroupement && i > 0 ? t * 0.6 : 0),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Expanded(
                child: pw.Text(nettoyer(e.libelle),
                    style: pw.TextStyle(fontSize: t, fontWeight: e.regroupement ? pw.FontWeight.bold : null)),
              ),
              pw.SizedBox(width: t),
              // Première passe : des numéros factices, de la même largeur.
              pw.Text(pagesConnues != null && i < pagesConnues.length ? '${pagesConnues[i]}' : '000', style: pw.TextStyle(fontSize: t)),
            ]),
          ),
      ],
    ));
  }

  if (mp.sommaire == 'debut') sommaire();

  for (final c in livre.chapitres) {
    if (mp.notesParChapitre) n = 0;
    notesChapitre.clear();
    for (final partie in c.parties) {
      bellePage();
      pagesEntrees.add(pages() + 1);
      doc.addPage(pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(children: [
          pw.SizedBox(height: format.availableHeight * 0.35),
          pw.Text(nettoyer(partie), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 2, fontWeight: pw.FontWeight.bold)),
        ]),
      ));
    }
    bellePage();
    pagesEntrees.add(pages() + 1);
    final enfants = <pw.Widget>[
      pw.SizedBox(height: format.availableHeight * 0.2),
      if (mp.entete(c).$1 != null) pw.Center(child: pw.Text(mp.entete(c).$1!, style: pw.TextStyle(fontSize: t * 1.1))),
      if (mp.entete(c).$1 != null && mp.entete(c).$2 != null) pw.SizedBox(height: t * 0.5),
      if (mp.entete(c).$2 != null)
        pw.Text(nettoyer(mp.entete(c).$2!), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 1.6, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: t * mp.interligne * 2),
    ];
    final lettrinePdf = mp.lettrineDe(c);
    var numero = 0;
    for (final (iBloc, b) in c.blocs.indexed) {
      if (b.nature != NatureBloc.numero) numero = 0;
      switch (b.nature) {
        case NatureBloc.separateur:
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.symmetric(vertical: t * 0.6),
            child: pw.Center(child: pw.Text('*   *   *', style: base)),
          ));
        case NatureBloc.image:
          final octets = livre.lireImage(b.image!);
          if (octets == null || !(typeImage(b.image!) == 'image/png' || typeImage(b.image!) == 'image/jpeg')) continue;
          try {
            final img = pw.MemoryImage(octets);
            enfants.add(pw.Padding(
              padding: pw.EdgeInsets.symmetric(vertical: t * 0.6),
              child: pw.Column(children: [
                pw.Image(img, width: largeurUtile * 0.8, height: format.availableHeight * 0.6, fit: pw.BoxFit.contain),
                if (b.legende.isNotEmpty) pw.SizedBox(height: t * 0.3),
                if (b.legende.isNotEmpty)
                  pw.Text(nettoyer(b.legende), style: pw.TextStyle(fontSize: t * 0.85, fontStyle: pw.FontStyle.italic)),
              ]),
            ));
          } catch (_) {}
        case NatureBloc.intertitre:
          final e = [1.4, 1.25, 1.1][(b.niveau - 1).clamp(0, 2)];
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.only(top: t, bottom: t * 0.5),
            child: pw.RichText(
              overflow: pw.TextOverflow.span, // un long paragraphe continue sur la page suivante
              textAlign: aligne(b),
              text: pw.TextSpan(style: base.copyWith(fontSize: t * e, fontWeight: pw.FontWeight.bold), children: spans(b)),
            ),
          ));
        case NatureBloc.citation:
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.fromLTRB(t * 2, 0, t * 2, espace),
            child: pw.RichText(
              overflow: pw.TextOverflow.span, // un long paragraphe continue sur la page suivante
              textAlign: aligne(b),
              text: pw.TextSpan(style: base.copyWith(fontStyle: pw.FontStyle.italic), children: spans(b)),
            ),
          ));
        case NatureBloc.puce || NatureBloc.numero:
          if (b.nature == NatureBloc.numero) numero++;
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.only(left: t, bottom: espace),
            child: pw.RichText(
              overflow: pw.TextOverflow.span, // un long paragraphe continue sur la page suivante
              text: pw.TextSpan(style: base, children: [
                pw.TextSpan(text: b.nature == NatureBloc.puce ? '•  ' : '$numero.  '),
                ...spans(b),
              ]),
            ),
          ));
        case NatureBloc.paragraphe when lettrinePdf != null && lettrinePdf.$1 == iBloc:
          // PDF : initiale agrandie sur la première ligne (lettrine « montante »).
          final premier = b.segments.first;
          final reste = BlocLivre(b.nature, segments: sansInitiale(b, lettrinePdf.$2), align: b.align);
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.only(bottom: espace),
            child: pw.RichText(
              overflow: pw.TextOverflow.span,
              textAlign: aligne(b),
              text: pw.TextSpan(style: base, children: [
                pw.TextSpan(
                  text: nettoyer(premier.texte.substring(0, lettrinePdf.$2)),
                  style: pw.TextStyle(fontSize: t * 2.6, fontWeight: premier.gras ? pw.FontWeight.bold : null),
                ),
                ...spans(reste),
              ]),
            ),
          ));
        case NatureBloc.paragraphe:
          enfants.add(pw.Padding(
            padding: pw.EdgeInsets.only(bottom: espace),
            child: pw.RichText(
              overflow: pw.TextOverflow.span, // un long paragraphe continue sur la page suivante
              textAlign: aligne(b),
              text: pw.TextSpan(style: base, children: [
                if (mp.avecAlinea(b)) pw.WidgetSpan(child: pw.SizedBox(width: mp.alineaCm * PdfPageFormat.cm, height: 1)),
                ...spans(b),
              ]),
            ),
          ));
      }
    }
    if (notesChapitre.isNotEmpty) {
      enfants.add(pw.Padding(
        padding: pw.EdgeInsets.only(top: t, bottom: t * 0.5),
        child: pw.Center(child: pw.Text(_titreNotes, style: pw.TextStyle(fontSize: t, fontWeight: pw.FontWeight.bold))),
      ));
      enfants.add(listeNotes([...notesChapitre]));
    }
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      footer: pied,
      build: (_) => [for (final e in enfants) plein(e)],
    ));
  }
  if (notesLivre.isNotEmpty) {
    bellePage();
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      footer: pied,
      build: (_) => [
        pw.SizedBox(height: format.availableHeight * 0.1),
        pw.Center(child: pw.Text(_titreNotes, style: pw.TextStyle(fontSize: t * 1.4, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: t * 2),
        plein(listeNotes(notesLivre)),
      ],
    ));
  }
  if (mp.sommaire == 'fin') sommaire();
  final octets = await doc.save();
  return (octets: octets, pagesEntrees: pagesEntrees, pagesNotes: pagesNotes);
}

// ----------------------------------------------------------------------- ODT

/// Le livre au format OpenDocument (.odt), le format natif de LibreOffice Writer.
/// [pagesSommaire] : page de chaque ligne du sommaire (voir [pagesDuSommaire]), affichées en
/// attendant une mise à jour dans LibreOffice (clic droit sur le sommaire → Mettre à jour l'index).
Uint8List exporterOdt(Livre livre, MiseEnPage mp, {List<int>? pagesSommaire}) {
  final images = <String, (String, Uint8List, (int, int))>{}; // chemin roman → (nom, octets, taille)
  final corps = StringBuffer();
  final stylesAuto = <String, String>{}; // clé → nom du style automatique

  String styleTexte(Segment s) {
    if (!s.gras && !s.italique && !s.souligne && !s.barre && !s.surligne) return '';
    final cle = 'T${s.gras ? 'g' : ''}${s.italique ? 'i' : ''}${s.souligne ? 's' : ''}${s.barre ? 'b' : ''}${s.surligne ? 'h' : ''}';
    stylesAuto.putIfAbsent(cle, () => '<style:style style:name="$cle" style:family="text"><style:text-properties'
        '${s.gras ? ' fo:font-weight="bold"' : ''}${s.italique ? ' fo:font-style="italic"' : ''}'
        '${s.souligne ? ' style:text-underline-style="solid" style:text-underline-width="auto" style:text-underline-color="font-color"' : ''}'
        '${s.barre ? ' style:text-line-through-style="solid"' : ''}${s.surligne ? ' fo:background-color="#fff59d"' : ''}/></style:style>');
    return cle;
  }

  String texte(String t) => _x(t)
      .replaceAllMapped(RegExp(r' {2,}'), (m) => ' <text:s text:c="${m[0]!.length - 1}"/>')
      .replaceAll('\t', '<text:tab/>');

  // Notes : vraies notes de bas de page ou de fin de document de LibreOffice ; en fin de
  // chapitre, numéro en exposant et liste à la fin du chapitre.
  var idNote = 0;
  var n = 0;
  final notesChapitre = <(int, String)>[];
  String appel(String texte) {
    n++;
    idNote++;
    if (mp.notes == 'chapitre') {
      notesChapitre.add((n, texte));
      return '<text:span text:style-name="Exposant">$n</text:span>';
    }
    final classe = mp.notes == 'livre' ? 'endnote' : 'footnote';
    return '<text:note text:id="n$idNote" text:note-class="$classe"><text:note-citation>$n</text:note-citation>'
        '<text:note-body><text:p text:style-name="${mp.notes == 'livre' ? 'Endnote' : 'Footnote'}">${texte.isEmpty ? '' : _x(texte)}</text:p></text:note-body></text:note>';
  }

  String spans(BlocLivre b) => b.segments.map((s) {
        if (s.note != null) return appel(s.note!);
        final st = styleTexte(s);
        return st.isEmpty ? texte(s.texte) : '<text:span text:style-name="$st">${texte(s.texte)}</text:span>';
      }).join();

  String styleParagraphe(BlocLivre b, {int? lettrine}) {
    final a = mp.aligner(b);
    final alinea = mp.avecAlinea(b) && lettrine == null;
    final cle = 'P${b.nature.name}$a${alinea ? 'r' : ''}${lettrine == null ? '' : 'L$lettrine'}';
    final parent = switch (b.nature) {
      NatureBloc.intertitre => 'Intertitre${b.niveau.clamp(1, 3)}',
      NatureBloc.citation => 'Citation',
      NatureBloc.separateur => 'Separateur',
      NatureBloc.image => 'Legende',
      _ => 'Texte',
    };
    final fo = switch (a) { 'center' => 'center', 'right' => 'end', 'justify' => 'justify', _ => 'start' };
    stylesAuto.putIfAbsent(cle, () => '<style:style style:name="$cle" style:family="paragraph" style:parent-style-name="$parent">'
        '<style:paragraph-properties fo:text-align="$fo" fo:text-indent="${alinea ? mp.alineaCm : 0}cm">'
        '${lettrine == null ? '' : '<style:drop-cap style:length="$lettrine" style:lines="3" style:distance="0.1cm"/>'}'
        '</style:paragraph-properties></style:style>');
    return cle;
  }

  // Repère de sommaire placé dans un titre (le sommaire est fait de ces repères).
  String repere(String libelle) => '<text:toc-mark text:string-value="${_x(libelle)}" text:outline-level="1"/>';

  void sommaire() {
    final entrees = entreesSommaire(livre);
    corps.write('<text:table-of-content text:style-name="SectionSommaire" text:protected="true" text:name="Sommaire">'
        '<text:table-of-content-source text:outline-level="1" text:use-outline-level="false" text:use-index-marks="true">'
        '<text:index-title-template text:style-name="TitreSommaire">$_titreSommaire</text:index-title-template>'
        '<text:table-of-content-entry-template text:outline-level="1" text:style-name="EntreeSommaire">'
        '<text:index-entry-text/><text:index-entry-tab-stop style:type="right" style:leader-char="."/><text:index-entry-page-number/>'
        '</text:table-of-content-entry-template></text:table-of-content-source><text:index-body>'
        '<text:index-title text:style-name="SectionSommaire" text:name="Sommaire_titre"><text:p text:style-name="TitreSommaire">$_titreSommaire</text:p></text:index-title>');
    for (final (i, e) in entrees.indexed) {
      final page = pagesSommaire != null && i < pagesSommaire.length ? '${pagesSommaire[i]}' : '';
      corps.write('<text:p text:style-name="EntreeSommaire">${texte(e.libelle)}<text:tab/>$page</text:p>');
    }
    corps.write('</text:index-body></text:table-of-content>');
  }

  final largeurUtile = mp.largeurCm - 2 * mp.margeCm;
  corps.write('<text:p text:style-name="TitreLivre">${texte(livre.titre)}</text:p>');
  if (livre.auteur.isNotEmpty) corps.write('<text:p text:style-name="Auteur">${texte(livre.auteur)}</text:p>');
  for (final l in mp.garde) {
    corps.write('<text:p text:style-name="Garde">${texte(l)}</text:p>');
  }
  if (mp.sommaire == 'debut') sommaire();
  for (final c in livre.chapitres) {
    if (mp.notesParChapitre) n = 0;
    notesChapitre.clear();
    for (final partie in c.parties) {
      corps.write('<text:p text:style-name="Partie">${repere(partie)}${texte(partie)}</text:p>');
    }
    final (numeroOdt, titreOdt) = mp.entete(c);
    corps.write('<text:h text:style-name="Chapitre" text:outline-level="1">${repere(_titreComplet(c))}'
        '${[?numeroOdt, ?titreOdt].map(texte).join('<text:line-break/>')}</text:h>');
    String? liste;
    void fermer() {
      if (liste != null) corps.write('</text:list>');
      liste = null;
    }

    final lettrineOdt = mp.lettrineDe(c);
    for (final (iBloc, b) in c.blocs.indexed) {
      final voulue = switch (b.nature) { NatureBloc.puce => 'Puces', NatureBloc.numero => 'Numeros', _ => null };
      if (voulue != liste) {
        fermer();
        if (voulue != null) corps.write('<text:list text:style-name="$voulue">');
        liste = voulue;
      }
      switch (b.nature) {
        case NatureBloc.separateur:
          corps.write('<text:p text:style-name="Separateur">⁂</text:p>');
        case NatureBloc.image:
          final octets = livre.lireImage(b.image!);
          final dims = octets == null ? null : tailleImage(octets);
          if (octets == null || dims == null) continue;
          final img = images.putIfAbsent(b.image!,
              () => ('Pictures/image${images.length + 1}.${b.image!.split('.').last.toLowerCase()}', octets, dims));
          final l = largeurUtile * 0.8;
          final h = l * dims.$2 / dims.$1;
          final hMax = (mp.hauteurCm - 2 * mp.margeCm) * 0.6;
          final (lf, hf) = h > hMax ? (l * hMax / h, hMax) : (l, h);
          corps.write('<text:p text:style-name="Image"><draw:frame text:anchor-type="as-char" svg:width="${lf.toStringAsFixed(2)}cm" '
              'svg:height="${hf.toStringAsFixed(2)}cm"><draw:image xlink:href="${img.$1}" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"/>'
              '<svg:desc>${_x(b.legende)}</svg:desc></draw:frame></text:p>');
          if (b.legende.isNotEmpty) corps.write('<text:p text:style-name="Legende">${texte(b.legende)}</text:p>');
        case NatureBloc.intertitre:
          corps.write('<text:h text:style-name="${styleParagraphe(b)}" text:outline-level="${b.niveau + 1}">${spans(b)}</text:h>');
        case NatureBloc.puce || NatureBloc.numero:
          corps.write('<text:list-item><text:p text:style-name="Liste">${spans(b)}</text:p></text:list-item>');
        case NatureBloc.paragraphe when lettrineOdt != null && lettrineOdt.$1 == iBloc:
          corps.write('<text:p text:style-name="${styleParagraphe(b, lettrine: lettrineOdt.$2)}">${spans(b)}</text:p>');
        case NatureBloc.citation || NatureBloc.paragraphe:
          corps.write('<text:p text:style-name="${styleParagraphe(b)}">${spans(b)}</text:p>');
      }
    }
    fermer();
    if (notesChapitre.isNotEmpty) {
      corps.write('<text:p text:style-name="TitreNotes">$_titreNotes</text:p>');
      for (final (k, t) in notesChapitre) {
        corps.write('<text:p text:style-name="Footnote">$k. ${texte(t)}</text:p>');
      }
    }
  }
  if (mp.sommaire == 'fin') sommaire();

  const ns = 'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
      'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
      'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
      'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
      'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" '
      'xmlns:xlink="http://www.w3.org/1999/xlink" '
      'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0" office:version="1.3"';

  final contenu = '<?xml version="1.0" encoding="UTF-8"?>\n<office:document-content $ns>'
      '<office:automatic-styles>${stylesAuto.values.join()}</office:automatic-styles>'
      '<office:body><office:text>$corps</office:text></office:body></office:document-content>';

  final t = mp.taillePt;
  final ligne = '${(mp.interligne * 100).round()}%';
  final espace = '${(mp.espaceParagraphe * t * mp.interligne).toStringAsFixed(1)}pt';
  final police = _x(mp.police);
  final styles = '<?xml version="1.0" encoding="UTF-8"?>\n<office:document-styles $ns>'
      '<office:font-face-decls><style:font-face style:name="$police" svg:font-family="&apos;$police&apos;"/></office:font-face-decls>'
      '<office:styles>'
      '<style:default-style style:family="paragraph"><style:paragraph-properties fo:orphans="2" fo:widows="2"/>'
      '<style:text-properties style:font-name="$police" fo:font-size="${t}pt" fo:language="fr" fo:country="FR" fo:hyphenate="${mp.cesure}"/></style:default-style>'
      '<style:style style:name="Standard" style:family="paragraph" style:class="text"/>'
      '<style:style style:name="Texte" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:line-height="$ligne" fo:margin-top="0pt" fo:margin-bottom="$espace"/></style:style>'
      '<style:style style:name="Liste" style:family="paragraph" style:parent-style-name="Texte"/>'
      '<style:style style:name="Citation" style:family="paragraph" style:parent-style-name="Texte">'
      '<style:paragraph-properties fo:margin-left="1cm" fo:margin-right="1cm"/><style:text-properties fo:font-style="italic"/></style:style>'
      '<style:style style:name="Separateur" style:family="paragraph" style:parent-style-name="Texte">'
      '<style:paragraph-properties fo:text-align="center" fo:margin-top="${t * 0.6}pt" fo:margin-bottom="${t * 0.6}pt"/></style:style>'
      '<style:style style:name="Image" style:family="paragraph" style:parent-style-name="Separateur"/>'
      '<style:style style:name="Legende" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center" fo:margin-bottom="${t * 0.6}pt"/>'
      '<style:text-properties fo:font-style="italic" fo:font-size="${(t * 0.85).toStringAsFixed(1)}pt"/></style:style>'
      '<style:style style:name="TitreLivre" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center" fo:margin-top="${(mp.hauteurCm * 0.25).toStringAsFixed(1)}cm" fo:margin-bottom="${t * 2}pt"/>'
      '<style:text-properties fo:font-size="${t * 2.2}pt" fo:font-weight="bold"/></style:style>'
      '<style:style style:name="Auteur" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center"/><style:text-properties fo:font-size="${t * 1.3}pt"/></style:style>'
      '<style:style style:name="Garde" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center"/></style:style>'
      '<style:style style:name="Chapitre" style:family="paragraph" style:parent-style-name="Standard" style:default-outline-level="1"${mp.bellePage ? ' style:master-page-name="Droite"' : ''}>'
      '<style:paragraph-properties fo:text-align="center" ${mp.bellePage ? '' : 'fo:break-before="page" '}fo:margin-top="${(mp.hauteurCm * 0.15).toStringAsFixed(1)}cm" '
      'fo:margin-bottom="${t * mp.interligne * 2}pt" fo:keep-with-next="always"/>'
      '<style:text-properties fo:font-size="${t * 1.5}pt" fo:font-weight="bold"/></style:style>'
      '${[for (var i = 1; i <= 3; i++) '<style:style style:name="Intertitre$i" style:family="paragraph" style:parent-style-name="Texte" style:default-outline-level="${i + 1}">'
          '<style:paragraph-properties fo:margin-top="${t}pt" fo:margin-bottom="${t * 0.5}pt" fo:keep-with-next="always"/>'
          '<style:text-properties fo:font-size="${(t * [1.4, 1.25, 1.1][i - 1]).toStringAsFixed(1)}pt" fo:font-weight="bold"/></style:style>'].join()}'
      '<text:list-style style:name="Puces"><text:list-level-style-bullet text:level="1" text:bullet-char="•">'
      '<style:list-level-properties text:list-level-position-and-space-mode="label-alignment">'
      '<style:list-level-label-alignment text:label-followed-by="listtab" fo:text-indent="-0.5cm" fo:margin-left="1cm"/>'
      '</style:list-level-properties></text:list-level-style-bullet></text:list-style>'
      '<text:list-style style:name="Numeros"><text:list-level-style-number text:level="1" style:num-format="1" style:num-suffix=".">'
      '<style:list-level-properties text:list-level-position-and-space-mode="label-alignment">'
      '<style:list-level-label-alignment text:label-followed-by="listtab" fo:text-indent="-0.5cm" fo:margin-left="1cm"/>'
      '</style:list-level-properties></text:list-level-style-number></text:list-style>'
      '<style:style style:name="Partie" style:family="paragraph" style:parent-style-name="TitreLivre"${mp.bellePage ? ' style:master-page-name="Droite"' : ''}>'
      '<style:paragraph-properties ${mp.bellePage ? '' : 'fo:break-before="page" '}fo:margin-top="${(mp.hauteurCm * 0.3).toStringAsFixed(1)}cm"/></style:style>'
      '<style:style style:name="Footnote" style:family="paragraph" style:parent-style-name="Standard" style:class="extra">'
      '<style:paragraph-properties fo:margin-left="0.5cm" fo:text-indent="-0.5cm"/><style:text-properties fo:font-size="${(t * 0.8).toStringAsFixed(1)}pt"/></style:style>'
      '<style:style style:name="Endnote" style:family="paragraph" style:parent-style-name="Footnote" style:class="extra"/>'
      '<style:style style:name="TitreNotes" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center" fo:margin-top="${t}pt" fo:margin-bottom="${t * 0.5}pt" fo:keep-with-next="always"/>'
      '<style:text-properties fo:font-weight="bold"/></style:style>'
      '<style:style style:name="Exposant" style:family="text"><style:text-properties style:text-position="super 58%"/></style:style>'
      '<style:style style:name="TitreSommaire" style:family="paragraph" style:parent-style-name="Standard"${mp.bellePage ? ' style:master-page-name="Droite"' : ''}>'
      '<style:paragraph-properties fo:text-align="center" ${mp.bellePage ? '' : 'fo:break-before="page" '}fo:margin-top="${(mp.hauteurCm * 0.1).toStringAsFixed(1)}cm" fo:margin-bottom="${t * 2}pt"/>'
      '<style:text-properties fo:font-size="${t * 1.4}pt" fo:font-weight="bold"/></style:style>'
      '<style:style style:name="EntreeSommaire" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:margin-bottom="${(t * 0.4).toStringAsFixed(1)}pt"><style:tab-stops>'
      '<style:tab-stop style:position="${largeurUtile.toStringAsFixed(2)}cm" style:type="right" style:leader-style="dotted" style:leader-text="."/>'
      '</style:tab-stops></style:paragraph-properties></style:style>'
      '<style:style style:name="Pied" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center"/><style:text-properties fo:font-size="${(t * 0.8).toStringAsFixed(1)}pt"/></style:style>'
      '<text:notes-configuration text:note-class="footnote" text:citation-style-name="Exposant" style:num-format="1" text:start-value="0" text:footnotes-position="page" text:start-numbering-at="document"/>'
      '<text:notes-configuration text:note-class="endnote" text:citation-style-name="Exposant" style:num-format="1" text:start-value="0"/>'
      '</office:styles>'
      '<office:automatic-styles><style:page-layout style:name="Mise"><style:page-layout-properties fo:page-width="${mp.largeurCm}cm" '
      'fo:page-height="${mp.hauteurCm}cm" fo:margin-top="${mp.margeCm}cm" fo:margin-bottom="${mp.margeCm / 2}cm" '
      'fo:margin-left="${mp.margeCm}cm" fo:margin-right="${mp.margeCm}cm"/>'
      '<style:footer-style><style:header-footer-properties fo:min-height="${mp.margeCm / 2}cm"/></style:footer-style></style:page-layout>'
      // Belle page : style de page réservé aux pages de droite ; LibreOffice ajoute une page blanche si besoin.
      '<style:page-layout style:name="MiseDroite" style:page-usage="right"><style:page-layout-properties fo:page-width="${mp.largeurCm}cm" '
      'fo:page-height="${mp.hauteurCm}cm" fo:margin-top="${mp.margeCm}cm" fo:margin-bottom="${mp.margeCm / 2}cm" '
      'fo:margin-left="${mp.margeCm}cm" fo:margin-right="${mp.margeCm}cm"/>'
      '<style:footer-style><style:header-footer-properties fo:min-height="${mp.margeCm / 2}cm"/></style:footer-style></style:page-layout>'
      '</office:automatic-styles>'
      '<office:master-styles><style:master-page style:name="Standard" style:page-layout-name="Mise">'
      '<style:footer><text:p text:style-name="Pied"><text:page-number text:select-page="current">1</text:page-number></text:p></style:footer>'
      '</style:master-page>'
      '<style:master-page style:name="Droite" style:page-layout-name="MiseDroite" style:next-style-name="Standard">'
      '<style:footer><text:p text:style-name="Pied"><text:page-number text:select-page="current">1</text:page-number></text:p></style:footer>'
      '</style:master-page></office:master-styles></office:document-styles>';

  final meta = '<?xml version="1.0" encoding="UTF-8"?>\n<office:document-meta $ns><office:meta>'
      '<dc:title>${_x(livre.titre)}</dc:title>${livre.auteur.isEmpty ? '' : '<meta:initial-creator>${_x(livre.auteur)}</meta:initial-creator><dc:creator>${_x(livre.auteur)}</dc:creator>'}'
      '<dc:language>fr-FR</dc:language></office:meta></office:document-meta>';

  final manifeste = '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">'
      '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.text"/>'
      '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
      '<manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>'
      '<manifest:file-entry manifest:full-path="meta.xml" manifest:media-type="text/xml"/>'
      '${images.values.map((i) => '<manifest:file-entry manifest:full-path="${i.$1}" manifest:media-type="${typeImage(i.$1)}"/>').join()}'
      '</manifest:manifest>';

  final archive = Archive();
  final mime = utf8.encode('application/vnd.oasis.opendocument.text');
  archive.addFile(ArchiveFile.noCompress('mimetype', mime.length, mime));
  void ajouter(String nom, List<int> octets) => archive.addFile(ArchiveFile(nom, octets.length, octets));
  ajouter('META-INF/manifest.xml', utf8.encode(manifeste));
  ajouter('content.xml', utf8.encode(contenu));
  ajouter('styles.xml', utf8.encode(styles));
  ajouter('meta.xml', utf8.encode(meta));
  for (final i in images.values) {
    ajouter(i.$1, i.$2);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
