// Icône de l'assistant IA : les lettres « IA » dans un cercle, dessinées comme une
// icône (même taille et même couleur que les icônes voisines).
import 'package:material_ui/material_ui.dart';

class IconeIa extends StatelessWidget {
  const IconeIa({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final taille = size ?? theme.size ?? 24;
    final couleur = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: taille,
      height: taille,
      child: Center(
        child: Container(
          width: taille * 0.86,
          height: taille * 0.86,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: couleur, width: taille / 14)),
          alignment: Alignment.center,
          child: Text(
            'IA',
            style: TextStyle(
              color: couleur,
              fontSize: taille * 0.36,
              fontWeight: FontWeight.w700,
              height: 1,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}
