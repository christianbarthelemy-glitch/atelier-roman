import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:atelier_roman/import_manuscrit.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:flutter_test/flutter_test.dart';

String resume(ManuscritImporte m, [List<String> structure = const []]) => [
      for (final c in m.chapitres(structure))
        '${c.horsRecit ? '(hr) ' : ''}${c.groupes.isEmpty ? '' : '${c.groupes.join('>')} > '}${c.titre}: '
            '${[for (final s in c.scenes) '${s.titre}=${s.corps.replaceAll('\n', '|')}'].join(' / ')}'
    ].join('\n');

String p(String style, String runs) => '<w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr>$runs</w:p>';
String r(String t, [String rPr = '']) => '<w:r><w:rPr>$rPr</w:rPr><w:t xml:space="preserve">$t</w:t></w:r>';
const _stylesDocx = '<w:styles xmlns:w="w"><w:style w:styleId="Titre1"><w:name w:val="heading 1"/></w:style>'
    '<w:style w:styleId="Titre2"><w:name w:val="heading 2"/></w:style></w:styles>';

List<int> zip(Map<String, String> fichiers) {
  final a = Archive();
  for (final e in fichiers.entries) {
    final o = utf8.encode(e.value);
    a.addFile(ArchiveFile(e.key, o.length, o));
  }
  return ZipEncoder().encode(a);
}

const _md = '# Les Brumes\n\n## Chapitre 1. Le port\n\nAlice arrive. Elle **regarde** le *phare*.\n\n⁂\n\n'
    'Plus tard, la nuit tombe.\n\n## Chapitre 2. La lettre\n\n### Le matin\n\nUne lettre attend.\n';

