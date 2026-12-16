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
  await RustLib.init();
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
      title: 'Atelier Roman',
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
