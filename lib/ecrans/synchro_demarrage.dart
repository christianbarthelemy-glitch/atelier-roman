// Au lancement du logiciel, si un cloud est configuré : on attend la fin de la
// synchronisation avant de laisser travailler, pour toujours partir des
// dernières modifications faites sur les autres appareils.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../src/rust/api/synchro.dart' show RapportSynchro;
import '../synchro.dart';

/// Synchronise une fois au lancement, dans une fenêtre qui montre l'avancement.
/// Renvoie true si des fichiers ont été reçus ou supprimés (la liste des romans est à relire).
Future<bool> synchroniserAuDemarrage(BuildContext context) async {
  final s = Synchro.instance;
  if (!s.configuree || s.demarrageFait) return false;
  s.demarrageFait = true;
  final messager = ScaffoldMessenger.of(context);
  final navigateur = Navigator.of(context);
  final r = await showDialog<RapportSynchro>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DialogueSynchro(),
  );
  if (r == null) return false;
  signalerConflits(messager, navigateur, r);
  return r.recus > 0 || r.supprimes > 0 || r.conflits.isNotEmpty;
}

class _DialogueSynchro extends StatefulWidget {
  const _DialogueSynchro();

  @override
  State<_DialogueSynchro> createState() => _DialogueSynchroState();
}

class _DialogueSynchroState extends State<_DialogueSynchro> {
  Timer? _minuterie;
  String? _erreur;
  (int, int) _avancement = (0, 0);

  @override
  void initState() {
    super.initState();
    _lancer();
  }

  @override
  void dispose() {
    _minuterie?.cancel();
    super.dispose();
  }

  Future<void> _lancer() async {
    setState(() {
      _erreur = null;
      _avancement = (0, 0);
    });
    _minuterie?.cancel();
    _minuterie = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() => _avancement = Synchro.instance.avancement);
    });
    try {
      final r = await Synchro.instance.lancer();
      _minuterie?.cancel();
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      _minuterie?.cancel();
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (faits, total) = _avancement;
    final service = Synchro.instance.compte.nomService;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(_erreur == null ? 'Synchronisation en cours…' : 'Synchronisation impossible'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_erreur == null) ...[
              Text('Récupération de vos dernières modifications depuis $service avant de commencer.'),
              const SizedBox(height: 16),
              LinearProgressIndicator(value: total == 0 ? null : faits / total),
              const SizedBox(height: 8),
              Text(
                total == 0 ? 'Lecture de la liste des fichiers…' : 'Fichier $faits sur $total',
                style: theme.textTheme.bodySmall,
              ),
            ] else ...[
              Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 12),
              const Text(
                'Vérifiez la connexion à Internet. Si vous travaillez sans synchroniser, vos modifications '
                'seront envoyées à la prochaine synchronisation ; un texte modifié aussi sur un autre appareil '
                'ne sera jamais écrasé (les deux versions seront gardées).',
              ),
            ],
          ]),
        ),
        actions: [
          if (_erreur != null) ...[
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Travailler sans synchroniser')),
            FilledButton(onPressed: _lancer, child: const Text('Réessayer')),
          ],
        ],
      ),
    );
  }
}
