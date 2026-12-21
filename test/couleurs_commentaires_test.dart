import 'dart:io';

import 'package:atelier_roman/commentaires.dart';
import 'package:atelier_roman/ecrans/commentaires.dart';
import 'package:atelier_roman/stockage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('fenêtre du commentaire : choix de la couleur', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SaisieCommentaire? r;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => r = await demanderCommentaire(context, extrait: 'le port'),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Idée'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'à creuser');
    await tester.tap(find.text('Idée'));
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(r, (texte: 'à creuser', couleur: 0x1E88E5));
    expect(CouleursCommentaires.instance.proposee, 0x1E88E5);
  });

  testWidgets('palette : ajouter une couleur, enregistrée dans le dossier des romans', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dossier = Directory.systemTemp.createTempSync('romans');
    addTearDown(() => dossier.deleteSync(recursive: true));
    dernierDossierRomans = dossier.path;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: EditeurCouleursCommentaires()))));
    expect(find.text('À revoir'), findsOneWidget);
    await tester.tap(find.text('Ajouter une couleur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Plus tard');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // Laisse l'écriture du fichier (vraies entrées-sorties) se terminer.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    final palette = CouleursCommentaires.instance.liste;
    expect(palette.length, couleursCommentairesParDefaut.length + 1);
    expect(palette.last.libelle, 'Plus tard');
    expect(File('${dossier.path}/_commentaires/couleurs.json').existsSync(), isTrue);
    expect(find.text('Plus tard'), findsOneWidget);
  });
}
