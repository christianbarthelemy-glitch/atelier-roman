import 'package:atelier_roman/genealogie.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('générations et rangées', () {
    final f = Famille()
      ..ajouter('jean', 'paul', 'père de')
      ..ajouter('marie', 'paul', 'mère de')
      ..ajouter('jean', 'marie', 'conjoint de')
      ..ajouter('lea', 'paul', 'conjoint de')
      ..ajouter('zoe', 'paul', 'enfant de')
      ..ajouter('zoe', 'lea', 'fille de')
      ..ajouter('alice', 'bob', 'ami de');
    expect(f.personnes, {'jean', 'marie', 'paul', 'lea', 'zoe'});
    final g = f.generations();
    expect([g['jean'], g['marie'], g['paul'], g['lea'], g['zoe']], [0, 0, 1, 1, 2]);
    final r = f.rangees((p) => p);
    expect(r[0], ['jean', 'marie']);
    expect(r[1], ['paul', 'lea']);
    expect(r[2], ['zoe']);
  });
}
