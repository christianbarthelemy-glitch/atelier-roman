import 'package:atelier_roman/caracteres.dart';
import 'package:flutter_test/flutter_test.dart';

StyleLettres _style(String id) => stylesLettres.firstWhere((s) => s.id == id);

void main() {
  test('styles de lettres', () {
    expect(_style('gras').appliquer('Abc 12'), '𝐀𝐛𝐜 𝟏𝟐');
    expect(_style('cursive').appliquer('Bel'), 'ℬℯ𝓁');
    expect(_style('gothique').appliquer('Château'), 'ℭ𝔥𝔞\u0302𝔱𝔢𝔞𝔲');
    expect(_style('ajouree').appliquer('RQ'), 'ℝℚ');
    expect(_style('petites-capitales').appliquer('Paris'), 'Pᴀʀɪꜱ');
    expect(_style('cerclees').appliquer('a1'), 'ⓐ①');
    expect(_style('italique').appliquer('h'), 'ℎ');
    // Accents gardés, ponctuation inchangée.
    expect(_style('sans-gras').appliquer('Été !'), '𝗘\u0301𝘁𝗲\u0301 !');
  });

  test('casse', () {
    expect(enMajuscules('école œuvre'), 'ÉCOLE ŒUVRE');
    expect(enPhrase('ÉTÉ. eN VILLE'), 'Été. En ville');
    expect(enTitre("île-de-france l'été"), "Île-De-France L'Été");
  });

  test('familles', () {
    final majuscules = famillesCaracteres.first.caracteres;
    expect(majuscules, containsAll(['É', 'À', 'Ç', 'Œ']));
  });
}
