import 'package:atelier_roman/typographie.dart';
import 'package:flutter_test/flutter_test.dart';

const tout = {'apos': true, 'esp': true, 'nbsp': true};

/// Simule la frappe de [s] caractère par caractère, avec les corrections.
String taper(String s, [Map<String, bool> regles = tout]) {
  var t = '';
  for (final c in s.split('')) {
    final i = t.length;
    t = t + c;
    final r = correctionFrappe(t, i, c, regles);
    if (r != null) t = t.replaceRange(r.$1, r.$1 + r.$2, r.$3);
  }
  return t;
}

void main() {
  test('frappe', () {
    expect(taper("L'enfant  dit : « Quoi ? Non! »"), 'L’enfant dit\u00a0: «\u00a0Quoi\u00a0? Non\u00a0!\u00a0»');
    expect(taper('Il est 10:30, voir http://x'), 'Il est 10:30, voir http://x');
    expect(taper(' Début'), 'Début');
    expect(taper("L'a  b ?", {'apos': false, 'esp': false, 'nbsp': false}), "L'a  b ?");
    expect(taper('«Oui»'), '«\u00a0Oui\u00a0»');
  });

  test('texte entier (dictée)', () {
    expect(corrigerTexte("l'homme  dit : « oui » ? non!", tout), 'l’homme dit\u00a0: «\u00a0oui\u00a0»\u00a0? non\u00a0!');
    expect(corrigerTexte('Quoi ?!', tout), 'Quoi\u00a0?!');
    expect(corrigerTexte("l'a", {'apos': false}), "l'a");
  });

  test('import avec corrections', () {
    const tout = {'apos': true, 'esp': true, 'nbsp': true};
    const brut = '  L\'été  arrive ;\r\n\tIl dit : « oui »  \r\n\r\nFin?';
    final propre = corrigerImport(brut, tout);
    expect(propre, 'L’été arrive\u00a0;\nIl dit\u00a0: «\u00a0oui\u00a0»\n\nFin\u00a0?');
    // Règles désactivées : seules les fins de ligne sont unifiées.
    expect(corrigerImport(brut, const {}), brut.replaceAll('\r\n', '\n'));
    // Texte brut : une ligne = un paragraphe, les lignes vides ne s'ajoutent pas.
    expect(corrigerImport('Un.\nDeux.\n\n \nTrois.', const {}, lignesParagraphes: true), 'Un.\n\nDeux.\n\nTrois.');
    expect(nombreCorrections('abc', 'abc'), 0);
    expect(nombreCorrections("l'été", 'l’été'), 1);
    expect(nombreCorrections('a  b', 'a b'), 1);
  });
}
