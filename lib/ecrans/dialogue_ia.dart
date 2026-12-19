// Fenêtre de l'assistant dans l'éditeur : le texte proposé arrive au fil de
// l'eau ; on peut le modifier, puis remplacer le passage ou l'insérer après.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';


import '../ia/assistant.dart';
import '../src/rust/api/ia.dart';
import 'reglages.dart';
import 'icone_ia.dart';
import 'options_ia.dart';

enum ActionIa { reformuler, corriger, developper, decrireImage, perso }

extension on ActionIa {
  String get titre => switch (this) {
        ActionIa.reformuler => 'Reformuler',
        ActionIa.corriger => 'Corriger',
        ActionIa.developper => 'Développer',
        ActionIa.decrireImage => "Décrire l'image",
        ActionIa.perso => 'Action personnelle',
      };

  /// Les cinq réglages de rédaction sont proposés avant de lancer la demande.
  bool get avecReglages => this != ActionIa.corriger;
}

/// Ce que l'utilisateur a décidé de faire du texte proposé.
class ResultatIa {
  ResultatIa(this.texte, {required this.remplacer, this.cible});
  final String texte;
  final bool remplacer;

  /// Champ choisi pour recevoir le texte (description d'image dans une fiche).
  final String? cible;
}

class DialogueIa extends StatefulWidget {
  const DialogueIa({
    super.key,
    required this.action,
    required this.passage,
    required this.consigne,
    this.image,
    this.cibles,
    this.cible,
    this.titre,
    this.reglages,
  });
  final ActionIa action;

  /// Titre de la fenêtre (action personnelle) ; sinon celui de l'action.
  final String? titre;

  /// Proposer les cinq réglages avant de lancer (sinon : selon l'action).
  final bool? reglages;

  bool get avecReglages => reglages ?? action.avecReglages;

  /// Texte de départ (vide pour une description d'image).
  final String passage;

  /// Chemin complet de l'image à décrire.
  final String? image;

  /// Champs où l'on peut mettre la description (clé → nom affiché), et celui proposé.
  final Map<String, String>? cibles;
  final String? cible;

  /// Fabrique la conversation avec les réglages choisis et la demande de
  /// l'utilisateur (appelée à chaque lancement).
  final Future<List<MessageIa>> Function(OptionsIa options, String demande) consigne;

  static Future<ResultatIa?> ouvrir(
    BuildContext context, {
    required ActionIa action,
    String passage = '',
    required Future<List<MessageIa>> Function(OptionsIa options, String demande) consigne,
    String? image,
    Map<String, String>? cibles,
    String? cible,
    String? titre,
    bool? reglages,
  }) =>
      showDialog<ResultatIa>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DialogueIa(
          action: action,
          passage: passage,
          consigne: consigne,
          image: image,
          cibles: cibles,
          cible: cible,
          titre: titre,
          reglages: reglages,
        ),
      );

  @override
  State<DialogueIa> createState() => _DialogueIaState();
}

class _DialogueIaState extends State<DialogueIa> {
  final _resultat = TextEditingController();
  final _demande = TextEditingController();
  StreamSubscription<String>? _flux;
  bool _enCours = false;
  bool _chargement = false;
  String? _erreur;

  /// Vrai tant que l'utilisateur confirme ou change les réglages avant de lancer.
  late bool _reglage = widget.avecReglages;
  OptionsIa _options = OptionsIa.depuisReglages();
  bool _retenir = true;
  late String? _cible = widget.cible ?? widget.cibles?.keys.firstOrNull;

  bool get _image => widget.action == ActionIa.decrireImage;

  @override
  void initState() {
    super.initState();
    if (!_reglage) _lancer();
  }

  @override
  void dispose() {
    _flux?.cancel();
    if (_enCours) AssistantIa.instance.arreter();
    _resultat.dispose();
    _demande.dispose();
    super.dispose();
  }

