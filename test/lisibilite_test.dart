import 'package:atelier_roman/lisibilite.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('syllabes et indice', () {
    expect(syllabes('maison'), 2);
    expect(syllabes('table'), 1);
    expect(syllabes('tables'), 1);
    expect(syllabes('été'), 2);
    expect(syllabes('le'), 1);
    final l = mesurerLisibilite("Le chat dort. Il fait beau aujourd'hui !\nLa mer est calme.");
    expect(l.phrases, 3);
    expect(l.mots, 12);
    expect(l.indice, greaterThan(80));
    final dur = mesurerLisibilite('Les considérations épistémologiques contemporaines concernant '
        'l’intentionnalité phénoménologique demeurent fondamentalement indissociables '
        'd’une problématisation ontologique rigoureusement circonstanciée.');
    expect(dur.indice, lessThan(30));
    expect(dur.appreciation, 'très difficile');
  });
}
