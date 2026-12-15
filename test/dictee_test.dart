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
}
