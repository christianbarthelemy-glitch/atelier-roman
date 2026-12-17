// Export du livre : Markdown, DOCX (Word, LibreOffice), ePub 3 et PDF.
// La mise en pages (format, taille, interligne, alignement, alinéa) vient
// des réglages « Format et typographie ».
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'livre.dart';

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

String _titreChapitre(ChapitreLivre c) => 'Chapitre ${c.numero}';

/// Nom de fichier sans caractères gênants.
String nomDeFichier(String titre) {
  final s = titre.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '').replaceAll(RegExp(r'\s+'), ' ');
  return s.isEmpty ? 'livre' : s;
}

// ------------------------------------------------------------------ Markdown

/// Le livre en un seul fichier Markdown. Les images sont référencées dans
/// le dossier [dossierImages] (à côté du fichier) : voir [imagesDuLivre].
String exporterMarkdown(Livre livre, {String dossierImages = 'images'}) {
  final sb = StringBuffer('# ${livre.titre}\n\n');
  if (livre.auteur.isNotEmpty) sb.write('*${livre.auteur}*\n\n');
  for (final c in livre.chapitres) {
    for (final partie in c.parties) {
      sb.write('## ${partie.toUpperCase()}\n\n');
    }
    sb.write('## ${_titreChapitre(c)}${c.titre.isEmpty ? '' : '. ${c.titre}'}\n\n');
    var numero = 0;
    for (final b in c.blocs) {
      if (b.nature != NatureBloc.numero) numero = 0;
      switch (b.nature) {
        case NatureBloc.separateur:
          sb.write('* * *\n\n');
        case NatureBloc.image:
          sb.write('![${b.legende}]($dossierImages/${b.image!.split('/').last})\n\n');
        case NatureBloc.intertitre:
          sb.write('${'#' * (b.niveau + 2).clamp(3, 6)} ${_mdEnLigne(b)}\n\n');
        case NatureBloc.citation:
          sb.write('> ${_mdEnLigne(b)}\n\n');
        case NatureBloc.puce:
          sb.write('- ${_mdEnLigne(b)}\n');
        case NatureBloc.numero:
          numero++;
          sb.write('$numero. ${_mdEnLigne(b)}\n');
        case NatureBloc.paragraphe:
          sb.write(b.texte == '\u00a0' ? '&nbsp;\n\n' : '${_mdEnLigne(b)}\n\n');
      }
    }
  }
  return '${sb.toString().trimRight()}\n';
}

String _mdEnLigne(BlocLivre b) {
  final sb = StringBuffer();
  for (final s in b.segments) {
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
Uint8List exporterDocx(Livre livre, MiseEnPage mp) {
  final images = <String, (int, Uint8List, String)>{}; // chemin → (n°, octets, extension)
  final corps = StringBuffer();
  final taille = (mp.taillePt * 2).round(); // demi-points
  final ligne = (mp.interligne * 240).round();
  final apres = (mp.espaceParagraphe * mp.taillePt * mp.interligne * 20).round();

  String run(Segment s, {bool gras = false, double? echelle}) {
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

  // Page de titre.
  corps.write(para(run(Segment(livre.titre), echelle: 2.2), align: 'center', avant: 2400, apresP: 400, style: 'Title'));
  if (livre.auteur.isNotEmpty) corps.write(para(run(Segment(livre.auteur), echelle: 1.3), align: 'center'));

  final largeurUtile = mp.largeurCm - 2 * mp.margeCm;
  for (final c in livre.chapitres) {
    for (final partie in c.parties) {
      corps.write(para(run(Segment(partie), gras: true, echelle: 2), align: 'center', saut: true, avant: 4000, apresP: 0, style: 'Title'));
    }
    corps.write(para(run(Segment(_titreChapitre(c)), echelle: 1.2), align: 'center', saut: true, avant: 1600, apresP: 120, style: 'Heading1'));
    if (c.titre.isNotEmpty) corps.write(para(run(Segment(c.titre), gras: true, echelle: 1.5), align: 'center', apresP: 720));
    var numero = 0;
    for (final b in c.blocs) {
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
        case NatureBloc.paragraphe:
          corps.write(para(b.segments.map(run).join(), align: mp.aligner(b), alinea: mp.avecAlinea(b)));
      }
    }
  }

  final w = (mp.largeurCm * _twipsParCm).round(), h = (mp.hauteurCm * _twipsParCm).round(), m = (mp.margeCm * _twipsParCm).round();
  final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<w:body>$corps<w:sectPr><w:footerReference w:type="default" r:id="rIdPied"/>'
      '<w:pgSz w:w="$w" w:h="$h"/><w:pgMar w:top="$m" w:right="$m" w:bottom="$m" w:left="$m" w:header="0" w:footer="${(m / 2).round()}" w:gutter="0"/>'
      '<w:titlePg/></w:sectPr></w:body></w:document>';

  final styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="${_x(mp.police)}" w:hAnsi="${_x(mp.police)}" w:cs="${_x(mp.police)}" w:eastAsia="${_x(mp.police)}"/>'
      '<w:sz w:val="$taille"/><w:szCs w:val="$taille"/><w:lang w:val="fr-FR"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:widowControl/></w:pPr></w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/></w:style>'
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

  String enLigne(BlocLivre b) => b.segments.map((s) {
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

  for (final c in livre.chapitres) {
    final sb = StringBuffer();
    var liste = '';
    void fermerListe() {
      if (liste.isNotEmpty) sb.write('</$liste>\n');
      liste = '';
    }

    for (final b in c.blocs) {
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
        case NatureBloc.paragraphe:
          sb.write('<p${classes(b)}>${enLigne(b)}</p>\n');
      }
    }
    fermerListe();
    chapitres.add(_xhtml(
      '${_titreChapitre(c)}${c.titre.isEmpty ? '' : '. ${c.titre}'}',
      '${c.parties.map((p) => '<section epub:type="part" class="partie"><h1>${_x(p)}</h1></section>\n').join()}'
      '<section epub:type="chapter"><h1><span class="numero">${_titreChapitre(c)}</span>'
      '${c.titre.isEmpty ? '' : '<br/>${_x(c.titre)}'}</h1>\n$sb</section>',
    ));
  }

  final titre = _xhtml(livre.titre,
      '<section epub:type="titlepage" class="titre"><h1>${_x(livre.titre)}</h1>${livre.auteur.isEmpty ? '' : '<p class="auteur">${_x(livre.auteur)}</p>'}</section>');

  final css = 'body { font-family: "${mp.police}", serif; line-height: ${mp.interligne}; margin: 0 4%; }\n'
      'p { margin: 0 0 ${mp.espaceParagraphe}em 0; text-indent: ${mp.alineaCm}cm; '
      'text-align: ${mp.alignement == 'justifie' ? 'justify' : 'left'}; hyphens: auto; -epub-hyphens: auto; }\n'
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
      '.auteur { text-align: center; text-indent: 0; font-size: 1.2em; }\n';

  final nav = _xhtml('Table des matières', '<nav epub:type="toc" id="toc"><h1>Table des matières</h1><ol>'
      '${[for (final (i, c) in livre.chapitres.indexed) '<li><a href="chapitre${i + 1}.xhtml">${_x(_titreChapitre(c))}${c.titre.isEmpty ? '' : '. ${_x(c.titre)}'}</a></li>'].join()}'
      '</ol></nav>');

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
      '${[for (final (i, img) in images.values.indexed) '<item id="img${i + 1}" href="${img.$1}" media-type="${typeImage(img.$1)}"/>'].join()}'
      '</manifest><spine><itemref idref="titre"/><itemref idref="nav" linear="no"/>'
      '${[for (var i = 1; i <= chapitres.length; i++) '<itemref idref="c$i"/>'].join()}'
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

/// Les quatre styles d'une police TrueType.
class PolicesPdf {
  PolicesPdf({required this.normal, required this.italique, required this.gras, required this.grasItalique});
  final ByteData normal;
  final ByteData italique;
  final ByteData gras;
  final ByteData grasItalique;
}

/// Le livre au format PDF, prêt à imprimer, au format choisi.
Future<Uint8List> exporterPdf(Livre livre, MiseEnPage mp, PolicesPdf polices) async {
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(polices.normal),
    italic: pw.Font.ttf(polices.italique),
    bold: pw.Font.ttf(polices.gras),
    boldItalic: pw.Font.ttf(polices.grasItalique),
  );
  final format = PdfPageFormat(mp.largeurCm * PdfPageFormat.cm, mp.hauteurCm * PdfPageFormat.cm, marginAll: mp.margeCm * PdfPageFormat.cm);
  final doc = pw.Document(title: livre.titre, author: livre.auteur, theme: theme);
  final t = mp.taillePt;
  final interligne = (mp.interligne - 1) * t; // espace ajouté entre les lignes
  final base = pw.TextStyle(fontSize: t, lineSpacing: interligne);
  final espace = mp.espaceParagraphe * t * mp.interligne;

  // La police embarquée n'a pas toujours l'espace fine insécable.
  String nettoyer(String s) => s.replaceAll(' ', ' ');

  pw.TextAlign aligne(BlocLivre b) => switch (mp.aligner(b)) {
        'center' => pw.TextAlign.center,
        'right' => pw.TextAlign.right,
        'justify' => pw.TextAlign.justify,
        _ => pw.TextAlign.left,
      };

  List<pw.InlineSpan> spans(BlocLivre b) => [
        for (final s in b.segments)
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

  final largeurUtile = format.availableWidth;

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
    ]),
  ));

  for (final c in livre.chapitres) {
    for (final partie in c.parties) {
      doc.addPage(pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(children: [
          pw.SizedBox(height: format.availableHeight * 0.35),
          pw.Text(nettoyer(partie), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 2, fontWeight: pw.FontWeight.bold)),
        ]),
      ));
    }
    final enfants = <pw.Widget>[
      pw.SizedBox(height: format.availableHeight * 0.2),
      pw.Center(child: pw.Text(_titreChapitre(c), style: pw.TextStyle(fontSize: t * 1.1))),
      if (c.titre.isNotEmpty) pw.SizedBox(height: t * 0.5),
      if (c.titre.isNotEmpty)
        pw.Text(nettoyer(c.titre), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: t * 1.6, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: t * mp.interligne * 2),
    ];
    var numero = 0;
    for (final b in c.blocs) {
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
    doc.addPage(pw.MultiPage(
      pageFormat: format,
      footer: (ctx) => pw.Center(child: pw.Text('${ctx.pageNumber}', style: pw.TextStyle(fontSize: t * 0.8))),
      build: (_) => [for (final e in enfants) plein(e)],
    ));
  }
  return doc.save();
}

