import 'package:material_ui/material_ui.dart';

/// Petite fenêtre de saisie d'un texte (titre, nom…). Renvoie null si annulée.
Future<String?> demanderTexte(BuildContext context,
    {required String titre, required String libelle, String valeur = ''}) {
  final controleur = TextEditingController(text: valeur);
  return showDialog<String>(
    context: context,
    builder: (context) {
      void valider() {
        final t = controleur.text.trim();
        Navigator.of(context).pop(t.isEmpty ? null : t);
      }

      return AlertDialog(
        title: Text(titre),
        content: TextField(
          controller: controleur,
          autofocus: true,
          decoration: InputDecoration(labelText: libelle),
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => valider(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          FilledButton(onPressed: valider, child: const Text('Valider')),
        ],
      );
    },
  );
}
