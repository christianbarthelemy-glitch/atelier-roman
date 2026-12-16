// Importer un texte dans le manuscrit : depuis un fichier texte, ou depuis
// des photos de pages (manuscrit, tapuscrit) lues par l'IA locale.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import 'reglages.dart';

const _typesTexte = XTypeGroup(label: 'Texte', extensions: ['txt', 'md', 'markdown', 'text']);
const _typesImages = XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif']);

/// Texte et titre à créer.
class TexteImporte {
  TexteImporte(this.titre, this.texte);
  final String titre;
  final String texte;
}

/// Choisit un fichier texte. Renvoie null si l'utilisateur annule.
Future<TexteImporte?> importerFichierTexte() async {
  final f = await openFile(acceptedTypeGroups: const [_typesTexte]);
  if (f == null) return null;
  var texte = await File(f.path).readAsString();
  texte = texte.replaceAll('\r\n', '\n').trim();
  final titre = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
  return TexteImporte(titre, texte);
}

/// Choisit des photos de pages et les fait lire par l'IA.
Future<TexteImporte?> importerDepuisImages(BuildContext context) async {
  final fichiers = await openFiles(acceptedTypeGroups: const [_typesImages]);
  if (fichiers.isEmpty || !context.mounted) return null;
  return showDialog<TexteImporte>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LectureImages(chemins: [for (final f in fichiers) f.path]..sort()),
  );
}

class _LectureImages extends StatefulWidget {
  const _LectureImages({required this.chemins});
  final List<String> chemins;

  @override
  State<_LectureImages> createState() => _LectureImagesState();
}

class _LectureImagesState extends State<_LectureImages> {
  final _texte = TextEditingController();
  final _titre = TextEditingController(text: 'Texte importé');
  int _page = 0;
  bool _enCours = true;
  bool _arret = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  @override
  void dispose() {
    if (_enCours) {
      _arret = true;
      AssistantIa.instance.arreter();
    }
    _texte.dispose();
    _titre.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    try {
      final infos = await AssistantIa.instance.preparer();
      if (!infos.vision) {
        throw const IaException("Le modèle choisi ne sait pas lire les images. Choisissez un modèle marqué « lit les images » "
            '(les modèles Gemma 4 conseillés le font) dans Réglages → Assistant IA.');
      }
      for (var i = 0; i < widget.chemins.length && !_arret; i++) {
        if (mounted) setState(() => _page = i);
        if (_texte.text.isNotEmpty) _texte.text += '\n\n';
        await for (final t in AssistantIa.instance.generer(consigneTranscrire(), image: widget.chemins[i], maxJetons: 2500, temperature: 0)) {
          if (!mounted) return;
          setState(() => _texte.text += t);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.chemins.length;
    return AlertDialog(
      title: const Text('Importer depuis une image'),
      content: SizedBox(
        width: 720,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_enCours)
            Row(children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text(AssistantIa.instance.chargement
                  ? 'Chargement du modèle en mémoire…'
                  : 'Lecture de la page ${_page + 1} sur $n…'),
            ]),
          if (_erreur != null) Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          TextField(
            controller: _titre,
            decoration: const InputDecoration(labelText: 'Titre de la scène', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: TextField(
              controller: _texte,
              readOnly: _enCours,
              maxLines: null,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Le texte lu apparaît ici…'),
            ),
          ),
          const SizedBox(height: 4),
          Text("Relisez : l'IA peut se tromper sur une écriture difficile. Vous pouvez corriger ici avant de créer la scène.",
              style: theme.textTheme.bodySmall),
        ]),
      ),
      actions: [
        if (_erreur != null && (AssistantIa.instance.enLigne || AssistantIa.instance.choisi == null))
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              EcranReglages.ouvrir(context, onglet: OngletReglages.assistant);
            },
            child: const Text("Réglages de l'assistant"),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        if (_enCours)
          OutlinedButton(
            onPressed: () {
              _arret = true;
              AssistantIa.instance.arreter();
            },
            child: const Text('Arrêter'),
          ),
        FilledButton(
          onPressed: _enCours || _texte.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(TexteImporte(_titre.text.trim().isEmpty ? 'Texte importé' : _titre.text.trim(), _texte.text.trim())),
          child: const Text('Créer la scène'),
        ),
      ],
    );
  }
}
