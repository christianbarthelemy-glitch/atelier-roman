import 'dart:io';

import 'package:atelier_roman/structures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalogue cohérent', () {
    for (final s in [...structuresNarratives, ...arcsPersonnages]) {
      final ids = s.etapes.map((e) => e.id).toSet();
      expect(ids.length, s.etapes.length, reason: s.id);
      final positions = [for (final e in s.etapes) if (e.position != null) e.position!];
      expect(positions, orderedEquals([...positions]..sort()), reason: s.id);
      expect(positions.every((p) => p >= 0 && p <= 1), isTrue);
      if (s.methode) expect(positions, isEmpty);
    }
    expect(structuresNarratives.map((s) => s.id),
        containsAll(['trois-actes', 'voyage-heros', 'flocon', 'sept-points', 'save-the-cat']));
    expect(structureParId('save-the-cat')!.etapes, hasLength(15));
    expect(structureParId('voyage-heros')!.etapes, hasLength(12));
    expect(structureParId('flocon')!.etapes, hasLength(10));
    expect(structureParId('sept-points')!.etapes, hasLength(7));
  });

  test('nom d\'étape', () {
    expect(nomEtape('save-the-cat/catalyseur'), 'Catalyseur');
    expect(nomEtape('inconnue/x'), isNull);
    expect(nomEtape(null), isNull);
  });

  test('place dans le roman', () {
    expect(placeDansLeRoman([100, 100, 200], 0), 0);
    expect(placeDansLeRoman([100, 100, 200], 2), 0.5);
    expect(placeDansLeRoman([0, 0, 0, 0], 2), 0.5);
  });

  test('POEDEM', () {
    expect(casesPoedem({}), 0);
    expect(casesPoedem({'poedem': {'personnage': 'Alice', 'enjeu': ' ', 'manque': 'La lettre'}}), 2);
  });

  test('structure.json', () async {
    final d = Directory.systemTemp.createTempSync('structure');
    final s = StructureRoman(structure: 'trois-actes', notes: {'trois-actes/climax': 'Le phare'})
      ..arcs.add(ArcSuivi(id: '1', personnage: 'fiches/personnages/alice.md', arc: 'positif', notes: {'mensonge': 'Seule'}));
    await s.enregistrer(d.path);
    final l = await StructureRoman.charger(d.path);
    expect(l.structure, 'trois-actes');
    expect(l.notes['trois-actes/climax'], 'Le phare');
    expect(l.arcs.single.notes['mensonge'], 'Seule');
    expect((await StructureRoman.charger('${d.path}/absent')).structure, isNull);
  });
}
