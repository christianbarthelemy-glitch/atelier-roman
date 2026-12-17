// Premier lancement : où ranger les romans, et synchronisation cloud (facultative),
// avant d'arriver à l'accueil.
import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import 'accueil.dart';
import 'choix_dossier.dart';
import 'reglages.dart' show SectionNextcloud;

class EcranPremierLancement extends StatelessWidget {
  const EcranPremierLancement({super.key});

  Future<void> _commencer(BuildContext context) async {
    await Reglages.instance.modifier((r) => r.premierLancement = false);
    if (!context.mounted) return;
    // L'accueil synchronise aussitôt : les romans déjà présents sur le cloud arrivent.
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const EcranAccueil()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget etape(String numero, String titre, String texte) => Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 14, child: Text(numero, style: theme.textTheme.labelLarge)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(texte, style: theme.textTheme.bodyMedium),
              ]),
            ),
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 32, 24, 32), children: [
              Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset('assets/icone.png', width: 52, height: 52),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text('Bienvenue dans Graphiarium', style: theme.textTheme.headlineMedium)),
              ]),
              const SizedBox(height: 12),
              Text(
                'Deux réglages avant de commencer. Vous pourrez les changer plus tard dans les Réglages '
                '(onglet Sauvegarde).',
                style: theme.textTheme.bodyLarge,
              ),
              etape('1', 'Où ranger vos romans ?', 'Vos romans sont de simples fichiers, rangés dans ce dossier.'),
              const ChoixDossierRomans(),
              etape(
                '2',
                'Synchroniser avec un cloud (facultatif)',
                'Pour retrouver vos romans sur tous vos appareils, et en garder une copie. Si votre cloud contient '
                    'déjà des romans, ils seront téléchargés en arrivant à l\'accueil.',
              ),
              const SectionNextcloud(),
              const SizedBox(height: 32),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  autofocus: true,
                  onPressed: () => _commencer(context),
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Commencer'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
