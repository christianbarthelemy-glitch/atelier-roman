import 'package:atelier_roman/ecrans/aide.dart';
import 'package:atelier_roman/ecrans/recherche_manuscrit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remplacer dans une scène garde la mise en forme et les notes', () {
    final q = RequeteRecherche(texte: 'Alice', motEntier: true);
    const corps = 'Alice et **Alice** marchent.^[Note sur Alice]\n\nAlicette reste.\n';
    expect(texteDeScene(corps), contains('Alice et Alice marchent.'));
    expect(remplacerDansCorps(corps, q.motif!, 'Léa'), 'Léa et **Léa** marchent.^[Note sur Alice]\n\nAlicette reste.\n');
    // Sans « Mot entier » ni majuscules respectées.
    final q2 = RequeteRecherche(texte: 'alice');
    expect(remplacerDansCorps('Alicette.\n', q2.motif!, 'Léa'), 'Léatte.\n');
  });

  test('guide : parties, recherche sans accents et surlignage', () {
    const guide = '# Guide\n\nIntro.\n\n## Écrire\n\nTexte.\n\n### Notes\n\nUne note éclair.\n\n## Exporter\n\n![x](a.png)\n';
    final p = decouperGuide(guide);
    expect(p.map((e) => e.titre), ['', 'Écrire', 'Notes', 'Exporter']);
    expect(p[2].parent, 'Écrire');
    // Fins de ligne Windows.
    expect(decouperGuide(guide.replaceAll('\n', '\r\n')).map((e) => e.titre), ['', 'Écrire', 'Notes', 'Exporter']);
    expect(normaliserRecherche('Éclair'), 'eclair');
    final m = marquerRecherche(p[2].texte, ['eclair']);
    expect(m, contains('\uE000éclair\uE001'));
  });
}
