// ignore_for_file: deprecated_member_use
import 'package:flutter_localizations/flutter_localizations.dart' as flutter_loc show GlobalMaterialLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import 'ecrans/accueil.dart';
import 'reglages.dart';
import 'synchro.dart';
import 'src/rust/api/grammaire.dart' show definirTypographie, preparerGrammaire;
import 'src/rust/api/orthographe.dart' show preparerOrthographe;
import 'src/rust/frb_generated.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await RustLib.init();
  } catch (e) {
    // Sans le cœur, rien ne fonctionne : on montre l'erreur au lieu de rester
    // bloqué sur l'écran de lancement.
    runApp(_ErreurDemarrage('$e'));
    return;
  }
  await Reglages.instance.charger();
  await Synchro.instance.charger();
  preparerOrthographe(); // charge le dictionnaire en arrière-plan
  if (Reglages.instance.typographie) definirTypographie(active: true);
  if (Reglages.instance.grammaire) preparerGrammaire(); // Grammalecte, en arrière-plan
  runApp(const AtelierRoman());
}

class AtelierRoman extends StatelessWidget {
  const AtelierRoman({super.key});

  static ThemeData _theme(Brightness luminosite) => ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8A5A2B),
          brightness: luminosite,
        ),
        useMaterial3: true,
      );

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    return ListenableBuilder(listenable: r, builder: (context, _) => MaterialApp(
      title: 'Graphiarium',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: r.theme,
      builder: (context, enfant) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(r.tailleInterface)),
        child: enfant!,
      ),
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        // Les menus de l'éditeur (clic droit) viennent de la bibliothèque Material
        // de Flutter : ils ont besoin de ses propres traductions.
        flutter_loc.GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      home: const EcranAccueil(),
    ));
  }
}

/// Écran affiché si le cœur de l'application ne se charge pas.
class _ErreurDemarrage extends StatelessWidget {
  const _ErreurDemarrage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Graphiarium ne peut pas démarrer', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  const Text("Le cœur de l'application ne s'est pas chargé. Envoyez ce message au développeur :"),
                  const SizedBox(height: 12),
                  SelectableText(message, style: const TextStyle(fontFamily: 'monospace')),
                ]),
              ),
            ),
          ),
        ),
      );
}
