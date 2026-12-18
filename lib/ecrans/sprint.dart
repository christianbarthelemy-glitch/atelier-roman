// Sprint d'écriture (minuteur et mots écrits pendant le sprint) et mots du jour,
// dans la ligne du bas de l'éditeur.
import 'package:material_ui/material_ui.dart';

import '../journal.dart';

const dureesSprint = [10, 15, 25, 45, 60];

Future<void> choisirSprint(BuildContext context) async {
  final j = JournalEcriture.instance;
  if (j.sprintEnCours) {
    j.arreterSprint();
    return;
  }
  final minutes = await showDialog<int>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text("Sprint d'écriture"),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text('Écrivez sans vous arrêter : le minuteur tourne et compte vos mots.'),
        ),
        for (final m in dureesSprint)
          SimpleDialogOption(onPressed: () => Navigator.pop(c, m), child: Text('$m minutes')),
      ],
    ),
  );
  if (minutes != null) j.demarrerSprint(Duration(minutes: minutes));
}

/// Pastille du sprint en cours (ou bouton pour en lancer un) et mots du jour.
class IndicateurEcriture extends StatelessWidget {
  const IndicateurEcriture({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: JournalEcriture.instance,
        builder: (context, _) {
          final j = JournalEcriture.instance;
          final theme = Theme.of(context);
          final seance = j.objectifs.seance;
          final auj = j.aujourdhui.mots;
          if (j.sprintEnCours) {
            final r = j.resteSprint;
            final mm = r.inMinutes.toString().padLeft(2, '0');
            final ss = (r.inSeconds % 60).toString().padLeft(2, '0');
            return InputChip(
              avatar: const Icon(Icons.timer_outlined, size: 16),
              label: Text('$mm:$ss · ${j.motsSprint >= 0 ? '+' : ''}${j.motsSprint} mots'),
              visualDensity: VisualDensity.compact,
              backgroundColor: theme.colorScheme.tertiaryContainer,
              deleteIcon: const Icon(Icons.stop, size: 18),
              deleteButtonTooltipMessage: 'Arrêter le sprint',
              onDeleted: j.arreterSprint,
            );
          }
          return Row(mainAxisSize: MainAxisSize.min, children: [
            if (!compact)
              Tooltip(
                message: seance == null
                    ? "Mots écrits aujourd'hui (tous appareils)"
                    : "Mots écrits aujourd'hui · séance : ${j.motsSeance} sur $seance",
                child: Text(
                  seance == null ? "Aujourd'hui : ${auj >= 0 ? '+' : ''}$auj" : 'Séance : ${j.motsSeance} / $seance',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: seance != null && j.motsSeance >= seance ? theme.colorScheme.primary : null,
                    fontWeight: seance != null && j.motsSeance >= seance ? FontWeight.w600 : null,
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.timer_outlined, size: 18),
              tooltip: "Sprint d'écriture",
              visualDensity: VisualDensity.compact,
              onPressed: () => choisirSprint(context),
            ),
          ]);
        },
      );
}
