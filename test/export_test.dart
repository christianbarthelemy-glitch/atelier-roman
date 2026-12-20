import 'dart:convert';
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
      chapitreDepuisScenes(2, 'La tempête', ['${'Une phrase assez longue pour remplir la page. ' * 120}\n\n> Une citation.\n\n1. premier\n2. second\n\n~~barré~~ et ==surligné==\n\nÉcole, Ça, Œuvre — 𝓐𝓵𝓲𝓬𝓮 𝔄𝔩𝔦𝔠𝔢 𝔸𝕝𝕚𝕔𝕖 ★ ✓ ♥']),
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
    ByteData secours(String n) => ByteData.sublistView(File('assets/polices/secours/$n.ttf').readAsBytesSync());
    final octets = await exporterPdf(_livre(), const MiseEnPage(),
        PolicesPdf(normal: lire('Regular'), italique: lire('Italic'), gras: lire('Bold'), grasItalique: lire('BoldItalic'),
            secours: [secours('NotoSansMath-Regular'), secours('NotoSansSymbols2-Regular')]));
    expect(String.fromCharCodes(octets.take(5)), '%PDF-');
    // PDF/A-2b : métadonnées XMP, profil sRGB, polices incorporées.
    final texte = latin1.decode(octets);
    expect(texte, contains('<pdfaid:part>2</pdfaid:part>'));
    expect(texte, contains('/OutputIntents'));
    expect(texte, contains('/FontFile2'));
    File('${_sortie.path}/livre.pdf').writeAsBytesSync(octets);
    final cible = Platform.environment['GRAPHIARIUM_PDF'];
    if (cible != null) File(cible).writeAsBytesSync(octets);
  });

  test('taille des images', () {
    final png = Uint8List(30)..setAll(0, [0x89, 0x50, 0x4E, 0x47]);
    ByteData.sublistView(png).setUint32(16, 640);
    ByteData.sublistView(png).setUint32(20, 480);
    expect(tailleImage(png), (640, 480));
  });

  group('notes, sommaire et belle page', () {
    Livre livreNotes() => Livre(titre: 'Notes', auteur: 'C. B.', racine: '', chapitres: [
          chapitreDepuisScenes(1, 'Un', ['Premier appel^[Note un.] et second^[Note deux.].\n\n${'Du texte. ' * 400}^[Note trois, loin.]'],
              parties: ['Tome I']),
          chapitreDepuisScenes(2, 'Deux', ['Encore^[Note quatre.] une phrase.']),
        ]);
    ByteData lire(String n) => ByteData.sublistView(File('assets/polices/PT_Serif-Web-$n.ttf').readAsBytesSync());
    final polices = PolicesPdf(normal: lire('Regular'), italique: lire('Italic'), gras: lire('Bold'), grasItalique: lire('BoldItalic'));

    test('Markdown : notes et sommaire', () {
      final md = exporterMarkdown(livreNotes(), mp: const MiseEnPage(sommaire: 'debut', notes: 'chapitre'));
      expect(md, contains('Premier appel[^1-1] et second[^1-2]'));
      expect(md, contains('[^2-1]: Note quatre.'));
      expect(md, contains('## Table des matières\n\n- **Tome I**\n- Chapitre 1. Un\n- Chapitre 2. Deux'));
      final continu = exporterMarkdown(livreNotes(), mp: const MiseEnPage(notes: 'livre'));
      expect(continu, contains('Encore[^4]'));
      expect(continu, contains('## Notes\n\n[^1]: Note un.'));
    });

    test('PDF : pages du sommaire, belle page', () async {
      final mp = const MiseEnPage(sommaire: 'debut', bellePage: true, notes: 'bas');
      final pages = await pagesDuSommaire(livreNotes(), mp, polices);
      // Titre (1), sommaire (3, après une page blanche), Tome I (5), chapitre 1 (7)…
      expect(pages.length, 3);
      expect(pages.every((p) => p.isOdd), isTrue, reason: '$pages');
      final octets = await exporterPdf(livreNotes(), mp, polices);
      File('${_sortie.path}/notes.pdf').writeAsBytesSync(octets);
      for (final notes in ['chapitre', 'livre']) {
        final o = await exporterPdf(livreNotes(), MiseEnPage(sommaire: 'fin', notes: notes), polices);
        File('${_sortie.path}/notes-$notes.pdf').writeAsBytesSync(o);
      }
    });

    test('DOCX, ODT, ePub', () {
      for (final notes in ['bas', 'chapitre', 'livre']) {
        final mp = MiseEnPage(sommaire: 'debut', bellePage: true, notes: notes);
        File('${_sortie.path}/notes-$notes.docx').writeAsBytesSync(exporterDocx(livreNotes(), mp, pagesSommaire: [5, 7, 13]));
        File('${_sortie.path}/notes-$notes.odt').writeAsBytesSync(exporterOdt(livreNotes(), mp, pagesSommaire: [5, 7, 13]));
        final epub = ZipDecoder().decodeBytes(exporterEpub(livreNotes(), mp));
        final c1 = utf8.decode(epub.findFile('OEBPS/chapitre1.xhtml')!.content as List<int>);
        expect(c1, contains('epub:type="noteref"'));
        if (notes == 'livre') expect(epub.findFile('OEBPS/notes.xhtml'), isNotNull);
      }
      final docx = ZipDecoder().decodeBytes(exporterDocx(livreNotes(), const MiseEnPage(notes: 'bas', sommaire: 'fin')));
      final notesXml = utf8.decode(docx.findFile('word/footnotes.xml')!.content as List<int>);
      expect(notesXml, contains('Note trois, loin.'));
      // ignore: avoid_print
      print('Exports dans ${_sortie.path}');
    });
  });

  test('typographie d\'impression : lettrine, titres, césure', () async {
    // Exergue en tête du chapitre 1 : la lettrine va au premier paragraphe qui suit.
    final livre = Livre(titre: 'Essai', auteur: '', racine: '.', chapitres: [
      chapitreDepuisScenes(1, 'Le quai', ['> Exergue.\n\n« Bonjour, dit-il. ${'Le vent soufflait sur le port. ' * 12}\n\nSuite du texte.']),
      chapitreDepuisScenes(2, '', ['Brouillard sur le port.']),
    ]);
    const mp = MiseEnPage(lettrine: true, titres: 'titre', cesure: false);
    expect(mp.lettrineDe(livre.chapitres[0]), (1, 3));
    expect(mp.entete(livre.chapitres[0]), (null, 'Le quai'));
    expect(mp.entete(livre.chapitres[1]), ('Chapitre 2', null));
    expect(const MiseEnPage(titres: 'numero').entete(livre.chapitres[0]), ('Chapitre 1', null));

    final docx = ZipDecoder().decodeBytes(exporterDocx(livre, mp));
    final doc = utf8.decode(docx.findFile('word/document.xml')!.content as List<int>);
    expect(doc, contains('w:dropCap="drop"'));
    expect(doc, contains('>« B</w:t>'));
    expect(utf8.decode(docx.findFile('word/settings.xml')!.content as List<int>), isNot(contains('autoHyphenation')));
    final odt = ZipDecoder().decodeBytes(exporterOdt(livre, mp));
    final contenu = utf8.decode(odt.findFile('content.xml')!.content as List<int>);
    expect(contenu, contains('style:drop-cap style:length="3"'));
    final epub = ZipDecoder().decodeBytes(exporterEpub(livre, mp));
    expect(utf8.decode(epub.findFile('OEBPS/chapitre1.xhtml')!.content as List<int>), contains('<p class="lettrine">'));
    expect(exporterMarkdown(livre, mp: mp), contains('## Le quai'));
    ByteData lire(String n) => ByteData.sublistView(File('assets/polices/PT_Serif-Web-$n.ttf').readAsBytesSync());
    final pdf = await exporterPdf(livre, mp,
        PolicesPdf(normal: lire('Regular'), italique: lire('Italic'), gras: lire('Bold'), grasItalique: lire('BoldItalic')));
    File('${_sortie.path}/lettrine.pdf').writeAsBytesSync(pdf);
    File('${_sortie.path}/lettrine.docx').writeAsBytesSync(exporterDocx(livre, mp));
    File('${_sortie.path}/lettrine.odt').writeAsBytesSync(exporterOdt(livre, mp));
  });

  test('manuscrit pour éditeur', () async {
    final livre = _livre();
    final garde = gardeEditeur(livre, 'Rue des Lilas\n06 00 00 00 00');
    expect(garde.first, 'Rue des Lilas');
    expect(garde.last, contains('feuillets de 1\u00a0500 signes'));
    expect(signesDuLivre(livre), greaterThan(5000));
    final mp = const MiseEnPage(lettrine: true, sommaire: 'debut').pourEditeur(garde);
    expect(mp.largeurCm, 21);
    expect(mp.interligne, 2);
    expect(mp.lettrine, isFalse);
    expect(mp.sommaire, 'aucun');
    final docx = ZipDecoder().decodeBytes(exporterDocx(livre, mp));
    expect(utf8.decode(docx.findFile('word/document.xml')!.content as List<int>), contains('signes, espaces comprises'));
    final odt = ZipDecoder().decodeBytes(exporterOdt(livre, mp));
    expect(utf8.decode(odt.findFile('content.xml')!.content as List<int>), contains('text:style-name="Garde">Rue des Lilas'));
    ByteData lire(String n) => ByteData.sublistView(File('assets/polices/PT_Serif-Web-$n.ttf').readAsBytesSync());
    final pdf = await exporterPdf(livre, mp,
        PolicesPdf(normal: lire('Regular'), italique: lire('Italic'), gras: lire('Bold'), grasItalique: lire('BoldItalic')));
    File('${_sortie.path}/editeur.pdf').writeAsBytesSync(pdf);
    File('${_sortie.path}/editeur.docx').writeAsBytesSync(exporterDocx(livre, mp));
    File('${_sortie.path}/editeur.odt').writeAsBytesSync(exporterOdt(livre, mp));
  });
}
