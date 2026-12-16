import 'package:atelier_roman/ia/fiches_ia.dart';
import 'package:atelier_roman/modele.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final modele = Modele.depuisCarte({
    'title': 'Personnages',
    'titleSingular': 'Personnage',
    'properties': {
      'nom': {'type': 'string', 'title': 'Nom'},
      'portrait': {'type': 'string', 'format': 'image', 'title': 'Portrait'},
      'role': {'type': 'string', 'title': 'Rôle', 'enum': ['Protagoniste', 'Secondaire']},
      'age': {'type': 'number', 'title': 'Âge'},
      'apparence': {'type': 'string', 'format': 'textarea', 'title': 'Apparence'},
    },
  });

  test('nom sans précision et formes cherchées', () {
    expect(nomSansPrecision('Marguerite Bronté (28 ans)'), 'Marguerite Bronté');
    expect(formesDuNom('Marguerite Bronté (28 ans)'), ['Marguerite Bronté', 'Marguerite', 'Bronté']);
    expect(formesDuNom('Al'), ['Al']);
  });

  test("lit la réponse JSON de l'IA selon le modèle", () {
    final r = lireReponseFiche(
      'Voici la fiche :\n{"role": "secondaire", "age": "34 ans", "apparence": "Grande", "portrait": "x.png", "inconnu": 1}',
      modele,
    );
    expect(r, {'role': 'Secondaire', 'age': 34, 'apparence': 'Grande'});
  });

  test('réponse illisible', () {
    expect(() => lireReponseFiche('Je ne sais pas.', modele), throwsA(isA<Exception>()));
  });

  test('Q&A : aller-retour JSON', () {
    final e = EchangeQa('Qui es-tu ?', 'Personne.', date: DateTime(2026, 12, 16));
    final j = e.versJson();
    expect(j, {'question': 'Qui es-tu ?', 'reponse': 'Personne.', 'date': '2026-12-16'});
    expect(EchangeQa.depuisJson(j)!.reponse, 'Personne.');
    expect(EchangeQa.depuisJson({'question': ''}), isNull);
  });
}
