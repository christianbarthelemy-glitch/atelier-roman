import 'package:atelier_roman/ecrans/recherche_manuscrit.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:atelier_roman/src/rust/api/projet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('le choix Scène / Manuscrit est retenu', (t) async {
    Reglages.instance.rechercheManuscrit = false;
    final choix = <bool>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: ChoixPortee(manuscrit: false, onChoix: choix.add))),
    ));
    expect(find.text('Scène'), findsOneWidget);
    await t.tap(find.text('Manuscrit'));
    await t.pump();
    expect(choix, [true]);
    expect(Reglages.instance.rechercheManuscrit, isTrue);
    expect(Reglages.instance.versJson()['rechercheManuscrit'], isTrue);
  });

  testWidgets('« Scène » dans la fenêtre du manuscrit y renvoie avec la même recherche', (t) async {
    t.view.physicalSize = const Size(1200, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Reglages.instance.rechercheManuscrit = true;
    const projet = ProjetInfo(racine: '/nulle-part', titre: 'R', livres: [], chapitres: [], typesFiches: []);
    final requete = RequeteRecherche(texte: 'phare', casse: true);
    ResultatRechercheManuscrit? r;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => r = await rechercherDansManuscrit(context,
              projet: projet, requete: requete, sansScenes: false, depuisScene: true),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.text('Rechercher dans tout le manuscrit'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'phare rouge');
    await t.tap(find.text('Scène'));
    await t.pumpAndSettle();
    expect(r?.versScene, isTrue);
    expect(r?.modifie, isFalse);
    expect(requete.texte, 'phare rouge');
    expect(requete.casse, isTrue);
    expect(Reglages.instance.rechercheManuscrit, isFalse);
  });

  testWidgets('sans éditeur, la fenêtre ne propose pas « Scène »', (t) async {
    t.view.physicalSize = const Size(1200, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const projet = ProjetInfo(racine: '/nulle-part', titre: 'R', livres: [], chapitres: [], typesFiches: []);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => rechercherDansManuscrit(context, projet: projet, requete: RequeteRecherche(), sansScenes: false),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.text('Scène'), findsNothing);
  });
}
