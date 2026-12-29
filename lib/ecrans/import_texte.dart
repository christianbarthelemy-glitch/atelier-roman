// Importer un texte dans le manuscrit : depuis un fichier texte, ou depuis
// des photos de pages (manuscrit, tapuscrit) lues par l'IA locale.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../reglages.dart';
import '../typographie.dart';
import 'reglages.dart';
import 'saisie.dart';

const _typesTexte = XTypeGroup(label: 'Texte', extensions: ['txt', 'md', 'markdown', 'text'], uniformTypeIdentifiers: ['public.plain-text', 'net.daringfireball.markdown']);
const _typesImages = XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'], uniformTypeIdentifiers: ['public.image']);

/// Texte et titre à créer.
class TexteImporte {
  TexteImporte(this.titre, this.texte, {this.corrections});
  final String titre;
  final String texte;

  /// Caractères corrigés par le nettoyage typographique (null : pas de nettoyage).
  final int? corrections;
}

/// Applique au texte les corrections typographiques automatiques des réglages.
/// Un texte brut (pas Markdown) a un paragraphe par ligne.
TexteImporte _nettoyer(String titre, String texte, {required bool brut}) {
  texte = texte.replaceAll('\r\n', '\n').trim();
  final propre = corrigerImport(texte, Reglages.instance.typoCorriger, lignesParagraphes: brut).trim();
  final reference = brut ? corrigerImport(texte, const {}, lignesParagraphes: true) : texte;
  return TexteImporte(titre, propre, corrections: nombreCorrections(reference, propre));
}

/// Choisit un fichier texte. Renvoie null si l'utilisateur annule.
/// Avec [corriger], le texte est nettoyé selon les corrections automatiques des réglages.
Future<TexteImporte?> importerFichierTexte({bool corriger = false}) async {
  final f = await openFile(acceptedTypeGroups: const [_typesTexte]);
  if (f == null) return null;
  var texte = await File(f.path).readAsString();
  texte = texte.replaceAll('\r\n', '\n').trim();
  final titre = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
  final markdown = RegExp(r'\.(md|markdown)$', caseSensitive: false).hasMatch(f.name);
  return corriger ? _nettoyer(titre, texte, brut: !markdown) : TexteImporte(titre, texte);
}

/// Colle le texte du presse-papiers, nettoyé selon les corrections automatiques des réglages.
Future<TexteImporte?> collerAvecCorrections(BuildContext context) async {
  final donnees = await Clipboard.getData(Clipboard.kTextPlain);
  final texte = donnees?.text?.trim() ?? '';
  if (!context.mounted) return null;
  if (texte.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le presse-papiers ne contient pas de texte.')));
    return null;
  }
  final titre = await demanderTexte(context, titre: 'Coller avec corrections', libelle: 'Titre', valeur: 'Texte collé');
  if (titre == null) return null;
  return _nettoyer(titre, texte, brut: true);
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
