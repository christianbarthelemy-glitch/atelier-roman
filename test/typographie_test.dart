import 'package:atelier_roman/typographie.dart';
import 'package:flutter_quill/quill_delta.dart' show Delta;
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

  test('mot envoyé d\'un bloc par le clavier (IBus, clavier de téléphone)', () {
    // « d’ » corrigé, puis le clavier renvoie « 'u » à la place de « ’ » : rien ne doit revenir en arrière.
    expect(correctionsFrappe("Il d'u", 4, "'u", tout), [(4, 1, '’')]);
    // Mot entier inséré d'un coup.
    expect(correctionsFrappe("Il l'aujourd'hui", 3, "l'aujourd'hui", tout), [(4, 1, '’'), (12, 1, '’')]);
    // Apostrophe laissée en attente : corrigée à la lettre suivante.
    expect(correctionsFrappe("d'u", 2, 'u', tout), [(1, 1, '’')]);
    // Lettre seule : les règles habituelles.
    expect(correctionsFrappe("d'", 1, "'", tout), [(1, 1, '’')]);
    expect(correctionsFrappe('mot?', 3, '?', tout), [(3, 0, '\u00a0')]);
    // Collage de plusieurs lignes : pas touché ; règle désactivée : rien.
    expect(correctionsFrappe("a'b\nc'd", 0, "a'b\nc'd", tout), isEmpty);
    expect(correctionsFrappe("l'eau", 0, "l'eau", {'apos': false}), isEmpty);
    // Texte qui ne correspond pas : rien.
    expect(correctionsFrappe('abc', 1, 'x', tout), isEmpty);
  });

  test('insertion lue dans une modification de l\'éditeur', () {
    expect(insertionDe(Delta()..retain(4)..insert("'u")..delete(1)), (4, "'u"));
    expect(insertionDe(Delta()..insert('a')), (0, 'a'));
    expect(insertionDe(Delta()..retain(3)..delete(1)), isNull);
    expect(insertionDe(Delta()..retain(1)..insert('a')..retain(2)..insert('b')), isNull);
  });

  group('guillemets de dialogue', () {
    const guill = {'apos': true, 'esp': true, 'nbsp': true, 'guill': true};
    const seuls = {'guill': true};

    test('frappe : impair ouvrant, pair fermant', () {
      expect(taper('"Oui", dit-il. "Non."', guill), '«\u00a0Oui\u00a0», dit-il. «\u00a0Non.\u00a0»');
      expect(taper('"Oui" "Non"', seuls), '«Oui» «Non»');
      // Espace tapée avant le guillemet fermant : elle devient insécable.
      expect(taper('"Oui "', guill), '«\u00a0Oui\u00a0»');
      // Sans la règle, rien ne change.
      expect(taper('"Oui"', tout), '"Oui"');
    });

    test('frappe : les « » déjà présents comptent', () {
      expect(taper('« Bonjour "', guill), '«\u00a0Bonjour\u00a0»');
      expect(taper('« Bonjour » "Salut"', seuls), '« Bonjour » «Salut»');
    });

    test('dialogue sur plusieurs paragraphes', () {
      expect(guillemetOuvert('«\u00a0Viens.\nIl faut partir'), isTrue);
      expect(guillemetOuvert('"a" "b'), isTrue);
      expect(guillemetOuvert('"a" "b"'), isFalse);
    });

    test('texte entier (import, dictée)', () {
      expect(corrigerTexte('Il dit : "Viens ici." Puis "Pars !"', guill),
          'Il dit\u00a0: «\u00a0Viens ici.\u00a0» Puis «\u00a0Pars\u00a0!\u00a0»');
      expect(corrigerTexte('" Oui  "', guill), '«\u00a0Oui\u00a0»');
      expect(corrigerTexte('"Oui"', seuls), '«Oui»');
      expect(corrigerTexte('fin."', guill, guillemetOuvert: true), 'fin.\u00a0»');
      // Guillemet en fin ou en début de ligne : pas d'insécable du côté du saut de ligne.
      expect(corrigerTexte('"\nSuite"', guill), '«\nSuite\u00a0»');
      expect(corrigerTexte('Elle dit "oui"', {'guill': false, 'nbsp': true}), 'Elle dit "oui"');
    });

    test('import avec nettoyage', () {
      expect(corrigerImport('"Bonjour", dit-elle.\n\n"Au revoir"\n', guill),
          '«\u00a0Bonjour\u00a0», dit-elle.\n\n«\u00a0Au revoir\u00a0»\n');
    });

    test('Grammalecte ne vérifie pas les guillemets', () {
      expect(reglesTypographie.containsKey('guill'), isTrue);
      expect(reglesSansGrammalecte, contains('guill'));
    });
  });
}