// ----------------------------------------------------------------------- ODT

/// Le livre au format OpenDocument (.odt), le format natif de LibreOffice Writer.
Uint8List exporterOdt(Livre livre, MiseEnPage mp) {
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

  String spans(BlocLivre b) => b.segments.map((s) {
        final st = styleTexte(s);
        return st.isEmpty ? texte(s.texte) : '<text:span text:style-name="$st">${texte(s.texte)}</text:span>';
      }).join();

  String styleParagraphe(BlocLivre b) {
    final a = mp.aligner(b);
    final alinea = mp.avecAlinea(b);
    final cle = 'P${b.nature.name}$a${alinea ? 'r' : ''}';
    final parent = switch (b.nature) {
      NatureBloc.intertitre => 'Intertitre${b.niveau.clamp(1, 3)}',
      NatureBloc.citation => 'Citation',
      NatureBloc.separateur => 'Separateur',
      NatureBloc.image => 'Legende',
      _ => 'Texte',
    };
    final fo = switch (a) { 'center' => 'center', 'right' => 'end', 'justify' => 'justify', _ => 'start' };
    stylesAuto.putIfAbsent(cle, () => '<style:style style:name="$cle" style:family="paragraph" style:parent-style-name="$parent">'
        '<style:paragraph-properties fo:text-align="$fo" fo:text-indent="${alinea ? mp.alineaCm : 0}cm"/></style:style>');
    return cle;
  }

  final largeurUtile = mp.largeurCm - 2 * mp.margeCm;
  corps.write('<text:p text:style-name="TitreLivre">${texte(livre.titre)}</text:p>');
  if (livre.auteur.isNotEmpty) corps.write('<text:p text:style-name="Auteur">${texte(livre.auteur)}</text:p>');
  for (final c in livre.chapitres) {
    for (final partie in c.parties) {
      corps.write('<text:p text:style-name="TitreLivre">${texte(partie)}</text:p>');
    }
    corps.write('<text:h text:style-name="Chapitre" text:outline-level="1">${texte(_titreChapitre(c))}'
        '${c.titre.isEmpty ? '' : '<text:line-break/>${texte(c.titre)}'}</text:h>');
    String? liste;
    void fermer() {
      if (liste != null) corps.write('</text:list>');
      liste = null;
    }

    for (final b in c.blocs) {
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
        case NatureBloc.citation || NatureBloc.paragraphe:
          corps.write('<text:p text:style-name="${styleParagraphe(b)}">${spans(b)}</text:p>');
      }
    }
    fermer();
  }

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
      '<style:text-properties style:font-name="$police" fo:font-size="${t}pt" fo:language="fr" fo:country="FR" fo:hyphenate="true"/></style:default-style>'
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
      '<style:style style:name="Chapitre" style:family="paragraph" style:parent-style-name="Standard" style:default-outline-level="1">'
      '<style:paragraph-properties fo:text-align="center" fo:break-before="page" fo:margin-top="${(mp.hauteurCm * 0.15).toStringAsFixed(1)}cm" '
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
      '<style:style style:name="Pied" style:family="paragraph" style:parent-style-name="Standard">'
      '<style:paragraph-properties fo:text-align="center"/><style:text-properties fo:font-size="${(t * 0.8).toStringAsFixed(1)}pt"/></style:style>'
      '</office:styles>'
      '<office:automatic-styles><style:page-layout style:name="Mise"><style:page-layout-properties fo:page-width="${mp.largeurCm}cm" '
      'fo:page-height="${mp.hauteurCm}cm" fo:margin-top="${mp.margeCm}cm" fo:margin-bottom="${mp.margeCm / 2}cm" '
      'fo:margin-left="${mp.margeCm}cm" fo:margin-right="${mp.margeCm}cm"/>'
      '<style:footer-style><style:header-footer-properties fo:min-height="${mp.margeCm / 2}cm"/></style:footer-style></style:page-layout></office:automatic-styles>'
      '<office:master-styles><style:master-page style:name="Standard" style:page-layout-name="Mise">'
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
