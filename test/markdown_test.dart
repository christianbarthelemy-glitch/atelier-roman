import 'package:atelier_roman/markdown.dart';
import 'package:atelier_roman/export/livre.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scene =
      'Le brouillard montait. **Alice** posa sa *valise* sur les pavés.\n\n'
      '![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}\n\n'
      '## Plus tard\n\n'
      '> Une citation\n> sur deux lignes\n\n'
      '---\n\n'
      'Personne ne l\'attendait.\n';

  test('lit les paragraphes, styles, images liées et blocs', () {
    final ops = markdownVersDelta(scene);
    expect(ops.first, {'insert': 'Le brouillard montait. '});
    expect(ops[1], {
      'insert': 'Alice',
      'attributes': {'bold': true},
    });
    final image = ops.firstWhere(
      (o) =>
          o['insert'] is Map &&
          (o['insert'] as Map).containsKey(typeImageFiche),
    );
    final donnees = ImageFiche.depuisJson(
      (image['insert'] as Map)[typeImageFiche] as String,
    );
    expect(donnees.src, 'medias/alice.png');
    expect(donnees.alt, 'Alice sur le quai');
    expect(donnees.fiche, 'fiches/personnages/alice.md');
    expect(
      ops.where((o) => (o['attributes'] as Map?)?['header'] == 2).length,
      1,
    );
    expect(
      ops.where((o) => (o['attributes'] as Map?)?['blockquote'] == true).length,
      2,
    );
  });

  test('aller-retour sans perte', () {
    expect(deltaVersMarkdown(markdownVersDelta(scene)), scene);
  });

  test('protège les caractères spéciaux', () {
    const texte = r'Un astérisque \* et un dièse # au milieu.';
    expect(deltaVersMarkdown(markdownVersDelta(texte)), '$texte\n');
    final ops = [
      {'insert': '# pas un titre\n'},
      {'insert': '---\n'},
      {'insert': 'nom_de_fichier et 2*3\n'},
    ];
    final md = deltaVersMarkdown(ops);
    expect(md, '\\# pas un titre\n\n\\---\n\nnom\\_de\\_fichier et 2\\*3\n');
    expect(deltaVersMarkdown(markdownVersDelta(md)), md);
  });

  test('garde les espaces hors des marques', () {
    final md = deltaVersMarkdown([
      {'insert': 'Un '},
      {
        'insert': 'mot ',
        'attributes': {'bold': true},
      },
      {'insert': 'fort, '},
      {
        'insert': 'très',
        'attributes': {'bold': true, 'italic': true},
      },
      {'insert': '.\n'},
    ]);
    expect(md, 'Un **mot** fort, ***très***.\n');
  });

  test('document vide', () {
    expect(markdownVersDelta(''), [
      {'insert': '\n'},
    ]);
    expect(
      deltaVersMarkdown([
        {'insert': '\n'},
      ]),
      '',
    );
  });

  test('compte les mots', () {
    expect(compterMots("L'arrivée d'**Alice** — enfin !"), 3);
    expect(compterMots(scene), 20);
  });

  test('styles étendus, listes et alignements : aller-retour', () {
    const md =
        'Du <u>souligné</u>, du ~~barré~~ et du ==surligné==.\n\n'
        '## Titre centré {align=center}\n\n'
        'Un paragraphe justifié. {align=justify}\n\n'
        '- premier\n- second\n\n'
        '1. un\n2. deux\n3. trois\n\n'
        r'1\. pas une liste, \~\~ ni \=\= ni \<u>' '\n';
    final ops = markdownVersDelta(md);
    expect(ops[1], {
      'insert': 'souligné',
      'attributes': {'underline': true},
    });
    expect(ops.where((o) => (o['attributes'] as Map?)?['strike'] == true).length, 1);
    expect(ops.where((o) => (o['attributes'] as Map?)?['background'] == couleurSurligneur).length, 1);
    expect(ops.where((o) => (o['attributes'] as Map?)?['list'] == 'bullet').length, 2);
    expect(ops.where((o) => (o['attributes'] as Map?)?['list'] == 'ordered').length, 3);
    expect(ops.where((o) => (o['attributes'] as Map?)?['align'] == 'center').length, 1);
    expect(deltaVersMarkdown(ops), md);
  });

  test('compte les mots sans les marques', () {
    expect(compterMots('- un\n1. deux trois\nquatre {align=center}\n~~cinq~~ <u>six</u> ==sept=='), 7);
  });

  test('lignes vides voulues gardées (exergue, chute)', () {
    final ops = [
      {'insert': 'Exergue'},
      {'insert': '\n', 'attributes': {'blockquote': true}},
      {'insert': '\n\nDébut du chapitre.\n\n\n'},
      {'insert': {typeSeparateur: '⁂'}},
      {'insert': '\nFin.\n\n'},
    ];
    final md = deltaVersMarkdown(ops);
    expect(md, '> Exergue\n\n&nbsp;\n\n&nbsp;\n\nDébut du chapitre.\n\n&nbsp;\n\n&nbsp;\n\n---\n\nFin.\n');
    final retour = markdownVersDelta(md);
    expect(deltaVersMarkdown(retour), md);
    // Le texte « &nbsp; » tapé tel quel reste du texte.
    expect(deltaVersMarkdown([{'insert': '&nbsp;\n'}]), '\\&nbsp;\n');
    expect(deltaVersMarkdown(markdownVersDelta('\\&nbsp;\n')), '\\&nbsp;\n');
    // Livre : une ligne vide devient un paragraphe insécable, pas après une image ou un séparateur.
    final blocs = blocsDeScene(md);
    expect(blocs.map((b) => b.texte).toList(),
        ['Exergue', '\u00a0', '\u00a0', 'Début du chapitre.', '\u00a0', '\u00a0', '', 'Fin.']);
  });

  test('notes dans la ligne', () {
    const md = 'Il partit**^[Le 12 mars [selon Alice].]** au port.^[Voir \\^\\[ici\\].]\n';
    final ops = markdownVersDelta(md);
    final notes = [for (final o in ops) if (o['insert'] is Map) (o['insert'] as Map)[typeNote]];
    expect(notes, ['Le 12 mars [selon Alice].', 'Voir ^[ici].']);
    expect(deltaVersMarkdown(markdownVersDelta(deltaVersMarkdown(ops))), deltaVersMarkdown(ops));
    expect(deltaVersMarkdown(ops), contains(r'^[Le 12 mars \[selon Alice\].]'));
    // « ^[ » tapé dans le texte n'est pas une note.
    expect(deltaVersMarkdown([{'insert': 'a ^[b]\n'}]), 'a \\^[b]\n');
    expect(markdownVersDelta('a \\^[b]\n').first['insert'], 'a ^[b]');
  });

  test('un ⁂ seul sur sa ligne est un séparateur, sans antislash', () {
    // Anciens fichiers : « \⁂ » (centré ou non) redevient un séparateur.
    for (final ancien in ['Un.\n\n\\⁂ {align=center}\n\nDeux.\n', 'Un.\n\n\\⁂\n\nDeux.\n']) {
      expect(deltaVersMarkdown(markdownVersDelta(ancien)), 'Un.\n\n⁂\n\nDeux.\n');
    }
    expect(deltaVersMarkdown([{'insert': 'Un.\n⁂\nDeux.\n'}]), 'Un.\n\n⁂\n\nDeux.\n');
    expect(markdownVersDelta('⁂\n').first['insert'], {typeSeparateur: '⁂'});
  });
}
