import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../dictee.dart';
import '../markdown.dart';
import '../modele.dart';
import '../src/rust/api/projet.dart';

const _typesImages = XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp']);

/// Images du projet, chargées une fois.
final Map<String, Future<Uint8List>> _cacheImages = {};
Future<Uint8List> imageDuProjet(String racine, String chemin) =>
    _cacheImages.putIfAbsent('$racine::$chemin', () => lireMedia(racine: racine, chemin: chemin));

/// Éditeur d'une scène : titre, texte riche, images liées aux fiches, dictée.
class EditeurScene extends StatefulWidget {
  const EditeurScene({
    super.key,
    required this.projet,
    required this.chemin,
    required this.onModifie,
    required this.onOuvrirFiche,
  });

  final ProjetInfo projet;
  final String chemin;
  final VoidCallback onModifie;
  final void Function(String chemin) onOuvrirFiche;

  @override
  State<EditeurScene> createState() => _EditeurSceneState();
}

enum _Etat { enregistre, modifie, erreur }

class _EditeurSceneState extends State<EditeurScene> {
  QuillController? _controleur;
  final _titre = TextEditingController();
  final _focus = FocusNode();
  Map<String, dynamic> _meta = {};
  _Etat _etat = _Etat.enregistre;
  String? _erreur;
  int _mots = 0;
  Timer? _minuterie;
  StreamSubscription? _abonnement;

