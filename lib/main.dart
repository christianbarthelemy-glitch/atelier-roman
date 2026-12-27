// ignore_for_file: deprecated_member_use
import 'package:flutter_localizations/flutter_localizations.dart' as flutter_loc show GlobalMaterialLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:async';
import 'dart:io';

import 'dart:ui' show AppExitResponse;

import 'ecrans/accueil.dart';
import 'ecrans/premier_lancement.dart';
import 'journal.dart';
import 'modifications.dart';
import 'polices.dart';
import 'reglages.dart';
import 'synchro.dart';
import 'src/rust/api/grammaire.dart' show definirTypographie, preparerGrammaire;
import 'src/rust/api/orthographe.dart' show preparerOrthographe;
import 'src/rust/frb_generated.dart';
import 'positions.dart';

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
  await Positions.instance.charger();
  PolicesInstallees.instance.charger();
  await Synchro.instance.charger();
  preparerOrthographe(); // charge le dictionnaire en arrière-plan
  if (Reglages.instance.typographieVerifiee) definirTypographie(active: true);
  if (Reglages.instance.grammaire) preparerGrammaire(); // Grammalecte, en arrière-plan
  runApp(const AtelierRoman());
}

class AtelierRoman extends StatefulWidget {
  const AtelierRoman({super.key});

  @override
  State<AtelierRoman> createState() => _AtelierRomanState();
}

class _AtelierRomanState extends State<AtelierRoman> {
  static ThemeData _theme(Brightness luminosite) => ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8A5A2B),
          brightness: luminosite,
        ),
        useMaterial3: true,
      );

  final _navigateur = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _cycle;

  @override
  void initState() {
    super.initState();
    _cycle = AppLifecycleListener(onExitRequested: _demandeSortie, onHide: _cachee);
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  /// Android (et iOS) : l'application peut être fermée à tout moment une fois
  /// cachée. On enregistre tout, puis on envoie au cloud ce qui a changé.
  Future<void> _cachee() async {
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    if (!Platform.isIOS) return _enregistrerEtEnvoyer();
    // iOS fige l'application quelques secondes après : on demande un délai (environ 30 s).
    const canal = MethodChannel('graphiarium/systeme');
    try {
      await canal.invokeMethod<void>('debutTache');
    } catch (_) {}
    try {
      await _enregistrerEtEnvoyer();
    } finally {
      unawaited(canal.invokeMethod<void>('finTache').catchError((_) {}));
    }
  }

  Future<void> _enregistrerEtEnvoyer() async {
    await JournalEcriture.instance.enregistrer();
    await Modifications.instance.toutEnregistrer();
    if (await Modifications.instance.verifierAEnvoyer()) {
      try {
        await Synchro.instance.lancer();
      } catch (_) {
        // L'erreur s'affichera sur l'accueil ; la prochaine synchronisation reprendra.
      }
    }
  }

  /// Ordinateur : fermeture de la fenêtre. S'il reste quelque chose à enregistrer
  /// ou à envoyer, on demande (« Oui » par défaut).
  Future<AppExitResponse> _demandeSortie() async {
    await JournalEcriture.instance.enregistrer();
    final m = Modifications.instance;
    final aEnregistrer = m.aEnregistrer;
    final aEnvoyer = await m.verifierAEnvoyer();
    final context = _navigateur.currentContext;
    if ((!aEnregistrer && !aEnvoyer) || context == null || !context.mounted) return AppExitResponse.exit;
    final choix = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Enregistrer avant de quitter ?'),
        content: SizedBox(
          width: 460,
          child: Text([
            if (aEnregistrer) 'Des modifications ne sont pas encore enregistrées sur cet ordinateur.',
            if (aEnvoyer || (aEnregistrer && Synchro.instance.configuree))
              'Des modifications ne sont pas encore envoyées vers Nextcloud.',
            if (Synchro.instance.configuree) '« Oui » enregistre tout, synchronise, puis ferme Graphiarium.',
          ].join('\n\n')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'annuler'), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, 'quitter'), child: const Text('Quitter sans enregistrer')),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, 'oui'), child: const Text('Oui, enregistrer')),
        ],
      ),
    );
    if (choix == 'quitter') return AppExitResponse.exit;
    if (choix != 'oui' || !context.mounted) return AppExitResponse.cancel;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(width: 16),
          Expanded(child: Text('Enregistrement et synchronisation…')),
        ]),
      ),
    );
    String? erreur;
    await m.toutEnregistrer();
    if (Synchro.instance.configuree) {
      try {
        await Synchro.instance.lancer();
      } catch (e) {
        erreur = '$e';
      }
    }
    if (!context.mounted) return AppExitResponse.exit;
    Navigator.of(context).pop();
    if (erreur == null && !m.aEnregistrer) return AppExitResponse.exit;
    final quand = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Quitter quand même ?'),
        content: SizedBox(
          width: 460,
          child: Text([
            if (m.aEnregistrer) "Une modification n'a pas pu être enregistrée.",
            if (erreur != null) 'La synchronisation a échoué : $erreur\n\nVos textes sont bien enregistrés sur cet ordinateur ; '
                'ils partiront à la prochaine synchronisation.',
          ].join('\n\n')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Quitter')),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: const Text('Rester')),
        ],
      ),
    );
    return quand == true ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    return ListenableBuilder(listenable: r, builder: (context, _) => MaterialApp(
      navigatorKey: _navigateur,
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
      home: r.premierLancement ? const EcranPremierLancement() : const EcranAccueil(),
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
