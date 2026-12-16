import 'dart:io';

import 'package:atelier_roman/conflits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reconnaît les copies de conflit et retrouve l\'original', () {
    const copie = '/r/Le Port/manuscrit/01/001-le-quai (conflit 2026-12-15 19h39).md';
    expect(estCopieConflit(copie), isTrue);
    expect(estCopieConflit('/r/Le Port/manuscrit/01/001-le-quai.md'), isFalse);
    expect(originalDe(copie), '/r/Le Port/manuscrit/01/001-le-quai.md');
    expect(dateDuConflit(copie), '2026-12-15 19h39');
    expect(originalDe('_modeles/personnages.schema (conflit 2026-12-15 19h39 2).json'), '_modeles/personnages.schema.json');
  });

  test('liste les conflits du dossier des romans, sans les dossiers cachés', () async {
    final d = await Directory.systemTemp.createTemp('conflits');
    addTearDown(() => d.delete(recursive: true));
    await File('${d.path}/R/manuscrit/a.md').create(recursive: true);
    await File('${d.path}/R/manuscrit/a (conflit 2026-12-15 19h39).md').create(recursive: true);
    await File('${d.path}/.synchro/x (conflit 2026-12-15 19h39).md').create(recursive: true);
    final l = await listerConflits(d.path);
    expect(l.map((c) => c.relatif), ['R/manuscrit/a (conflit 2026-12-15 19h39).md']);
    expect(l.single.original, '${d.path}/R/manuscrit/a.md');
    expect(l.single.originalExiste, isTrue);
  });

  test('repère les lignes qui diffèrent', () {
    final a = ['titre', 'le brouillard montait', '', 'fin'];
    final b = ['titre', 'le brouillard, dense et laiteux', '', 'modification', 'fin'];
    expect(lignesDifferentes(a, b), {1});
    expect(lignesDifferentes(b, a), {1, 3});
  });
}
