import 'package:atelier_roman/types_relations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inverse des relations', () {
    final types = typesRelationsParDefaut();
    expect(inverseDe('parent de', types), 'enfant de');
    expect(inverseDe('  Mentor de ', types), 'élève de');
    expect(inverseDe('rival de', types), 'rival de');
    expect(inverseDe('voisin de', types), isNull);
    expect(inverseDe('possède', [TypeRelation('possède')]), isNull);
  });
}
