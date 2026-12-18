// Objectifs et statistiques d'écriture : objectif du roman et échéance, mots par
// jour nécessaires, séance, calendrier des jours écrits, série, statut des scènes.
import 'package:material_ui/material_ui.dart';

import '../journal.dart';
import '../scenes.dart';
import '../src/rust/api/projet.dart';
import 'fiche_scene.dart' show PastilleStatut;

class EcranObjectifs extends StatefulWidget {
  const EcranObjectifs({super.key, required this.projet});
  final ProjetInfo projet;

  @override
  State<EcranObjectifs> createState() => _EcranObjectifsState();
}

class _EcranObjectifsState extends State<EcranObjectifs> {
  final _j = JournalEcriture.instance;

  @override
  void initState() {
    super.initState();
    _j.addListener(_maj);
    _j.relire();
  }

  @override
  void dispose() {
    _j.removeListener(_maj);
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  int get _total => widget.projet.chapitres.expand((c) => c.scenes).fold(0, (n, s) => n + s.mots);

  Future<void> _modifierObjectifs() async {
    final o = _j.objectifs;
    final mots = TextEditingController(text: o.mots?.toString() ?? '');
    final seance = TextEditingController(text: o.seance?.toString() ?? '');
    DateTime? echeance = o.echeance;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, maj) => AlertDialog(
          title: const Text("Objectifs d'écriture"),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: mots,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Longueur visée du roman (mots)', hintText: '120000', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Échéance', border: OutlineInputBorder()),
                child: Row(children: [
                  Expanded(child: Text(echeance == null ? '—' : MaterialLocalizations.of(c).formatFullDate(echeance!))),
                  IconButton(
                    icon: const Icon(Icons.calendar_month_outlined),
                    tooltip: 'Choisir la date',
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: c,
                        initialDate: echeance ?? DateTime.now().add(const Duration(days: 90)),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) maj(() => echeance = d);
                    },
                  ),
                  if (echeance != null) IconButton(icon: const Icon(Icons.clear), tooltip: 'Sans échéance', onPressed: () => maj(() => echeance = null)),
                ]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: seance,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Objectif de chaque séance (mots)',
                  hintText: '1000',
                  helperText: "Une séance commence à l'ouverture du roman.",
                  border: OutlineInputBorder(),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    int? nombre(String t) {
      final n = int.tryParse(t.replaceAll(RegExp(r'[\s  .]'), ''));
      return n == null || n <= 0 ? null : n;
    }

