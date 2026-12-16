import 'package:atelier_roman/reglages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('structure sans scènes', () {
    expect(sansScenes(const []), isFalse);
    expect(sansScenes(const ['Livre']), isFalse);
    expect(sansScenes(const [marqueSansScene]), isTrue);
    expect(sansScenes(const ['Partie', 'Chapitre']), isTrue);
    expect(regroupements(const ['Partie', 'Chapitre']), ['Partie']);
    expect(regroupements(const ['Tome', 'Partie']), ['Tome', 'Partie']);
    expect(nomStructure(const []), 'Chapitre > Scène');
    expect(nomStructure(const [marqueSansScene]), 'Chapitre');
    expect(nomStructure(const ['Partie', 'Chapitre']), 'Partie > Chapitre');
    expect(structureDe(const ['Tome'], scenes: false), ['Tome', 'Chapitre']);
    expect(structureDe(const ['Tome'], scenes: true), ['Tome']);
  });

  test('lecture du texte tapé', () {
    expect(lireNiveaux('Tome > Partie > Chapitre > Scène'), ['Tome', 'Partie']);
    expect(texteSansScenes('Partie > Chapitre'), isTrue);
    expect(texteSansScenes('chapitre'), isTrue);
    expect(texteSansScenes('Partie > Chapitre > Scène'), isFalse);
    expect(texteSansScenes('Tome'), isFalse);
  });
}
