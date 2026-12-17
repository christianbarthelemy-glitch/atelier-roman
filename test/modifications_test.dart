import 'package:atelier_roman/modifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('à enregistrer, puis à envoyer', () async {
    final m = Modifications.instance;
    final ecran = Object();
    var enregistrements = 0;
    expect(m.aEnregistrer, isFalse);
    m.modifie(ecran, () async {
      enregistrements++;
      m.enregistre(ecran);
    });
    expect(m.aEnregistrer, isTrue);
    await m.toutEnregistrer();
    expect(enregistrements, 1);
    expect(m.aEnregistrer, isFalse);
    expect(m.aEnvoyer, isTrue);
    m.synchronise();
    expect(m.aEnvoyer, isFalse);

    final autre = Object();
    m.modifie(autre, () async {});
    m.oublier(autre);
    expect(m.aEnregistrer, isFalse);
  });
}