  Future<void> _lancer() async {
    _flux?.cancel();
    if (_reglage && _retenir) _options.memoriser();
    setState(() {
      _reglage = false;
      _resultat.text = '';
      _erreur = null;
      _enCours = true;
      _chargement = !AssistantIa.instance.enLigne && AssistantIa.instance.modele == null;
    });
    try {
      if (_image) {
        final infos = await AssistantIa.instance.preparer();
        if (!infos.vision) {
          throw const IaException("Le modèle choisi ne sait pas lire les images. Choisissez un modèle marqué « lit les images » "
              '(les modèles Gemma 4 conseillés le font) dans Réglages → Assistant IA.');
        }
      }
      final messages = await widget.consigne(_options, _demande.text.trim());
      final longueur = jetonsEstimes(widget.passage);
      final maxJetons = switch (widget.action) {
        ActionIa.decrireImage => (500 * _options.rapport + 200).round().clamp(256, 3000),
        ActionIa.corriger => (longueur * 2 + 200).clamp(256, 3000),
        _ => (longueur * (_options.rapport * 1.5).clamp(1.5, 5) + 200).round().clamp(256, 4000),
      };
      _flux = AssistantIa.instance
          .generer(messages,
              image: widget.image, maxJetons: maxJetons, temperature: widget.action == ActionIa.corriger ? 0.1 : 0.7)
          .listen(
        (t) {
          if (!mounted) return;
          setState(() {
            _chargement = false;
            _resultat.text = (_resultat.text + t).replaceFirst(RegExp(r'^\s+'), '');
          });
        },
        onError: (Object e) {
          if (mounted) setState(() => _erreur = '$e');
        },
        onDone: () {
          if (!mounted) return;
          setState(() {
            _enCours = false;
            _chargement = false;
            _resultat.text = _nettoyer(_resultat.text);
          });
        },
        cancelOnError: true,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = '$e';
          _enCours = false;
          _chargement = false;
        });
      }
    }
  }

  /// Retire les délimiteurs que le modèle aurait recopiés.
  String _nettoyer(String t) => t.replaceAll(RegExp(r'^\s*<<<\s*|\s*>>>\s*$'), '').trim();

  void _arreter() {
    AssistantIa.instance.arreter();
  }

  /// Le passage, ou l'image, à traiter.
  Widget _source(ThemeData theme) {
    if (widget.image != null) {
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(File(widget.image!), height: _reglage ? 220 : 120, fit: BoxFit.contain),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Passage', style: theme.textTheme.labelMedium),
      const SizedBox(height: 4),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 140),
        child: SingleChildScrollView(child: Text(widget.passage, style: theme.textTheme.bodySmall)),
      ),
    ]);
  }

  /// Avant de lancer : la demande (image) et les cinq réglages, à confirmer ou changer.
  Widget _reglages(ThemeData theme) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_image) ...[
          TextField(
            controller: _demande,
            autofocus: true,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _lancer(),
            decoration: const InputDecoration(
              labelText: 'Votre demande (facultatif)',
              hintText: 'Par exemple : décris juste le visage de la personne',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text('Réglages de cette demande', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        ReglagesRedactionIa(options: _options, compact: true, onChanged: (o) => setState(() => _options = o)),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          title: const Text('Proposer ces choix la prochaine fois'),
          value: _retenir,
          onChanged: (v) => setState(() => _retenir = v ?? true),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pret = !_enCours && !_reglage && _resultat.text.trim().isNotEmpty;
    final aucunModele = _erreur != null && (AssistantIa.instance.enLigne || AssistantIa.instance.choisi == null);
    final cibles = widget.cibles;
    return AlertDialog(
      title: Row(children: [
        IconeIa(color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(widget.titre ?? widget.action.titre),
      ]),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _source(theme),
            const Divider(height: 24),
            if (_reglage)
              _reglages(theme)
            else ...[
              Row(children: [
                Text(_image ? 'Description' : 'Proposition', style: theme.textTheme.labelMedium),
                const SizedBox(width: 8),
                if (_enCours) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                if (_chargement) ...[
                  const SizedBox(width: 8),
                  Text('Chargement du modèle en mémoire…', style: theme.textTheme.bodySmall),
                ],
              ]),
              const SizedBox(height: 4),
              if (_erreur != null)
                Text(_erreur!, style: TextStyle(color: theme.colorScheme.error))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: TextField(
                    controller: _resultat,
                    readOnly: _enCours,
                    maxLines: null,
                    decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '…'),
                  ),
                ),
              if (pret)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Vous pouvez retoucher la proposition avant de l\'utiliser.', style: theme.textTheme.bodySmall),
                ),
              if (pret && cibles != null && cibles.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _cible,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Mettre la description dans', border: OutlineInputBorder(), isDense: true),
                  items: [for (final e in cibles.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) => setState(() => _cible = v),
                ),
              ],
            ],
          ]),
        ),
      ),
      actions: [
        if (aucunModele)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              EcranReglages.ouvrir(context, onglet: OngletReglages.assistant);
            },
            child: const Text("Réglages de l'assistant"),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_reglage ? 'Annuler' : 'Fermer'),
        ),
        if (_reglage)
          FilledButton.icon(
            onPressed: _lancer,
            icon: const IconeIa(size: 18),
            label: const Text('Lancer'),
          ),
        if (_enCours) OutlinedButton(onPressed: _arreter, child: const Text('Arrêter')),
        if (!_reglage && !_enCours && widget.avecReglages)
          TextButton(onPressed: () => setState(() => _reglage = true), child: const Text('Modifier les réglages')),
        if (!_reglage && !_enCours && !aucunModele) TextButton(onPressed: _lancer, child: const Text('Recommencer')),
        if (pret)
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: _resultat.text)),
            child: const Text('Copier'),
          ),
        if (pret)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(ResultatIa(_resultat.text.trim(), remplacer: false, cible: _cible)),
            child: Text(_image ? 'Ajouter au champ' : 'Insérer après'),
          ),
        if (pret)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ResultatIa(_resultat.text.trim(), remplacer: true, cible: _cible)),
            child: Text(_image ? 'Remplacer le champ' : 'Remplacer'),
          ),
      ],
    );
  }
}