    await _j.enregistrerObjectifs(Objectifs(mots: nombre(mots.text), echeance: echeance, seance: nombre(seance.text)));
  }

  String _n(int n) {
    final s = n.abs().toString();
    final b = StringBuffer(n < 0 ? '−' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('\u202F');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = _j.objectifs;
    final total = _total;
    final jours = _j.jours;
    final auj = _j.aujourdhui;
    final parJour = motsParJour(total: total, objectifs: o);
    final serie = serieDeJours(jours);
    final semaine = [for (var i = 0; i < 7; i++) jours[cleJour(DateTime.now().subtract(Duration(days: i)))]?.mots ?? 0]
        .fold(0, (a, b) => a + b);
    Widget carte(String titre, List<Widget> enfants, {Widget? action}) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: Text(titre, style: theme.textTheme.titleMedium)), ?action]),
              const SizedBox(height: 8),
              ...enfants,
            ]),
          ),
        );
    Widget chiffre(String valeur, String legende) => Padding(
          padding: const EdgeInsets.only(right: 28, bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(valeur, style: theme.textTheme.headlineSmall),
            Text(legende, style: theme.textTheme.bodySmall),
          ]),
        );

    final scenes = widget.projet.chapitres.expand((c) => c.scenes).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text("Objectifs et statistiques", style: theme.textTheme.headlineSmall),
      const SizedBox(height: 4),
      Text("Les mots comptés sont ceux écrits ou effacés dans l'éditeur, sur tous vos appareils synchronisés.",
          style: theme.textTheme.bodySmall),
      const SizedBox(height: 12),
      carte(
        'Le roman',
        [
          if (o.mots != null) ...[
            LinearProgressIndicator(value: (total / o.mots!).clamp(0, 1).toDouble(), minHeight: 10, borderRadius: BorderRadius.circular(5)),
            const SizedBox(height: 8),
          ],
          Wrap(children: [
            chiffre(_n(total), o.mots == null ? 'mots' : 'mots sur ${_n(o.mots!)} (${(100 * total / o.mots!).floor()} %)'),
            if (o.mots != null) chiffre(_n((o.mots! - total).clamp(0, 1 << 31)), 'mots restants'),
            if (o.echeance != null)
              chiffre(
                MaterialLocalizations.of(context).formatShortDate(o.echeance!),
                () {
                  final j = DateTime(o.echeance!.year, o.echeance!.month, o.echeance!.day)
                          .difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day))
                          .inDays +
                      1;
                  return j > 0 ? 'échéance, dans $j jour${j > 1 ? 's' : ''}' : 'échéance passée';
                }(),
              ),
            if (parJour != null) chiffre(_n(parJour), parJour == 0 ? 'objectif atteint !' : 'mots par jour pour tenir'),
          ]),
          if (o.mots == null) Text("Fixez une longueur visée et une échéance : Graphiarium calcule les mots à écrire chaque jour.", style: theme.textTheme.bodySmall),
        ],
        action: TextButton.icon(onPressed: _modifierObjectifs, icon: const Icon(Icons.flag_outlined), label: const Text('Objectifs…')),
      ),
      carte("Aujourd'hui", [
        if (parJour != null && parJour > 0) ...[
          LinearProgressIndicator(value: (auj.mots / parJour).clamp(0, 1).toDouble(), minHeight: 8, borderRadius: BorderRadius.circular(4)),
          const SizedBox(height: 8),
        ],
        Wrap(children: [
          chiffre('${auj.mots >= 0 ? '+' : ''}${_n(auj.mots)}', parJour != null && parJour > 0 ? 'mots sur ${_n(parJour)}' : 'mots écrits'),
          chiffre(dureeLisible(auj.secondes), "temps d'écriture"),
          chiffre('${_j.motsSeance >= 0 ? '+' : ''}${_n(_j.motsSeance)}', o.seance == null ? 'cette séance' : 'cette séance, sur ${_n(o.seance!)}'),
          chiffre('$serie', serie > 1 ? "jours d'affilée" : "jour d'affilée"),
          chiffre(_n(semaine), '7 derniers jours'),
        ]),
      ]),
      carte('Calendrier', [
        _Calendrier(jours: jours, objectif: parJour),
        const SizedBox(height: 6),
        Text('Chaque case est un jour ; plus elle est foncée, plus vous avez écrit. Survolez ou touchez une case pour le détail.',
            style: theme.textTheme.bodySmall),
      ]),
      carte('Avancement des scènes', [
        for (final st in StatutScene.values)
          () {
            final l = scenes.where((s) => StatutScene.depuis(s.statut, mots: s.mots) == st).toList();
            final mots = l.fold(0, (n, s) => n + s.mots);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                PastilleStatut(st, taille: 12),
                const SizedBox(width: 10),
                SizedBox(width: 110, child: Text(st.libelle)),
                Expanded(
                  child: LinearProgressIndicator(
                    value: scenes.isEmpty ? 0 : l.length / scenes.length,
                    color: st.couleur,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(width: 180, child: Text('${l.length} sur ${scenes.length} · ${_n(mots)} mots', style: theme.textTheme.bodySmall)),
              ]),
            );
          }(),
        const SizedBox(height: 4),
        Text('Le statut se choisit au-dessus du texte de chaque scène.', style: theme.textTheme.bodySmall),
      ]),
    ]);
  }
}

/// 18 semaines, du lundi au dimanche, la plus récente à droite.
class _Calendrier extends StatelessWidget {
  const _Calendrier({required this.jours, this.objectif});
  final Map<String, Jour> jours;
  final int? objectif;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auj = DateTime.now();
    final aujJ = DateTime(auj.year, auj.month, auj.day);
    final lundi = aujJ.subtract(Duration(days: aujJ.weekday - 1));
    const semaines = 18;
    final debut = DateTime(lundi.year, lundi.month, lundi.day - 7 * (semaines - 1));
    final max = [for (final j in jours.values) j.mots, objectif ?? 0, 1].reduce((a, b) => a > b ? a : b);
    final loc = MaterialLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          for (final l in ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
            SizedBox(height: 18, width: 16, child: Text(l, style: theme.textTheme.labelSmall)),
        ]),
        for (var s = 0; s < semaines; s++)
          Column(children: [
            for (var d = 0; d < 7; d++)
              () {
                final jour = DateTime(debut.year, debut.month, debut.day + 7 * s + d);
                if (jour.isAfter(aujJ)) return const SizedBox(width: 18, height: 18);
                final m = jours[cleJour(jour)]?.mots ?? 0;
                final sec = jours[cleJour(jour)]?.secondes ?? 0;
                final intensite = m <= 0 ? 0.0 : 0.2 + 0.8 * (m / max).clamp(0, 1);
                return Tooltip(
                  message: '${loc.formatFullDate(jour)} : ${m >= 0 ? '+' : ''}$m mots${sec > 0 ? ', ${dureeLisible(sec)}' : ''}',
                  child: Container(
                    width: 15,
                    height: 15,
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      color: m <= 0
                          ? theme.colorScheme.surfaceContainerHighest
                          : Color.lerp(theme.colorScheme.primaryContainer, theme.colorScheme.primary, intensite),
                      borderRadius: BorderRadius.circular(3),
                      border: jour == aujJ ? Border.all(color: theme.colorScheme.outline) : null,
                    ),
                  ),
                );
              }(),
          ]),
      ]),
    );
  }
}
