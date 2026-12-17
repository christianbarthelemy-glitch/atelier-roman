// Les cinq réglages de rédaction de l'assistant (style, ton, format, longueur,
// imiter mon style) : dans Réglages → Assistant IA (valeurs par défaut) et
// dans chaque demande de reformulation, de développement ou de description.
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';

class ReglagesRedactionIa extends StatelessWidget {
  const ReglagesRedactionIa({super.key, required this.options, required this.onChanged, this.compact = false});
  final OptionsIa options;
  final ValueChanged<OptionsIa> onChanged;

  /// Deux colonnes de listes (fenêtre de demande) au lieu d'une liste sous l'autre.
  final bool compact;

  void _changer(void Function(OptionsIa o) f) {
    final o = options.copie();
    f(o);
    onChanged(o);
  }

  @override
  Widget build(BuildContext context) {
    final listes = [
      _Liste('Style', options.style, stylesIa, (v) => _changer((o) => o.style = v)),
      _Liste('Ton', options.ton, tonsIa, (v) => _changer((o) => o.ton = v)),
      _Liste('Format', options.format, formatsIa, (v) => _changer((o) => o.format = v)),
      _Liste('Longueur', options.longueur, longueursIa, (v) => _changer((o) => o.longueur = v)),
    ];
    final imiter = SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Imiter mon style'),
      subtitle: const Text("Des extraits de votre manuscrit sont donnés en exemple à l'IA (cela prend de la mémoire de lecture)."),
      value: options.imiter,
      onChanged: (v) => _changer((o) => o.imiter = v),
    );
    if (!compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in listes) ...[l, const SizedBox(height: 10)],
        imiter,
      ]);
    }
    return LayoutBuilder(builder: (context, c) {
      final large = c.maxWidth >= 520;
      final largeur = large ? (c.maxWidth - 12) / 2 : c.maxWidth;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 10, children: [for (final l in listes) SizedBox(width: largeur, child: l)]),
        imiter,
      ]);
    });
  }
}

class _Liste extends StatelessWidget {
  const _Liste(this.libelle, this.valeur, this.options, this.onChanged);
  final String libelle;
  final String valeur;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        key: ValueKey('$libelle$valeur'),
        initialValue: options.containsKey(valeur) ? valeur : options.keys.first,
        isExpanded: true,
        decoration: InputDecoration(labelText: libelle, border: const OutlineInputBorder(), isDense: true),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}
