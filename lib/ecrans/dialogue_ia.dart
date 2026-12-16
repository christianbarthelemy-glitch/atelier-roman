// Fenêtre de l'assistant dans l'éditeur : le texte proposé arrive au fil de
// l'eau ; on peut le modifier, puis remplacer le passage ou l'insérer après.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../src/rust/api/ia.dart';
import 'reglages.dart';

enum ActionIa { reformuler, corriger, developper }

extension on ActionIa {
  String get titre => switch (this) {
        ActionIa.reformuler => 'Reformuler',
        ActionIa.corriger => 'Corriger',
        ActionIa.developper => 'Développer',
      };
}

/// Ce que l'utilisateur a décidé de faire du texte proposé.
class ResultatIa {
  ResultatIa(this.texte, {required this.remplacer});
  final String texte;
  final bool remplacer;
}

class DialogueIa extends StatefulWidget {
  const DialogueIa({super.key, required this.action, required this.passage, required this.consigne});
  final ActionIa action;
  final String passage;

  /// Fabrique la conversation (appelée à chaque « Recommencer », les réglages ont pu changer).
  final Future<List<MessageIa>> Function() consigne;

  static Future<ResultatIa?> ouvrir(BuildContext context,
          {required ActionIa action, required String passage, required Future<List<MessageIa>> Function() consigne}) =>
      showDialog<ResultatIa>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DialogueIa(action: action, passage: passage, consigne: consigne),
      );

  @override
  State<DialogueIa> createState() => _DialogueIaState();
}

class _DialogueIaState extends State<DialogueIa> {
  final _resultat = TextEditingController();
  StreamSubscription<String>? _flux;
  bool _enCours = false;
  bool _chargement = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _lancer();
  }

  @override
  void dispose() {
    _flux?.cancel();
    if (_enCours) AssistantIa.instance.arreter();
    _resultat.dispose();
    super.dispose();
  }

  Future<void> _lancer() async {
    _flux?.cancel();
    setState(() {
      _resultat.text = '';
      _erreur = null;
      _enCours = true;
      _chargement = !AssistantIa.instance.enLigne && AssistantIa.instance.modele == null;
    });
    try {
      final messages = await widget.consigne();
      final longueur = jetonsEstimes(widget.passage);
      final maxJetons = switch (widget.action) {
        ActionIa.developper => (longueur * 4 + 200).clamp(256, 3000),
        _ => (longueur * 2 + 200).clamp(256, 3000),
      };
      _flux = AssistantIa.instance
          .generer(messages, maxJetons: maxJetons, temperature: widget.action == ActionIa.corriger ? 0.1 : 0.7)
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pret = !_enCours && _resultat.text.trim().isNotEmpty;
    final aucunModele = _erreur != null && (AssistantIa.instance.enLigne || AssistantIa.instance.choisi == null);
    return AlertDialog(
      title: Row(children: [
        Icon(Icons.auto_awesome_outlined, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(widget.action.titre),
      ]),
      content: SizedBox(
        width: 720,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Passage', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(child: Text(widget.passage, style: theme.textTheme.bodySmall)),
          ),
          const Divider(height: 24),
          Row(children: [
            Text('Proposition', style: theme.textTheme.labelMedium),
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
        ]),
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
          child: const Text('Fermer'),
        ),
        if (_enCours) OutlinedButton(onPressed: _arreter, child: const Text('Arrêter')),
        if (!_enCours && !aucunModele) TextButton(onPressed: _lancer, child: const Text('Recommencer')),
        if (pret)
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: _resultat.text)),
            child: const Text('Copier'),
          ),
        if (pret)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(ResultatIa(_resultat.text.trim(), remplacer: false)),
            child: const Text('Insérer après'),
          ),
        if (pret)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(ResultatIa(_resultat.text.trim(), remplacer: true)),
            child: const Text('Remplacer'),
          ),
      ],
    );
  }
}
