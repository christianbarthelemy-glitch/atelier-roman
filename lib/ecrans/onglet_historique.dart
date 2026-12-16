// Onglet « Historique » de l'écran Analyse : analyses conservées (datées), avec
// la progression de l'analyse du style d'une fois à l'autre, et suppression.
import 'package:material_ui/material_ui.dart';

import '../analyses.dart';
import '../src/rust/api/projet.dart';
import 'remarques.dart';

class OngletHistorique extends StatefulWidget {
  const OngletHistorique({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  @override
  State<OngletHistorique> createState() => OngletHistoriqueState();
}

class OngletHistoriqueState extends State<OngletHistorique> {
  List<Analyse>? _liste;
  Analyse? _ouverte;
  bool _audit = false;

  Historique get _historique => Historique(widget.projet.racine);

  @override
  void initState() {
    super.initState();
    recharger();
  }

  Future<void> recharger() async {
    final liste = await _historique.lister();
    final audit = await _historique.audit.exists();
    if (mounted) {
      setState(() {
        _liste = liste;
        _audit = audit;
        if (_ouverte != null && !liste.any((a) => a.fichier == _ouverte!.fichier)) _ouverte = null;
      });
    }
  }

  /// Analyse précédente du même genre et de la même portée (pour la progression).
  Analyse? _precedente(Analyse a) {
    final liste = _liste!;
    final i = liste.indexOf(a);
    for (final b in liste.skip(i + 1)) {
      if (b.genre == a.genre && b.titre == a.titre && b.portee == a.portee) return b;
    }
    return null;
  }

  Future<void> _supprimer(Analyse a) async {
    await _historique.oublier(a);
    await recharger();
  }

  Future<void> _toutSupprimer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer toutes les analyses ?'),
        content: Text(
          'Les ${_liste?.length ?? 0} analyses conservées de ce roman${_audit ? ', et l’audit de cohérence de l’assistant IA,' : ''} '
          'seront supprimées définitivement. Le texte du roman n’est pas touché.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tout supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await _historique.toutSupprimer();
    _ouverte = null;
    await recharger();
  }

  Widget _progression(BuildContext context, Analyse a) {
    final theme = Theme.of(context);
    if (a.resume.isEmpty) {
      final traitees = a.remarques.where((r) => r.traitee).length;
      return Text('${a.remarques.length} remarque${a.remarques.length > 1 ? 's' : ''}'
          '${traitees > 0 ? ', $traitees traitée${traitees > 1 ? 's' : ''}' : ''}');
    }
    final avant = _precedente(a);
    return Wrap(spacing: 12, runSpacing: 4, children: [
      for (final e in a.resume.entries)
        Builder(builder: (context) {
          final ancien = avant?.resume[e.key];
          final ecart = ancien == null ? null : e.value - ancien;
          return Text.rich(TextSpan(children: [
            TextSpan(text: '${e.key} ${e.value}'),
            if (ecart != null && ecart != 0)
              TextSpan(
                text: ' (${ecart > 0 ? '+' : '−'}${ecart.abs()})',
                style: TextStyle(color: ecart < 0 ? Colors.green.shade700 : theme.colorScheme.error),
              ),
          ]), style: theme.textTheme.bodySmall);
        }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final liste = _liste;
    if (liste == null) return const Center(child: CircularProgressIndicator());
    final ouverte = _ouverte;
    if (ouverte != null) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _ouverte = null),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Historique'),
          ),
        ),
        Text(ouverte.titre, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        VueAnalyse(
          key: ObjectKey(ouverte),
          analyse: ouverte,
          projet: widget.projet,
          onOuvrirScene: widget.onOuvrirScene,
          entete: ouverte.resume.isEmpty ? null : _progression(context, ouverte),
          onConservation: recharger,
        ),
      ]);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 40), children: [
      Row(children: [
        Expanded(
          child: Text(
            'Les analyses conservées, de la plus récente à la plus ancienne. Pour l’analyse du style, l’écart avec la '
            'précédente analyse de la même partie du roman montre la progression (en vert : moins de remarques).',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: liste.isEmpty && !_audit ? null : _toutSupprimer,
          icon: const Icon(Icons.delete_sweep_outlined),
          label: const Text('Supprimer toutes les analyses'),
        ),
      ]),
      const SizedBox(height: 12),
      if (liste.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text('Aucune analyse conservée.', style: theme.textTheme.bodyMedium),
        ),
      for (final a in liste)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(a.genre == 'style' ? Icons.spellcheck : Icons.auto_awesome_outlined),
            title: Text('${a.titre} · ${a.portee}'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${dateLisible(a.date)}${a.modele == null ? '' : ' · ${a.modele}'}'),
              const SizedBox(height: 2),
              _progression(context, a),
            ]),
            isThreeLine: true,
            onTap: () => setState(() => _ouverte = a),
            trailing: IconButton(tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline), onPressed: () => _supprimer(a)),
          ),
        ),
    ]);
  }
}
