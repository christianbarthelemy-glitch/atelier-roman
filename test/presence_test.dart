import 'package:atelier_roman/presence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mentions et absences', () {
    final t = normaliserPourPresence("Alice Morvan entra. « Alice ! » Morvan ? L'alice-bleue. Alicette.");
    expect(mentions('Alice Morvan', t), 3);
    expect(mentions('Léa', normaliserPourPresence('LÉA et Léa')), 2);
    expect(plusLongueAbsence([0, 2, 0, 0, 0, 1, 0]), (2, 3));
    expect(plusLongueAbsence([0, 0]), isNull);
    expect(plusLongueAbsence([1, 0, 0]), (1, 2));
  });
}
