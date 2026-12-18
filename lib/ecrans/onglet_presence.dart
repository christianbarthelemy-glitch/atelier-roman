// Onglet « Personnages » de l'analyse : carte de chaleur fiche × chapitre, absences
// prolongées, répartition des points de vue.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../presence.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'recherche_manuscrit.dart' show texteDeScene;

class OngletPresence extends StatefulWidget {
  const OngletPresence({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  @override
  State<OngletPresence> createState() => _OngletPresenceState();
}

class _Analyse {
  /// Texte normalisé de chaque chapitre.
  final textes = <String>[];

  /// Point de vue (chemin de fiche) → (scènes, mots).
  final pov = <String, (int, int)>{};
  int scenesSansPov = 0;
}

class _OngletPresenceState extends State<OngletPresence> {
  late final Future<_Analyse> _analyse = _lire();
  late String? _type = widget.projet.typesFiches.any((t) => t.id == 'personnages')
      ? 'personnages'
      : widget.projet.typesFiches.firstOrNull?.id;

  Future<_Analyse> _lire() async {
    final a = _Analyse();
    for (final c in widget.projet.chapitres) {
      final b = StringBuffer();
      for (final s in c.scenes) {
        try {
          final doc = await lireDocument(racine: widget.projet.racine, chemin: s.chemin);
          b
            ..write(texteDeScene(doc.corps))
            ..write(' ');
          final meta = jsonDecode(doc.metaJson);
          final pov = meta is Map ? meta['pov'] : null;
          if (pov is String && pov.isNotEmpty) {
            final (n, m) = a.pov[pov] ?? (0, 0);
            a.pov[pov] = (n + 1, m + s.mots);
          } else {
            a.scenesSansPov++;
          }
        } catch (_) {}
      }
      a.textes.add(normaliserPourPresence(b.toString()));
    }
    return a;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Analyse>(
      future: _analyse,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        return _contenu(context, snap.data!);
      },
    );
  }

  Widget _contenu(BuildContext context, _Analyse a) {
    final theme = Theme.of(context);
    final type = widget.projet.typesFiches.where((t) => t.id == _type).firstOrNull;
    final fiches = type?.fiches ?? const <FicheInfo>[];
    final comptes = {for (final f in fiches) f.chemin: [for (final t in a.textes) mentions(f.nom, t)]};
    final presents = fiches.where((f) => comptes[f.chemin]!.any((n) => n > 0)).toList()
      ..sort((x, y) => comptes[y.chemin]!.fold<int>(0, (s, n) => s + n).compareTo(comptes[x.chemin]!.fold<int>(0, (s, n) => s + n)));
    final absents = fiches.where((f) => !presents.contains(f)).toList();
    final n = a.textes.length;
    final seuil = n < 10 ? 3 : (n / 5).ceil();
    final alertes = <(FicheInfo, int, int)>[];
    for (final f in presents) {
      final r = plusLongueAbsence(comptes[f.chemin]!);
      if (r != null && r.$2 >= seuil) alertes.add((f, r.$1, r.$2));
    }
    alertes.sort((x, y) => y.$3.compareTo(x.$3));
    final maxi = presents.isEmpty ? 1 : presents.expand((f) => comptes[f.chemin]!).reduce((x, y) => x > y ? x : y);
    final noms = {for (final f in widget.projet.typesFiches.expand((t) => t.fiches)) f.chemin: f.nom};

    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(
          child: Text(
            'Nombre de fois où chaque fiche est nommée, chapitre par chapitre (nom entier, ou l\'un de ses mots).',
            style: theme.textTheme.bodySmall,
          ),
        ),
        const SizedBox(width: 12),
        DropdownButton<String>(
          value: _type,
          items: [
            for (final t in widget.projet.typesFiches)
              DropdownMenuItem(value: t.id, child: Text(Modele.depuisJson(t.modeleJson).titre)),
          ],
          onChanged: (v) => setState(() => _type = v),
        ),
      ]),
      const SizedBox(height: 12),
      if (presents.isEmpty)
        const Text('Aucune de ces fiches n\'est nommée dans le manuscrit.')
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const SizedBox(width: 160),
              for (var i = 0; i < n; i++)
                SizedBox(
                  width: 30,
                  child: Tooltip(
                    message: enteteChapitre(i + 1, widget.projet.chapitres[i].titre, Reglages.instance.titresChapitre),
                    child: Text('${i + 1}', textAlign: TextAlign.center, style: theme.textTheme.labelSmall),
                  ),
                ),
            ]),
            for (final f in presents)
              Row(children: [
                SizedBox(width: 160, child: Text(f.nom, overflow: TextOverflow.ellipsis)),
                for (var i = 0; i < n; i++) _case(theme, comptes[f.chemin]![i], maxi, i),
              ]),
          ]),
        ),
      if (alertes.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('Absences prolongées ($seuil chapitres ou plus)', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        for (final (f, debut, nb) in alertes)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.warning_amber_outlined, color: theme.colorScheme.tertiary),
            title: Text(debut + nb >= n
                ? '${f.nom} n\'apparaît plus depuis $nb chapitres (depuis le chapitre ${debut + 1}).'
                : '${f.nom} est absent·e $nb chapitres de suite (chapitres ${debut + 1} à ${debut + nb}).'),
          ),
      ],
      if (absents.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Jamais nommées : ${absents.map((f) => f.nom).join(', ')}.', style: theme.textTheme.bodySmall),
      ],
      const SizedBox(height: 24),
      Text('Points de vue', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      if (a.pov.isEmpty)
        Text('Aucune scène n\'a de point de vue : il se choisit dans la fiche de scène, au-dessus du texte.',
            style: theme.textTheme.bodySmall)
      else ...[
        for (final e in (a.pov.entries.toList()..sort((x, y) => y.value.$2.compareTo(x.value.$2))))
          _barrePov(theme, noms[e.key] ?? e.key, e.value.$1, e.value.$2, a.pov.values.fold<int>(0, (s, v) => s + v.$2)),
        if (a.scenesSansPov > 0)
          Text('${a.scenesSansPov} scène${a.scenesSansPov > 1 ? 's' : ''} sans point de vue.', style: theme.textTheme.bodySmall),
      ],
    ]);
  }

  Widget _case(ThemeData theme, int valeur, int maxi, int chapitre) {
    final c = theme.colorScheme.primary;
    final intensite = valeur == 0 ? 0.0 : 0.15 + 0.85 * valeur / maxi;
    final chap = widget.projet.chapitres[chapitre];
    return Tooltip(
      message: '$valeur mention${valeur > 1 ? 's' : ''} · ${chap.titre}',
      child: InkWell(
        onTap: chap.scenes.isEmpty ? null : () => widget.onOuvrirScene(chap.scenes.first.chemin),
        child: Container(
          width: 28,
          height: 22,
          margin: const EdgeInsets.all(1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: valeur == 0 ? theme.colorScheme.surfaceContainerHighest : c.withValues(alpha: intensite),
            borderRadius: BorderRadius.circular(3),
          ),
          child: valeur == 0
              ? null
              : Text('$valeur',
                  style: theme.textTheme.labelSmall?.copyWith(
                      color: intensite > .55 ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface)),
        ),
      ),
    );
  }

  Widget _barrePov(ThemeData theme, String nom, int scenes, int mots, int total) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 160, child: Text(nom, overflow: TextOverflow.ellipsis)),
          Expanded(
            child: LinearProgressIndicator(value: total == 0 ? 0 : mots / total, minHeight: 10, borderRadius: BorderRadius.circular(5)),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 170,
            child: Text('$scenes scène${scenes > 1 ? 's' : ''} · ${total == 0 ? 0 : (100 * mots / total).round()} % des mots',
                style: theme.textTheme.bodySmall),
          ),
        ]),
      );
}
