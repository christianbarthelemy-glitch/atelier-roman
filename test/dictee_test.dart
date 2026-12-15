import 'package:atelier_roman/dictee.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ponctuation dictée en français', () {
    expect(ponctuationParlee('Bonjour virgule Alice point'), 'Bonjour, Alice.');
    expect(ponctuationParlee("Tu viens point d'interrogation"), 'Tu viens ?');
    expect(ponctuationParlee('Il dit deux points ouvrez les guillemets non fermez les guillemets'),
        'Il dit : « non »');
    expect(ponctuationParlee('fin du chapitre à la ligne Suite'), 'fin du chapitre\nSuite');
    // « point » au milieu d'une phrase reste un mot.
    expect(ponctuationParlee('à ce point précis'), 'à ce point précis');
  });

  test('ponctuation dictée avec Whisper (signes ajoutés par le modèle)', () {
    expect(ponctuationParlee('Puis elle se retourna vers la mer, virgule, et attendit point.'),
        'Puis elle se retourna vers la mer, et attendit.');
    expect(ponctuationParlee('attendit le bateau. À la ligne.'), 'attendit le bateau.');
    expect(ponctuationParlee('le bateau point à la ligne. Ensuite'), 'le bateau.\nEnsuite');
    expect(ponctuationParlee("Tu viens, point d'interrogation."), 'Tu viens\u202f?');
    expect(ponctuationParlee('Il était une fois.'), 'Il était une fois.');
  });
}
