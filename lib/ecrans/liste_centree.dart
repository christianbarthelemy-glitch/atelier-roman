// Listes dont le contenu est centré avec une largeur maximale, mais qui défilent sur
// toute la largeur disponible : l'ascenseur est au bord droit de l'écran (ou du volet
// de droite), et non au bord du contenu.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Marges [base] augmentées pour centrer un contenu de largeur [largeurMax]
/// (marges comprises) dans une largeur disponible [largeur].
EdgeInsets margesCentrees(double largeur, double largeurMax, EdgeInsets base) {
  final extra = math.max(0.0, (largeur - largeurMax) / 2);
  return base.copyWith(left: base.left + extra, right: base.right + extra);
}

/// [ListView] pleine largeur dont le contenu est centré, au plus [largeurMax] de large.
class ListeCentree extends StatelessWidget {
  const ListeCentree({super.key, required this.largeurMax, required this.padding, required this.children});
  final double largeurMax;
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => ListView(padding: margesCentrees(c.maxWidth, largeurMax, padding), children: children),
      );
}
