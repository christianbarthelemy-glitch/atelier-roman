import 'package:atelier_roman/ia/import_ia.dart';
import 'package:atelier_roman/import_manuscrit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('consigne de découpage : paragraphes numérotés, texte simplifié', () {
    final m = consigneDecoupageScenes(['Elle **court**.', 'Le lendemain, il pleut.'], 5);
    expect(m.last.contenu, contains('[5] Elle court.'));
    expect(m.last.contenu, contains('[6] Le lendemain, il pleut.'));
    expect(m.last.contenu, contains('La première scène commence au paragraphe [5]'));
    expect(consigneDecoupageScenes(['a'], 9, suite: true).last.contenu, contains('peut continuer une scène'));
  });

  test('lecture de la réponse : bornes, doublons, ordre, numéros en texte', () {
    const r = 'Voici : [{"debut": 7, "titre": "La lettre"}, {"debut": 1, "titre": " Arrivée  au port "}, '
        '{"debut": "12", "titre": "Hors limites"}, {"debut": 7, "titre": "Doublon"}, {"debut": "[4]", "titre": "Le quai"}]';
    expect(lireDecoupageScenes(r, 1, 10), [(1, 'Arrivée au port'), (4, 'Le quai'), (7, 'La lettre')]);
    expect(() => lireDecoupageScenes('rien', 1, 3), throwsA(anything));
  });

  test('coupures appliquées au plan comme par l\'IA', () {
    final m = ManuscritImporte('t', [
      Section(GenreSection.chapitre, 'Un', blocs: [for (var i = 1; i <= 6; i++) Bloc('P$i.')]),
    ]);
    // Ce que fait decouperSectionIa avec les coupures (0, « A »), (3, « B ») :
    m.sections.insert(1, Section(GenreSection.scene, 'A', blocs: [...m.sections[0].blocs]));
    m.sections[0].blocs.clear();
    m.couper(1, 3, GenreSection.scene, titre: 'B');
    final c = m.chapitres(const []).single;
    expect([for (final s in c.scenes) '${s.titre}=${s.corps.replaceAll('\n\n', '|')}'], ['A=P1.|P2.|P3.', 'B=P4.|P5.|P6.']);
  });
}
