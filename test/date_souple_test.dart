import 'package:atelier_roman/date_souple.dart';
import 'package:atelier_roman/modele.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dates souples comprises', () {
    String c(String t) => DateSouple.lire(t).comprehension;
    expect(c('Vers 1908'), '≈ 1908');
    expect(c('printemps 1912'), '≈ printemps 1912');
    expect(c('12 mars 1908'), '12 mars 1908');
    expect(c('1er décembre 1870'), '1er décembre 1870');
    expect(c('fin août 1914'), '≈ août 1914');
    expect(c('1858-06-20'), '20 juin 1858');
    expect(c('1870-05-02T00:00:00.000'), '2 mai 1870');
    expect(c('14/03/1892'), '14 mars 1892');
    expect(c('années 1920'), '≈ 1920');
    expect(c('-52'), '52 av. J.-C.');
    expect(DateSouple.lire('avant la guerre').comprise, isFalse);
    expect(DateSouple.lire('').comprise, isFalse);
  });

  test('calendrier, écriture et âge', () {
    expect(DateSouple.ecrire(DateTime(1908, 3, 12)), '12 mars 1908');
    expect(DateSouple.ecrire(DateTime(1908, 3, 1)), '1er mars 1908');
    expect(DateSouple.lire(DateSouple.ecrire(DateTime(1908, 3, 12))).pourCalendrier, DateTime(1908, 3, 12));
    expect(DateSouple.lire('vers 1908').pourCalendrier, DateTime(1908));
    expect(DateSouple.lire('12 mars 1908').ageA(DateTime(1942, 3, 11)), 33);
    expect(DateSouple.lire('12 mars 1908').ageA(DateTime(1942, 3, 12)), 34);
    expect(DateSouple.lire('vers 1908').ageA(DateTime(1942, 1, 1)), 34);
  });

  test('le champ date souple est enregistré dans le modèle', () {
    final c = Champ(cle: 'naissance', titre: 'Naissance', sorte: SorteChamp.dateSouple);
    expect(c.versJson()['format'], 'date-souple');
    expect(Champ.depuisJson('naissance', c.versJson()).estDateSouple, isTrue);
  });
}