void main() {
  test('markdown : chapitres, scènes, séparateurs', () {
    final m = decouper(lireTexte(_md, markdown: true), 'm');
    expect(m.titre, 'Les Brumes');
    expect(resume(m), 'Le port: Scène 1=Alice arrive. Elle **regarde** le *phare*. / Scène 2=Plus tard, la nuit tombe.\n'
        'La lettre: Le matin=Une lettre attend.');
  });

  test('Word (.docx)', () {
    final doc = '<w:document xmlns:w="w"><w:body>'
        '${p('Titre1', r('Chapitre 1. Le port'))}'
        '${p('Normal', r('Alice arrive. Elle ') + r('regarde', '<w:b/>') + r(' le ') + r('phare', '<w:i/>') + r('.'))}'
        '${p('Normal', r('* * *'))}'
        '${p('Normal', r('Plus tard.'))}'
        '${p('Titre1', r('Chapitre 2. La lettre'))}'
        '${p('Normal', r('Une lettre attend.'))}'
        '</w:body></w:document>';
    final m = decouper(lireDocx(zip({'word/document.xml': doc, 'word/styles.xml': _stylesDocx})), 'm');
    expect(resume(m), 'Le port: Scène 1=Alice arrive. Elle **regarde** le *phare*. / Scène 2=Plus tard.\n'
        'La lettre: La lettre=Une lettre attend.');
  });

  test('LibreOffice (.odt)', () {
    const contenu = '<office:document-content xmlns:office="o" xmlns:text="t" xmlns:style="s" xmlns:fo="f">'
        '<office:automatic-styles><style:style style:name="T1"><style:text-properties fo:font-style="italic"/></style:style>'
        '</office:automatic-styles><office:body><office:text>'
        '<text:h text:outline-level="1">Prologue</text:h><text:p>Le <text:span text:style-name="T1">vent</text:span> souffle.</text:p>'
        '<text:h text:outline-level="1">Chapitre 1</text:h><text:p>Fin<text:note><text:p>note</text:p></text:note>.</text:p>'
        '</office:text></office:body></office:document-content>';
    final m = decouper(lireOdt(zip({'content.xml': contenu})), 'm');
    expect(resume(m), '(hr) Prologue: Prologue=Le *vent* souffle.\nChapitre 1: Chapitre 1=Fin^[note].');
  });

  test('texte brut avec lignes « Chapitre »', () {
    const t = 'CHAPITRE I\nIl était une fois.\nUne autre ligne.\n* * *\nNouvelle scène.\nChapitre II\nFin.\n';
    final m = decouper(lireTexte(t, markdown: false), 't');
    expect(resume(m), 'CHAPITRE I: Scène 1=Il était une fois.||Une autre ligne. / Scène 2=Nouvelle scène.\nChapitre II: Chapitre II=Fin.');
  });

  test('numéro retiré du titre de chapitre', () {
    expect(sansNumeroDeChapitre('Chapitre 3 – La tempête'), 'La tempête');
    expect(sansNumeroDeChapitre('CHAPITRE XII. Le retour'), 'Le retour');
    expect(sansNumeroDeChapitre('Chapitre 3'), 'Chapitre 3');
    expect(sansNumeroDeChapitre('Prologue'), 'Prologue');
  });

  test('structure « Chapitre » seul : les scènes sont réunies, séparées par ⁂', () {
    final m = decouper(lireTexte(_md, markdown: true), 'm');
    expect(resume(m, const [marqueSansScene]),
        'Le port: Le port=Alice arrive. Elle **regarde** le *phare*.||---||Plus tard, la nuit tombe.\n'
        'La lettre: La lettre=Une lettre attend.');
  });

  test('parties et chapitres : regroupements selon la structure', () {
    const md = '# Partie I\n\n## Le port\n\nTexte un.\n\n## La lettre\n\nTexte deux.\n\n# Partie II\n\n## Le retour\n\nTexte trois.\n';
    final m = decouper(lireTexte(md, markdown: true), 'm');
    expect(m.niveauxGroupes, 1);
    expect(resume(m, const ['Partie']),
        'Partie I > Le port: Le port=Texte un.\nPartie I > La lettre: La lettre=Texte deux.\nPartie II > Le retour: Le retour=Texte trois.');
    // Sans regroupement dans la structure : les parties sont ignorées.
    expect(resume(m), 'Le port: Le port=Texte un.\nLa lettre: La lettre=Texte deux.\nLe retour: Le retour=Texte trois.');
  });

  test('motifs : « CHAPITRE III » suivi de son titre, numéros seuls, majuscules', () {
    final a = decouper(lireTexte('CHAPITRE PREMIER\n\nLe départ\n\nIls partent.\n\nCHAPITRE II\n\nLe retour\n\nIls rentrent.\n', markdown: true), 't');
    expect(resume(a), 'Le départ: Le départ=Ils partent.\nLe retour: Le retour=Ils rentrent.');
    final b = decouper(lireTexte('1.\n\nUn.\n\n2.\n\nDeux.\n', markdown: true), 't');
    expect(resume(b), 'Chapitre 1: Chapitre 1=Un.\nChapitre 2: Chapitre 2=Deux.');
    final c = decouper(lireTexte('LA FUITE\n\nElle court.\n\nLE PIÈGE\n\nIl attend.\n', markdown: true), 't');
    expect(resume(c), 'LA FUITE: LA FUITE=Elle court.\nLE PIÈGE: LE PIÈGE=Il attend.');
  });

  test('dédicace et remerciements hors récit', () {
    final m = decouper(lireTexte('# Dédicace\n\nÀ Paul.\n\n# Un\n\nTexte.\n\n# Remerciements\n\nMerci.\n', markdown: true), 't');
    expect(resume(m), '(hr) Dédicace: Dédicace=À Paul.\nUn: Un=Texte.\n(hr) Remerciements: Remerciements=Merci.');
  });

  test('Word : sauts de page, commentaires, notes, images, titre du livre', () {
    final doc = '<w:document xmlns:w="w" xmlns:a="a" xmlns:r="r" xmlns:wp="wp"><w:body>'
        '<w:p><w:r><w:t>Premier texte.</w:t></w:r><w:r><w:br w:type="page"/></w:r></w:p>'
        '<w:p><w:r><w:t>Deuxième </w:t></w:r><w:commentRangeStart w:id="0"/><w:r><w:t>morceau</w:t></w:r>'
        '<w:commentRangeEnd w:id="0"/><w:r><w:t>.</w:t></w:r><w:r><w:footnoteReference w:id="2"/></w:r></w:p>'
        '<w:p><w:r><w:drawing><wp:docPr descr="Le phare"/><a:blip r:embed="rId5"/></w:drawing></w:r></w:p>'
        '</w:body></w:document>';
    const com = '<w:comments xmlns:w="w"><w:comment w:id="0"><w:p><w:r><w:t>À revoir</w:t></w:r></w:p></w:comment></w:comments>';
    const notes = '<w:footnotes xmlns:w="w"><w:footnote w:id="2"><w:p><w:r><w:t>Une note.</w:t></w:r></w:p></w:footnote></w:footnotes>';
    const rels = '<Relationships><Relationship Id="rId5" Target="media/image1.png"/></Relationships>';
    final images = <String, List<int>>{};
    final ps = lireDocx(
        zip({
          'word/document.xml': doc,
          'word/comments.xml': com,
          'word/footnotes.xml': notes,
          'word/_rels/document.xml.rels': rels,
          'word/media/image1.png': 'PNG',
        }),
        images);
    expect(images.keys, ['image1.png']);
    final m = decouper(ps, 'roman', images: images);
    expect(resume(m),
        'Chapitre 1: Chapitre 1=Premier texte.\nChapitre 2: Chapitre 2=Deuxième morceau.^[Une note.]||![Le phare](import:image1.png){fiche=}');
    final scene = m.chapitres(const [])[1].scenes.first;
    final (corps, commentaires) = corpsEtCommentaires(scene, nettoyer: false, medias: {'image1.png': 'medias/image1.png'});
    expect(corps, 'Deuxième morceau.^[Une note.]\n\n![Le phare](medias/image1.png){fiche=}');
    expect(commentaires.single.extrait, 'morceau');
    expect(commentaires.single.texte, 'À revoir');
    expect(commentaires.single.position, 9);
  });

  test('Word : le style « Titre » donne le titre du livre', () {
    const styles = '<w:styles xmlns:w="w"><w:style w:styleId="Title"><w:name w:val="Title"/></w:style>'
        '<w:style w:styleId="H1"><w:name w:val="heading 1"/></w:style></w:styles>';
    final doc = '<w:document xmlns:w="w"><w:body>${p('Title', r('Les Brumes'))}${p('H1', r('Un'))}${p('N', r('A.'))}'
        '${p('H1', r('Deux'))}${p('N', r('B.'))}</w:body></w:document>';
    final m = decouper(lireDocx(zip({'word/document.xml': doc, 'word/styles.xml': styles})), 'x');
    expect(m.titre, 'Les Brumes');
    expect(resume(m), 'Un: Un=A.\nDeux: Deux=B.');
  });

  test('ODT : commentaire sur un passage et saut de page', () {
    const contenu = '<office:document-content xmlns:office="o" xmlns:text="t" xmlns:style="s" xmlns:fo="f" xmlns:dc="d">'
        '<office:automatic-styles><style:style style:name="P1"><style:paragraph-properties fo:break-before="page"/></style:style>'
        '</office:automatic-styles><office:body><office:text>'
        '<text:p>Avant.</text:p>'
        '<text:p text:style-name="P1">Il <office:annotation office:name="c1"><dc:creator>X</dc:creator><text:p>Vérifier</text:p></office:annotation>'
        'pleut<office:annotation-end office:name="c1"/> fort.</text:p>'
        '</office:text></office:body></office:document-content>';
    final m = decouper(lireOdt(zip({'content.xml': contenu})), 'r');
    expect(resume(m), 'Chapitre 1: Chapitre 1=Avant.\nChapitre 2: Chapitre 2=Il pleut fort.');
    final c = m.sections[1].blocs.single.commentaires.single;
    expect((c.extrait, c.texte), ('pleut', 'Vérifier'));
  });

  test('corrections du plan : fusionner, couper, changer de niveau', () {
    final m = decouper(lireTexte(_md, markdown: true), 'm');
    // Sections : Le port (chapitre), sa première scène, scène sans titre, La lettre, Le matin.
    expect([for (final s in m.sections) '${s.genre.name}:${s.titre}'],
        ['chapitre:Le port', 'scene:', 'scene:', 'chapitre:La lettre', 'scene:Le matin']);
    m.fusionner(2);
    expect(resume(m), 'Le port: Le port=Alice arrive. Elle **regarde** le *phare*.||Plus tard, la nuit tombe.\n'
        'La lettre: Le matin=Une lettre attend.');
    m.couper(1, 1, GenreSection.chapitre, titre: 'La nuit');
    m.changerGenre(4, GenreSection.chapitre);
    expect(resume(m), 'Le port: Le port=Alice arrive. Elle **regarde** le *phare*.\nLa nuit: La nuit=Plus tard, la nuit tombe.\n'
        'La lettre: La lettre=\nLe matin: Le matin=Une lettre attend.');
  });

  test('le texte d\'un chapitre suivi de scènes devient sa scène 1, visible dans le plan', () {
    final m = decouper(lireTexte('# Un\n\nDébut.\n\n***\n\nSuite.\n\n# Deux\n\nFin.\n', markdown: true), 't');
    expect([for (final s in m.sections) '${s.genre.name}:${s.blocs.length}'], ['chapitre:0', 'scene:1', 'scene:1', 'chapitre:1']);
    expect(resume(m), 'Un: Scène 1=Début. / Scène 2=Suite.\nDeux: Deux=Fin.');
  });

  test('sans découpage : un seul chapitre', () {
    final m = sansDecoupage(lireTexte(_md, markdown: true), 'Tout');
    expect(resume(m), 'Tout: Tout=### Les Brumes||### Chapitre 1. Le port||Alice arrive. Elle **regarde** le *phare*.||---||'
        'Plus tard, la nuit tombe.||### Chapitre 2. La lettre||### Le matin||Une lettre attend.');
  });
}
