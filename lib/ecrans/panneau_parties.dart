import 'package:material_ui/material_ui.dart';

import '../reglages.dart';

/// Panneau de gauche en trois parties empilées (Manuscrit, Univers, fonctions), chacune avec
/// son ascenseur ; les poignées entre elles se glissent pour changer leur hauteur.
/// Les proportions sont retenues dans les réglages.
class PanneauParties extends StatefulWidget {
  const PanneauParties({super.key, required this.parties});

  /// Contenu de chaque partie (non défilant : la partie le fait défiler).
  final List<Widget> parties;

  @override
  State<PanneauParties> createState() => _PanneauPartiesState();
}

class _PanneauPartiesState extends State<PanneauParties> {
  static const _poignee = 9.0;
  static const _minimum = 48.0;
  late final List<double> _parts = _normaliser(Reglages.instance.panneauParts, widget.parties.length);
  late final List<ScrollController> _defilements = [for (final _ in widget.parties) ScrollController()];

  static List<double> _normaliser(List<double> parts, int n) {
    final p = parts.length == n ? [...parts] : List.filled(n, 1.0 / n);
    final total = p.fold<double>(0, (a, b) => a + b);
    return [for (final v in p) v / total];
  }

  @override
  void dispose() {
    for (final c in _defilements) {
      c.dispose();
    }
    super.dispose();
  }

  void _glisser(int i, double dy, double hauteur) {
    if (hauteur <= 0) return;
    final mini = _minimum / hauteur;
    var d = dy / hauteur;
    // La partie au-dessus grandit, celle du dessous rétrécit (sans passer sous le minimum).
    d = d.clamp(mini - _parts[i], _parts[i + 1] - mini);
    setState(() {
      _parts[i] += d;
      _parts[i + 1] -= d;
    });
  }

  Future<void> _retenir() => Reglages.instance.modifier((r) => r.panneauParts = [..._parts]);

  Widget _partie(int i) => Scrollbar(
        controller: _defilements[i],
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _defilements[i],
          // Place pour l'ascenseur, qui reste visible au bord droit.
          padding: const EdgeInsets.only(right: 6),
          child: widget.parties[i],
        ),
      );

  Widget _separateur(int i, double hauteur) {
    final couleur = Theme.of(context).colorScheme.outlineVariant;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => _glisser(i, d.delta.dy, hauteur),
        onVerticalDragEnd: (_) => _retenir(),
        child: Tooltip(
          message: 'Glisser pour changer la hauteur',
          waitDuration: const Duration(seconds: 1),
          child: SizedBox(
            height: _poignee,
            child: Center(
              child: Row(children: [
                Expanded(child: Divider(height: 1, color: couleur)),
                Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(2)),
                ),
                Expanded(child: Divider(height: 1, color: couleur)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = widget.parties.length;
        final hauteur = c.maxHeight - _poignee * (n - 1);
        return Column(children: [
          for (var i = 0; i < n; i++) ...[
            if (i > 0) _separateur(i - 1, hauteur),
            SizedBox(height: (hauteur * _parts[i]).clamp(0, double.infinity), child: _partie(i)),
          ],
        ]);
      });
}
