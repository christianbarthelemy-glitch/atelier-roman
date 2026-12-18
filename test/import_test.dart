import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:atelier_roman/import_manuscrit.dart';
import 'package:flutter_test/flutter_test.dart';

String resume(ManuscritImporte m) =>
    [for (final c in m.chapitres) '${c.titre}: ${[for (final s in c.scenes) '${s.titre}=${s.corps.replaceAll('\n', '|')}'].join(' / ')}'].join('\n');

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
    String p(String style, String runs) => '<w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr>$runs</w:p>';
    String r(String t, [String rPr = '']) => '<w:r><w:rPr>$rPr</w:rPr><w:t xml:space="preserve">$t</w:t></w:r>';
    final doc = '<w:document xmlns:w="w"><w:body>'
        '${p('Titre1', r('Chapitre 1. Le port'))}'
        '${p('Normal', r('Alice arrive. Elle ') + r('regarde', '<w:b/>') + r(' le ') + r('phare', '<w:i/>') + r('.'))}'
        '${p('Normal', r('* * *'))}'
        '${p('Normal', r('Plus tard.'))}'
        '${p('Titre1', r('Chapitre 2. La lettre'))}'
        '${p('Normal', r('Une lettre attend.'))}'
        '</w:body></w:document>';
    const styles = '<w:styles xmlns:w="w"><w:style w:styleId="Titre1"><w:name w:val="heading 1"/></w:style></w:styles>';
    final m = decouper(lireDocx(zip({'word/document.xml': doc, 'word/styles.xml': styles})), 'm');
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
    expect(resume(m), 'Prologue: Prologue=Le *vent* souffle.\nChapitre 1: Chapitre 1=Fin.');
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
}
