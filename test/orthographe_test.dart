import 'package:atelier_roman/markdown.dart';
import 'package:atelier_roman/orthographe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dictionnaire personnel : la décision la plus récente gagne entre appareils', () {
    final tablette = [MotPerso('Graphiarium', date: 10), MotPerso('ensuqué', date: 20, supprime: true), MotPerso('bédé', date: 5)];
    final ici = [MotPerso('ensuqué', definition: 'assommé', date: 15), MotPerso('bédé', definition: 'BD', date: 30)];
    final m = fusionnerMotsPerso([tablette, ici]);
    expect(m['Graphiarium']!.supprime, isFalse);
    expect(m['ensuqué']!.supprime, isTrue); // mise à la corbeille plus récente sur la tablette
    expect(m['bédé']!.definition, 'BD');
    final relu = MotPerso.depuisJson(m['ensuqué']!.versJson())!;
    expect((relu.mot, relu.supprime, relu.date), ('ensuqué', true, 20));
  });

  test('marque puis démarque les mots inconnus', () {
    final doc = [
      {'insert': 'Un mott faux\n'},
    ];
    final ops = calculerMarquage(doc, [(3, 4)]);
    expect(ops, [
      {'retain': 3},
      {
        'retain': 4,
        'attributes': {'color': couleurFaute},
      },
    ]);
    final marque = [
      {'insert': 'Un '},
      {
        'insert': 'mott',
        'attributes': {'color': couleurFaute},
      },
      {'insert': ' faux\n'},
    ];
    expect(calculerMarquage(marque, [(3, 4)]), isEmpty);
    expect(calculerMarquage(marque, []), [
      {'retain': 3},
      {
        'retain': 4,
        'attributes': {'color': null},
      },
    ]);
  });

  test("ne marque ni les images ni les fins de ligne, et n'est jamais enregistré", () {
    final doc = [
      {'insert': 'ab\n'},
      {
        'insert': {typeSeparateur: '⁂'},
      },
      {'insert': '\ncd\n'},
    ];
    final ops = calculerMarquage(doc, [(0, 7)]);
    expect(ops.where((o) => o['attributes'] != null).map((o) => o['retain']), [2, 2]);
    final marque = [
      {
        'insert': 'Un mott',
        'attributes': {'color': couleurFaute, 'bold': true},
      },
      {'insert': '\n'},
    ];
    expect(deltaVersMarkdown(marque), '**Un mott**\n');
  });
  test("grammaire en bleu, l'orthographe l'emporte quand les deux se recouvrent", () {
    final doc = [
      {'insert': 'Les enfant mangue.\n'},
    ];
    final ops = calculerMarquage(doc, [(11, 6)], [(4, 6), (11, 6)]);
    expect(ops, [
      {'retain': 4},
      {
        'retain': 6,
        'attributes': {'color': couleurGrammaire},
      },
      {'retain': 1},
      {
        'retain': 6,
        'attributes': {'color': couleurFaute},
      },
    ]);
    // Une faute de grammaire corrigée : le marquage est retiré.
    final marque = [
      {'insert': 'Les '},
      {
        'insert': 'enfant',
        'attributes': {'color': couleurGrammaire},
      },
      {'insert': ' mangent.\n'},
    ];
    expect(calculerMarquage(marque, []), [
      {'retain': 4},
      {
        'retain': 6,
        'attributes': {'color': null},
      },
    ]);
  });

  test('la recherche surligne par-dessus les fautes, puis disparaît', () {
    final doc = [
      {'insert': 'un mott ici\n'},
    ];
    final ops = calculerMarquage(doc, [(3, 4)], const [], [(3, 4), (8, 3)], (8, 3));
    expect(ops, [
      {'retain': 3},
      {'retain': 4, 'attributes': {'color': couleurRecherche}},
      {'retain': 1},
      {'retain': 3, 'attributes': {'color': couleurRechercheCourante}},
    ]);
    final marque = [
      {'insert': 'un '},
      {'insert': 'mott', 'attributes': {'color': couleurRecherche}},
      {'insert': ' '},
      {'insert': 'ici', 'attributes': {'color': couleurRechercheCourante}},
      {'insert': '\n'},
    ];
    // Recherche fermée : la faute reprend sa marque, le reste est effacé.
    expect(calculerMarquage(marque, [(3, 4)]), [
      {'retain': 3},
      {'retain': 4, 'attributes': {'color': couleurFaute}},
      {'retain': 1},
      {'retain': 3, 'attributes': {'color': null}},
    ]);
  });
}
