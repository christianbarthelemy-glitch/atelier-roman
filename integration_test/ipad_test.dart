// Essai de l'application complète dans un simulateur d'iPad (voir .github/workflows/ipad.yml) :
//   flutter test integration_test/ipad_test.dart -d <simulateur>
// Vérifie ce qui dépend d'iOS : cœur Rust, grammaire, dossier des romans, réglages, voix.
import 'dart:io';

import 'package:atelier_roman/lecture.dart';
import 'package:atelier_roman/main.dart' as appli;
import 'package:atelier_roman/polices.dart';
import 'package:atelier_roman/src/rust/api/grammaire.dart';
import 'package:atelier_roman/src/rust/api/ia.dart';
import 'package:atelier_roman/src/rust/api/orthographe.dart';
import 'package:atelier_roman/stockage.dart';
import 'package:atelier_roman/synchro.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Laisse l'application travailler (et la capture d'écran se faire).
  Future<void> attendre(WidgetTester t, int secondes) async {
    for (var i = 0; i < secondes * 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('Graphiarium démarre et fonctionne sur iPad', (t) async {
    await appli.main();
    await attendre(t, 6);
    expect(find.text('Bienvenue dans Graphiarium'), findsOneWidget);

    // Cœur Rust : orthographe, grammaire (QuickJS), llama.cpp, mémoire de l'appareil.
    expect(await motConnu(mot: 'maison'), isTrue);
    expect(await motConnu(mot: 'maizon'), isFalse);
    await preparerGrammaire();
    expect(await verifierGrammaire(texte: 'Les petite maisons sont blanche.'), isNotEmpty);
    expect(await architecturesPrisesEnCharge(), contains('gemma3'));
    expect((await infosMateriel()).ramTotale, greaterThan(BigInt.zero));

    // Dictée hors ligne : la bibliothèque sherpa-onnx se charge.
    so.initBindings();
    expect(so.getVersion(), isNotEmpty);

    // Romans dans Documents/Romans, donc visibles dans l'app Fichiers.
    final romans = await dossierRomans();
    expect(romans.path, endsWith('/Documents/Romans'));
    expect(cheminLisible('${romans.path}/Essai'), 'Fichiers › Sur mon iPad › Graphiarium › Romans › Essai');

    // Le compte Nextcloud s'enregistre (pas de « chmod » sur iOS).
    await Synchro.instance.enregistrer();

    // Canaux natifs : polices et voix du système.
    await PolicesInstallees.instance.charger();
    expect(PolicesInstallees.instance.installee('Georgia'), isTrue);
    await LectureVoix.instance
        .lire(['Bonjour.']).timeout(const Duration(seconds: 40));

    // Parcours : premier lancement, accueil, roman d'exemple.
    final commencer = find.text('Commencer');
    await t.ensureVisible(commencer);
    await attendre(t, 1);
    await t.tap(commencer);
    await attendre(t, 6);
    expect(find.text('Mes romans'), findsOneWidget);
    await t.tap(find.text("Roman d'exemple"));
    await attendre(t, 12);
    expect(await File('${romans.path}/Le Port des Brumes/projet.json').exists(), isTrue);
    expect(find.text('Mes romans').hitTestable(), findsNothing);
    final scene = find.text('Le quai');
    expect(scene, findsWidgets);
    await t.tap(scene.first);
    await attendre(t, 10);
    expect(t.takeException(), isNull);
  });
}
