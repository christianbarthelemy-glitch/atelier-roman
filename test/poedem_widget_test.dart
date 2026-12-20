import 'package:atelier_roman/ecrans/structure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('poedem', (t) async {
    final meta = <String, dynamic>{'poedem': {'personnage': 'Alice'}};
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          Card(
            child: ExpansionTile(
              key: const ValueKey('x'),
              title: const Text('Scène'),
              trailing: const Chip(label: Text('1/6')),
              children: [ChampsPoedem(meta: meta, onModifie: () {})],
            ),
          ),
        ]),
      ),
    ));
    await t.tap(find.text('Scène'));
    await t.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
  });
}
