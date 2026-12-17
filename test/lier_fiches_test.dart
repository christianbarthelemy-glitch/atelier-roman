import 'package:atelier_roman/ecrans/chronologie.dart';
import 'package:atelier_roman/ecrans/lier_fiches.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fiches citées dans le texte', () {
    final a = AnnuaireFiches.vide();
    a.fiches['personnages/alice.md'] = (nom: 'Alice Morvan', type: 'Personnage', typeId: 'personnages');
    a.fiches['personnages/eloise.md'] = (nom: 'Éloïse', type: 'Personnage', typeId: 'personnages');
    a.fiches['lieux/port.md'] = (nom: 'Le port des Brumes', type: 'Lieu', typeId: 'lieux');
    a.fiches['lieux/ile.md'] = (nom: 'Île aux Moines', type: 'Lieu', typeId: 'lieux');
    a.fiches['objets/le.md'] = (nom: 'Le', type: 'Objet', typeId: 'objets');
    const texte = "Morvan regarda Eloise. Le brouillard couvrait les brumes du quai, l'île restait loin.";
    // « Morvan » suffit, accents ignorés, « Brumes » reconnu ; « île » (3 lettres) et
    // le petit mot « Le » ne suffisent pas.
    expect(fichesCitees(a, texte, const []), ['personnages/alice.md', 'lieux/port.md', 'personnages/eloise.md']);
    // Déjà liée : plus proposée.
    expect(fichesCitees(a, texte, const ['lieux/port.md']), ['personnages/alice.md', 'personnages/eloise.md']);
    // Un mot n'est reconnu qu'en entier.
    expect(fichesCitees(a, 'Les Morvanais arrivent.', const []), isEmpty);
    expect(fichesCitees(a, '', const []), isEmpty);
  });
}
