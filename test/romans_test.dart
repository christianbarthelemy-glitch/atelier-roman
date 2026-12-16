import 'package:atelier_roman/conflits.dart';
import 'package:atelier_roman/romans.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nom d\'un chemin vide (Analyse, Notes et idées)', () {
    expect(nomDe(''), '');
    expect(nomDe('manuscrit/01-a/001-b.md'), '001-b.md');
    expect(estCopieConflit(''), isFalse);
  });
}
