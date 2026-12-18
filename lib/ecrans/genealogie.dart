// Dessin de l'arbre généalogique (onglet de l'écran Relations).
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../genealogie.dart';
import '../src/rust/api/idees.dart' show RelationInfo;
import 'chronologie.dart' show AnnuaireFiches;

const _largeur = 150.0;
const _hauteur = 46.0;
const _ecartX = 28.0;
const _ecartY = 70.0;

class ArbreGenealogique extends StatelessWidget {
  const ArbreGenealogique({super.key, required this.relations, required this.annuaire, required this.onOuvrir});
  final List<RelationInfo> relations;
  final AnnuaireFiches annuaire;
  final void Function(String chemin) onOuvrir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = Famille();
    for (final r in relations) {
      f.ajouter(r.de, r.vers, r.nature);
    }
    if (f.personnes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            "Aucune relation de famille pour l'instant.\n\nL'arbre se construit avec les relations « parent de », "
            "« père de », « mère de », « enfant de » (et « fils de », « fille de ») pour la filiation, "
            "et « conjoint de » (ou « époux de », « mari de »…) pour les couples.",
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final rangees = f.rangees(annuaire.nom);
    final larg = rangees.fold<int>(0, (m, r) => math.max(m, r.length));
    final positions = <String, Offset>{};
    for (final (y, r) in rangees.indexed) {
      // Chaque rangée est centrée sous la plus large.
      final decalage = (larg - r.length) * (_largeur + _ecartX) / 2;
      for (final (x, p) in r.indexed) {
        positions[p] = Offset(decalage + x * (_largeur + _ecartX), y * (_hauteur + _ecartY));
      }
    }
    final taille = Size(larg * (_largeur + _ecartX), rangees.length * (_hauteur + _ecartY));
    return InteractiveViewer(
      constrained: false,
      boundaryMargin: const EdgeInsets.all(200),
      minScale: 0.3,
      maxScale: 2.5,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: SizedBox(
          width: taille.width,
          height: taille.height,
          child: Stack(children: [
            Positioned.fill(
              child: CustomPaint(painter: _Traits(famille: f, positions: positions, couleur: theme.colorScheme.outline)),
            ),
            for (final MapEntry(key: p, value: o) in positions.entries)
              Positioned(
                left: o.dx,
                top: o.dy,
                width: _largeur,
                height: _hauteur,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () => onOuvrir(p),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(annuaire.nom(p),
                            textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Traits extends CustomPainter {
  _Traits({required this.famille, required this.positions, required this.couleur});
  final Famille famille;
  final Map<String, Offset> positions;
  final Color couleur;

  @override
  void paint(Canvas canvas, Size size) {
    final trait = Paint()
      ..color = couleur
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    Offset milieuDroit(String p) => positions[p]! + const Offset(_largeur, _hauteur / 2);
    Offset milieuGauche(String p) => positions[p]! + const Offset(0, _hauteur / 2);
    // Couples : un double trait entre les deux.
    for (final (a, b) in famille.couples) {
      if (!positions.containsKey(a) || !positions.containsKey(b)) continue;
      final (g, d) = positions[a]!.dx <= positions[b]!.dx ? (a, b) : (b, a);
      final p1 = milieuDroit(g);
      final p2 = milieuGauche(d);
      canvas.drawLine(p1 + const Offset(0, -3), p2 + const Offset(0, -3), trait);
      canvas.drawLine(p1 + const Offset(0, 3), p2 + const Offset(0, 3), trait);
    }
    // Filiation : du milieu des parents vers le haut de l'enfant, en équerre.
    for (final MapEntry(key: enfant, value: ps) in famille.parents.entries) {
      final connus = ps.where(positions.containsKey).toList();
      if (connus.isEmpty || !positions.containsKey(enfant)) continue;
      final xs = connus.map((p) => positions[p]!.dx + _largeur / 2).toList();
      final depart = Offset(xs.reduce((a, b) => a + b) / xs.length, positions[connus.first]!.dy + _hauteur);
      final arrivee = positions[enfant]! + const Offset(_largeur / 2, 0);
      final milieuY = arrivee.dy - _ecartY / 2;
      canvas.drawPath(
        Path()
          ..moveTo(depart.dx, depart.dy)
          ..lineTo(depart.dx, milieuY)
          ..lineTo(arrivee.dx, milieuY)
          ..lineTo(arrivee.dx, arrivee.dy),
        trait,
      );
    }
  }

  @override
  bool shouldRepaint(_Traits old) => old.positions != positions || old.couleur != couleur;
}
