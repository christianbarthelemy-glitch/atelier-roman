import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:atelier_roman/export/formats.dart';
import 'package:atelier_roman/export/livre.dart';
import 'package:flutter_test/flutter_test.dart';

Livre _livre() => Livre(titre: 'Le Port des Brumes', auteur: 'C. B.', racine: 'exemples/le-port-des-brumes', chapitres: [
      chapitreDepuisScenes(1, "L'arrivée", [
        "Le brouillard **montait** de l'eau, *lent* et <u>épais</u>.\n\nPersonne ne l'attendait !",
        '![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}\n\n## Intertitre\n\nTexte centré.{align=center}\n\n- un\n- deux',
      ]),
      chapitreDepuisScenes(2, 'La tempête', ['${'Une phrase assez longue pour remplir la page. ' * 120}\n\n> Une citation.\n\n1. premier\n2. second\n\n~~barré~~ et ==surligné==']),
    ]);

final _sortie = Directory.systemTemp.createTempSync('export');

void main() {
  test('blocs et séparateur entre scènes', () {
    final c = _livre().chapitres.first;
    expect(c.blocs.where((b) => b.nature == NatureBloc.separateur).length, 1);
    expect(c.blocs.first.segments[1].gras, isTrue);
    expect(c.blocs[1].texte, startsWith('Personne'));
    expect(c.blocs[1].nature, NatureBloc.paragraphe);
    expect(c.blocs.firstWhere((b) => b.texte == 'Texte centré.').align, 'center');
  });

  test('Markdown', () {
    final md = exporterMarkdown(_livre());
    expect(md, contains("## Chapitre 1. L'arrivée"));
    expect(md, contains('**montait**'));
    expect(md, contains('<u>épais</u>'));
    expect(md, contains('* * *'));
    expect(md, contains('1. premier\n2. second'));
    expect(md, isNot(contains('{align')));
  });

  test('DOCX', () {
    final octets = exporterDocx(_livre(), const MiseEnPage());
    final zip = ZipDecoder().decodeBytes(octets);
    final doc = String.fromCharCodes(zip.findFile('word/document.xml')!.content);
    expect(doc, contains('<w:pageBreakBefore/>'));
    expect(doc, contains('w:firstLine='));
    expect(zip.findFile('[Content_Types].xml'), isNotNull);
    File('${_sortie.path}/livre.docx').writeAsBytesSync(octets);
  });

  test('ODT', () {
    final octets = exporterOdt(_livre(), const MiseEnPage());
    final zip = ZipDecoder().decodeBytes(octets);
    expect(zip.files.first.name, 'mimetype');
    expect(String.fromCharCodes(zip.findFile('content.xml')!.content), contains('text:outline-level="1"'));
    File('${_sortie.path}/livre.odt').writeAsBytesSync(octets);
  });

  test('ePub', () {
    final octets = exporterEpub(_livre(), const MiseEnPage());
    final zip = ZipDecoder().decodeBytes(octets);
    expect(zip.files.first.name, 'mimetype');
    expect(zip.findFile('OEBPS/chapitre2.xhtml'), isNotNull);
    File('${_sortie.path}/livre.epub').writeAsBytesSync(octets);
  });

  test('PDF', () async {
    ByteData lire(String n) => ByteData.sublistView(File('assets/polices/PT_Serif-Web-$n.ttf').readAsBytesSync());
    final octets = await exporterPdf(_livre(), const MiseEnPage(),
        PolicesPdf(normal: lire('Regular'), italique: lire('Italic'), gras: lire('Bold'), grasItalique: lire('BoldItalic')));
    expect(String.fromCharCodes(octets.take(5)), '%PDF-');
    File('${_sortie.path}/livre.pdf').writeAsBytesSync(octets);
  });

  test('taille des images', () {
    final png = Uint8List(30)..setAll(0, [0x89, 0x50, 0x4E, 0x47]);
    ByteData.sublistView(png).setUint32(16, 640);
    ByteData.sublistView(png).setUint32(20, 480);
    expect(tailleImage(png), (640, 480));
  });
}
