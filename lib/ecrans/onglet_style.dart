// Onglet « Style » de l'écran Analyse : répétitions, tics de langage, débuts de
// phrases, verbes faibles, phrases très longues et dialogues sans incise, sans IA.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../analyse_style.dart';
import '../analyses.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'remarques.dart';

RapportStyle _analyserEnFond((List<SceneAAnalyser>, ParametresStyle) e) => analyserStyle(e.$1, e.$2);

/// Dernière analyse du style de chaque roman (gardée pendant la session).
final _derniere = <String, (Analyse, RapportStyle)>{};

class OngletStyle extends StatefulWidget {
  const OngletStyle({super.key, required this.projet, required this.onOuvrirScene, required this.onConservee});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;
  final VoidCallback onConservee;

  @override
  State<OngletStyle> createState() => _OngletStyleState();
}

class _OngletStyleState extends State<OngletStyle> {
  /// Chapitre analysé (null : tout le roman).
  int? _chapitre;
  bool _enCours = false;
  String? _erreur;
  bool _reglagesOuverts = false;
  final _nouveauTic = TextEditingController();

  @override
  void initState() {
    super.initState();
    AnalyseActive.instance.addListener(_maj);
    Reglages.instance.addListener(_maj);
  }

  @override
  void dispose() {
    AnalyseActive.instance.removeListener(_maj);
    Reglages.instance.removeListener(_maj);
    _nouveauTic.dispose();
    super.dispose();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  Future<void> _analyser() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final scenes = await scenesAAnalyser(widget.projet, chapitre: _chapitre);
      final p = parametresStyle();
      final rapport = await compute(_analyserEnFond, (scenes, p));
      final analyse = Analyse(
        genre: 'style',
        titre: 'Style',
        portee: _chapitre == null ? 'Tout le roman' : intituleChapitre(widget.projet, _chapitre!),
        date: DateTime.now(),
        resume: rapport.resume,
        remarques: [for (final c in rapport.constats) Remarque.depuisConstat(c)],
      );
      if (Reglages.instance.conserverAnalyses) {
        await Historique(widget.projet.racine).conserver(analyse);
        widget.onConservee();
      }
      _derniere[widget.projet.racine] = (analyse, rapport);
      AnalyseActive.instance.active = true;
    } catch (e) {
      _erreur = '$e';
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Widget _tuile(BuildContext context, String titre, String valeur, {String? detail, bool alerte = false}) {
    final theme = Theme.of(context);
    return Container(
      width: 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titre, style: theme.textTheme.labelMedium),
        const SizedBox(height: 4),
        Text(valeur,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: alerte ? theme.colorScheme.error : null)),
        if (detail != null) Text(detail, style: theme.textTheme.bodySmall),
      ]),
    );
  }

  Widget _reglages(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    Widget curseur(String libelle, int valeur, int min, int max, int pas, void Function(Reglages, int) f) => Row(children: [
          SizedBox(width: 340, child: Text(libelle)),
          Expanded(
            child: Slider(
              value: valeur.clamp(min, max).toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min) ~/ pas,
              label: '$valeur',
              onChanged: (v) => r.modifier((x) => f(x, v.round())),
            ),
          ),
        ]);
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        initiallyExpanded: _reglagesOuverts,
        onExpansionChanged: (v) => _reglagesOuverts = v,
        leading: const Icon(Icons.tune),
        title: const Text('Réglages de l’analyse et liste de tics'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          curseur('Répétition : même mot à moins de ${r.distanceRepetitions} mots', r.distanceRepetitions, 10, 200, 10,
              (x, v) => x.distanceRepetitions = v),
          curseur('Phrase très longue : ${r.phraseLongue} mots ou plus', r.phraseLongue, 20, 80, 5, (x, v) => x.phraseLongue = v),
          curseur('Dialogue sans incise : ${r.repliquesSansIncise} répliques de suite', r.repliquesSansIncise, 3, 15, 1,
              (x, v) => x.repliquesSansIncise = v),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: Text('Ma liste de tics', style: theme.textTheme.titleSmall)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Mots ou expressions que vous voulez surveiller : ils sont comptés dans l’analyse et soulignés dans le texte.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in r.ticsPerso)
              InputChip(
                label: Text(t),
                onDeleted: () => r.modifier((x) => x.ticsPerso = [...x.ticsPerso]..remove(t)),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _nouveauTic,
                decoration: const InputDecoration(labelText: 'Ajouter un mot ou une expression', isDense: true),
                onSubmitted: (_) => _ajouterTic(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(onPressed: _ajouterTic, child: const Text('Ajouter')),
          ]),
        ],
      ),
    );
  }

  void _ajouterTic() {
    final t = _nouveauTic.text.trim();
    if (t.isEmpty) return;
    _nouveauTic.clear();
    if (Reglages.instance.ticsPerso.any((x) => x.toLowerCase() == t.toLowerCase())) return;
    Reglages.instance.modifier((x) => x.ticsPerso = [...x.ticsPerso, t]);
  }

  Widget _resultats(BuildContext context, Analyse analyse, RapportStyle r) {
    final theme = Theme.of(context);
    final mots = math.max(1, r.mots);
    final pctSansIncise = r.repliques == 0 ? 0 : (100 * r.repliquesSansIncise / r.repliques).round();
    final faibles1000 = r.verbesFaibles * 1000 / mots;
    final starters = (r.premiersMots.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).toList();
    final totalPhrases = r.premiersMots.values.fold(0, (a, b) => a + b);
    final repetes = (r.motsRepetes.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(15).toList();
    final tics = r.ticsClasses.take(15).toList();

    Widget titre(String t, [String? aide]) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: theme.textTheme.titleMedium),
            if (aide != null) Text(aide, style: theme.textTheme.bodySmall),
          ]),
        );

    final entete = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        _tuile(context, 'Mots analysés', '${r.mots}'),
        _tuile(context, 'Répétitions proches', '${r.repetitions.length}',
            detail: '${(r.repetitions.length * 1000 / mots).toStringAsFixed(1)} pour 1 000 mots'),
        _tuile(context, 'Tics en excès', '${r.ticsExcessifs.length}', alerte: r.ticsExcessifs.isNotEmpty),
        _tuile(context, 'Verbes ternes', faibles1000.toStringAsFixed(0), detail: 'pour 1 000 mots (hors dialogues)', alerte: faibles1000 > 35),
        _tuile(context, 'Phrases très longues', '${r.longues.length}', detail: 'sur ${r.phrases} phrases'),
        _tuile(context, 'Répliques sans incise', '$pctSansIncise %', detail: r.incises.length > 1 ? '${r.incises.length} longues séries' : '${r.incises.length} longue série'),
      ]),
      if (tics.isNotEmpty) ...[
        titre('Tics de langage', 'Fréquence pour 10 000 mots, comparée à une fréquence habituelle. En rouge : au-dessus.'),
        for (final t in tics)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              SizedBox(
                width: 230,
                child: Text(t.tic.perso ? '${t.tic.libelle} (ma liste)' : t.tic.libelle,
                    style: TextStyle(color: t.excessif(mots) ? theme.colorScheme.error : null), overflow: TextOverflow.ellipsis),
              ),
              SizedBox(width: 50, child: Text('${t.nombre}', textAlign: TextAlign.right)),
              const SizedBox(width: 12),
              Expanded(
                child: LinearProgressIndicator(
                  value: t.tic.habituel == 0 ? 1 : math.min(1, t.rapport(mots) / 3),
                  color: t.excessif(mots) ? theme.colorScheme.error : theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.surfaceContainerHigh,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 250,
                child: Text(
                  t.tic.perso
                      ? '${t.frequence(mots).toStringAsFixed(1)} / 10 000'
                      : '${t.frequence(mots).toStringAsFixed(1)} / 10 000 (habituel ≤ ${t.tic.habituel.toStringAsFixed(0)})',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ]),
          ),
      ],
      if (repetes.isNotEmpty) ...[
        titre('Mots les plus souvent répétés de près'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in repetes) Chip(label: Text('${e.key} · ${e.value}'), visualDensity: VisualDensity.compact),
        ]),
      ],
      if (r.expressionsRepetees.isNotEmpty) ...[
        titre('Expressions qui reviennent', 'Groupes de trois mots employés trois fois ou plus.'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in r.expressionsRepetees) Chip(label: Text('« ${e.key} » · ${e.value}'), visualDensity: VisualDensity.compact),
        ]),
      ],
      if (starters.isNotEmpty && totalPhrases > 0) ...[
        titre('Premiers mots des phrases', 'Hors dialogues. Au-delà de 20 %, les débuts de phrases deviennent monotones.'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in starters)
            Chip(
              label: Text('${e.key} · ${(100 * e.value / totalPhrases).round()} %'),
              visualDensity: VisualDensity.compact,
              backgroundColor: e.value / totalPhrases > 0.2 ? theme.colorScheme.errorContainer : null,
            ),
        ]),
      ],
      titre('Passages relevés', 'Cochez une remarque traitée ; la cible ouvre le passage dans la scène.'),
    ]);
    return VueAnalyse(
      key: ObjectKey(analyse),
      analyse: analyse,
      projet: widget.projet,
      onOuvrirScene: widget.onOuvrirScene,
      entete: entete,
      onConservation: widget.onConservee,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final derniere = _derniere[widget.projet.racine];
    final chapitres = widget.projet.chapitres;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Text(
          'Répétitions, tics de langage, débuts de phrases répétitifs, verbes ternes, phrases très longues et dialogues '
          'sans incise. Calculé sans intelligence artificielle, instantanément.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 320,
            child: DropdownButtonFormField<int?>(
              initialValue: _chapitre,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Analyser', isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tout le roman')),
                for (var i = 0; i < chapitres.length; i++)
                  DropdownMenuItem(value: i, child: Text(intituleChapitre(widget.projet, i), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _chapitre = v),
            ),
          ),
          FilledButton.icon(
            onPressed: _enCours ? null : _analyser,
            icon: _enCours
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.manage_search),
            label: const Text('Analyser le style'),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Checkbox(
              value: Reglages.instance.conserverAnalyses,
              onChanged: (v) => Reglages.instance.modifier((r) => r.conserverAnalyses = v ?? true),
            ),
            const Text('Conserver l’analyse (datée)'),
          ]),
        ]),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: AnalyseActive.instance.active,
          onChanged: (v) => AnalyseActive.instance.active = v,
          title: const Text('Surligner dans le texte'),
          subtitle: const Text('Tant que c’est activé, l’éditeur surligne les répétitions proches (en violet) et souligne '
              'les mots de votre liste de tics (en orange).'),
        ),
        const SizedBox(height: 8),
        _reglages(context),
        if (_erreur != null)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error))),
        const SizedBox(height: 16),
        if (derniere != null) _resultats(context, derniere.$1, derniere.$2),
      ],
    );
  }
}