  late final Dictee _dictee = Dictee(
    onTexte: _insererDicte,
    onProvisoire: (t) => setState(() => _provisoire = t),
    onEtat: (active, erreur) {
      if (!mounted) return;
      setState(() => _dicteeActive = active);
      if (erreur != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(erreur)));
    },
  );
  bool _dicteeActive = false;
  String _provisoire = '';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final doc = await lireDocument(racine: widget.projet.racine, chemin: widget.chemin);
      _meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      _titre.text = (_meta['titre'] as String?) ?? '';
      final controleur = QuillController(
        document: Document.fromJson(markdownVersDelta(doc.corps)),
        selection: const TextSelection.collapsed(offset: 0),
      );
      _abonnement = controleur.document.changes.listen((_) => _planifier());
      controleur.addListener(() => setState(() {})); // met à jour les boutons de style
      setState(() {
        _controleur = controleur;
        _mots = compterMots(doc.corps);
      });
    } catch (e) {
      setState(() {
        _erreur = '$e';
        _etat = _Etat.erreur;
      });
    }
  }

  void _planifier() {
    if (_etat != _Etat.modifie) setState(() => _etat = _Etat.modifie);
    _minuterie?.cancel();
    _minuterie = Timer(const Duration(milliseconds: 800), _enregistrer);
  }

  Future<void> _enregistrer() async {
    _minuterie?.cancel();
    final c = _controleur;
    if (c == null || _etat != _Etat.modifie) return;
    final corps = deltaVersMarkdown(c.document.toDelta().toJson());
    _meta['titre'] = _titre.text;
    try {
      await ecrireDocument(
        racine: widget.projet.racine,
        chemin: widget.chemin,
        metaJson: jsonEncode(_meta),
        corps: corps,
      );
      if (!mounted) return;
      setState(() {
        _etat = _Etat.enregistre;
        _mots = compterMots(corps);
      });
      widget.onModifie();
    } catch (e) {
      if (mounted) setState(() => _etat = _Etat.erreur);
    }
  }

  @override
  void dispose() {
    // Enregistre ce qui reste avant de quitter la scène.
    if (_etat == _Etat.modifie) _enregistrer();
    if (_dictee.active) _dictee.arreter();
    _minuterie?.cancel();
    _abonnement?.cancel();
    _controleur?.dispose();
    _titre.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- actions

  bool _actif(Attribute a) {
    final attrs = _controleur?.getSelectionStyle().attributes ?? const {};
    return attrs[a.key]?.value == a.value;
  }

  void _basculer(Attribute a) {
    final c = _controleur;
    if (c == null) return;
    c.formatSelection(_actif(a) ? Attribute.clone(a, null) : a);
    _focus.requestFocus();
  }

  void _insererEmbed(BlockEmbed embed) {
    final c = _controleur;
    if (c == null) return;
    final index = c.selection.baseOffset < 0 ? c.document.length - 1 : c.selection.baseOffset;
    final longueur = c.selection.extentOffset - index;
    c.replaceText(index, longueur < 0 ? 0 : longueur, embed, TextSelection.collapsed(offset: index + 1));
    _focus.requestFocus();
  }

  void _insererDicte(String texte) {
    final c = _controleur;
    if (c == null || !mounted) return;
    var index = c.selection.baseOffset;
    if (index < 0) index = c.document.length - 1;
    final avant = index > 0 ? c.document.getPlainText(index - 1, 1) : '\n';
    var t = texte;
    // Majuscule en début de phrase, espace avant si besoin.
    final debutPhrase = avant == '\n' || RegExp(r'[.!?…]\s*$').hasMatch(c.document.getPlainText(index > 3 ? index - 3 : 0, index > 3 ? 3 : index));
    if (debutPhrase && t.isNotEmpty) t = t[0].toUpperCase() + t.substring(1);
    if (avant != '\n' && avant != ' ' && !t.startsWith(RegExp(r'[,. …]'))) t = ' $t';
    c.replaceText(index, 0, t, TextSelection.collapsed(offset: index + t.length));
  }

  Future<void> _insererImageDeFiche(FicheInfo fiche, TypeFicheInfo type) async {
    final racine = widget.projet.racine;
    try {
      final doc = await lireDocument(racine: racine, chemin: fiche.chemin);
      final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
      final champsImage = Modele.depuisJson(type.modeleJson).champs.where((c) => c.estImage).map((c) => c.cle).toList();
      String? src = champsImage.map((k) => meta[k]).whereType<String>().where((v) => v.isNotEmpty).firstOrNull;
      if (src == null) {
        // La fiche n'a pas encore d'image : on en choisit une et on l'associe aussi à la fiche.
        final fichier = await openFile(acceptedTypeGroups: [_typesImages]);
        if (fichier == null) return;
        src = await importerMedia(racine: racine, source: fichier.path);
        if (champsImage.isNotEmpty) {
          meta[champsImage.first] = src;
          await ecrireDocument(racine: racine, chemin: fiche.chemin, metaJson: jsonEncode(meta), corps: doc.corps);
        }
      }
      _insererEmbed(BlockEmbed(typeImageFiche, ImageFiche(src: src, alt: fiche.nom, fiche: fiche.chemin).versJson()));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }

  // ---------------------------------------------------------------- interface

  String _nomFiche(String chemin) =>
      widget.projet.typesFiches.expand((t) => t.fiches).where((f) => f.chemin == chemin).firstOrNull?.nom ?? chemin;

  Widget _barre(BuildContext context) {
    final fiches = [
      for (final t in widget.projet.typesFiches)
        for (final f in t.fiches) (fiche: f, type: t),
    ];
    Widget bouton(IconData icone, String aide, Attribute a) => IconButton(
          icon: Icon(icone),
          tooltip: aide,
          isSelected: _actif(a),
          onPressed: () => _basculer(a),
        );
    final etat = switch (_etat) {
      _Etat.enregistre => 'Enregistré',
      _Etat.modifie => 'Modifié…',
      _Etat.erreur => 'Erreur',
    };
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      children: [
        bouton(Icons.format_bold, 'Gras (Ctrl+B)', Attribute.bold),
        bouton(Icons.format_italic, 'Italique (Ctrl+I)', Attribute.italic),
        bouton(Icons.title, 'Intertitre', Attribute.h2),
        bouton(Icons.format_quote, 'Citation', Attribute.blockQuote),
        IconButton(
          icon: const Icon(Icons.more_horiz),
          tooltip: 'Séparateur de scène',
          onPressed: () => _insererEmbed(const BlockEmbed(typeSeparateur, '⁂')),
        ),
        PopupMenuButton<int>(
          tooltip: fiches.isEmpty ? 'Créez d\'abord une fiche' : "Insérer l'image d'une fiche",
          enabled: fiches.isNotEmpty,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          itemBuilder: (_) => [
            for (var i = 0; i < fiches.length; i++)
              PopupMenuItem(value: i, child: Text('${fiches[i].fiche.nom}  ·  ${Modele.depuisJson(fiches[i].type.modeleJson).titreSingulier}')),
          ],
          onSelected: (i) => _insererImageDeFiche(fiches[i].fiche, fiches[i].type),
        ),
        if (Dictee.disponibleSurCettePlateforme)
          IconButton.filledTonal(
            icon: Icon(_dicteeActive ? Icons.mic : Icons.mic_none),
            tooltip: _dicteeActive ? 'Arrêter la dictée' : 'Dicter',
            isSelected: _dicteeActive,
            onPressed: _dictee.basculer,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('$etat · $_mots mots', style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _controleur;
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    if (c == null) return const Center(child: CircularProgressIndicator());
    final styleTexte = theme.textTheme.bodyLarge!.copyWith(fontFamily: 'serif', fontSize: 18, height: 1.6);
    return Column(
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: _barre(context)),
        const Divider(height: 1),
        if (_provisoire.isNotEmpty)
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer,
            padding: const EdgeInsets.all(8),
            child: Text('🎤 $_provisoire', style: theme.textTheme.bodyMedium),
          ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  child: TextField(
                    controller: _titre,
                    onChanged: (_) => _planifier(),
                    style: theme.textTheme.headlineMedium?.copyWith(fontFamily: 'serif'),
                    decoration: const InputDecoration(border: InputBorder.none, hintText: 'Titre de la scène'),
                  ),
                ),
                Expanded(
                  child: QuillEditor.basic(
                    controller: c,
                    focusNode: _focus,
                    config: QuillEditorConfig(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 200),
                      placeholder: 'Il était une fois…',
                      textCapitalization: TextCapitalization.sentences,
                      customStyles: DefaultStyles(
                        paragraph: DefaultTextBlockStyle(styleTexte, const HorizontalSpacing(0, 0),
                            const VerticalSpacing(0, 12), const VerticalSpacing(0, 0), null),
                      ),
                      embedBuilders: [
                        _ConstructeurImageFiche(
                          racine: widget.projet.racine,
                          nomFiche: _nomFiche,
                          ouvrirFiche: widget.onOuvrirFiche,
                        ),
                        _ConstructeurSeparateur(),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Affichage d'une image liée à une fiche, avec un lien vers la fiche.
class _ConstructeurImageFiche extends EmbedBuilder {
  _ConstructeurImageFiche({required this.racine, required this.nomFiche, required this.ouvrirFiche});
  final String racine;
  final String Function(String) nomFiche;
  final void Function(String) ouvrirFiche;

  @override
  String get key => typeImageFiche;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final donnees = ImageFiche.depuisJson(embedContext.node.value.data as String);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(children: [
        FutureBuilder<Uint8List>(
          future: imageDuProjet(racine, donnees.src),
          builder: (context, s) {
            if (s.hasError) {
              return Text('Image introuvable : ${donnees.src}', style: TextStyle(color: theme.colorScheme.error));
            }
            if (!s.hasData) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Image.memory(s.data!, fit: BoxFit.contain),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text(donnees.alt, style: theme.textTheme.bodySmall),
          ActionChip(
            avatar: const Icon(Icons.badge_outlined, size: 16),
            label: Text(nomFiche(donnees.fiche)),
            onPressed: () => ouvrirFiche(donnees.fiche),
          ),
        ]),
      ]),
    );
  }
}

class _ConstructeurSeparateur extends EmbedBuilder {
  @override
  String get key => typeSeparateur;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(child: Text('⁂', style: Theme.of(context).textTheme.titleLarge)),
      );
}
