import 'package:atelier_roman/modele.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('les onglets des fiches sont lus, rangés et réécrits', () {
    final m = Modele.depuisCarte({
      'title': 'Personnages',
      'properties': {
        'nom': {'type': 'string', 'title': 'Nom'},
        'passe': {'type': 'string', 'title': 'Passé', 'x-onglet': 'Histoire'},
        'yeux': {'type': 'string', 'title': 'Yeux', 'x-onglet': 'Inconnu'},
      },
      'x-ordre': ['nom', 'passe', 'yeux'],
      'x-onglets': ['Identité', 'Histoire'],
    });
    expect(m.onglets, ['Identité', 'Histoire']);
    // Sans onglet (ou avec un onglet disparu) : le premier.
    expect(m.champsDe('Identité').map((c) => c.cle), ['nom', 'yeux']);
    expect(m.champsDe('Histoire').map((c) => c.cle), ['passe']);

    m.renommerOnglet('Histoire', 'Passé');
    expect(m.champsDe('Passé').map((c) => c.cle), ['passe']);
    final j = m.versJson();
    expect(j['x-onglets'], ['Identité', 'Passé']);
    expect((j['properties'] as Map)['passe']['x-onglet'], 'Passé');

    m.supprimerOnglet('Passé');
    expect(m.onglets, ['Identité']);
    expect(m.champsDe('Identité').length, 3);
    m.supprimerOnglet('Identité');
    expect(m.versJson().containsKey('x-onglets'), isFalse);
  });
}
