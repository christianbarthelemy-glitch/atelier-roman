// Fenêtre des synonymes : l'IA propose une liste pour le mot ou l'expression
// sélectionné ; on en choisit un, on peut le retoucher, puis remplacer.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import 'reglages.dart';

class DialogueSynonymes extends StatefulWidget {
  const DialogueSynonymes({super.key, required this.expression, required this.phrase});

  /// Mot ou expression à remplacer.
  final String expression;

  /// Phrase qui l'entoure, pour des synonymes qui conviennent au contexte.
  final String phrase;

  /// Renvoie le texte choisi pour remplacer l'expression (null : rien à faire).
  static Future<String?> ouvrir(BuildContext context, {required String expression, required String phrase}) =>
      showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DialogueSynonymes(expression: expression, phrase: phrase),
      );

  @override
  State<DialogueSynonymes> createState() => _DialogueSynonymesState();
}

class _DialogueSynonymesState extends State<DialogueSynonymes> {
  final _choix = TextEditingController();
  StreamSubscription<String>? _flux;
  String _brut = '';
  List<String> _synonymes = const [];
  String? _choisi;
  bool _enCours = false;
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
    _choix.dispose();
    super.dispose();
  }

  void _lancer() {
    _flux?.cancel();
    setState(() {
      _brut = '';
      _synonymes = const [];
      _choisi = null;
      _choix.text = '';
      _erreur = null;
      _enCours = true;
    });
    _flux = AssistantIa.instance
        .generer(consigneSynonymes(widget.expression, widget.phrase), maxJetons: 300, temperature: 0.6)
        .listen(
      (t) {
        if (!mounted) return;
        _brut += t;
        // Seules les lignes terminées sont affichées pendant que la liste arrive.
        final fin = _brut.lastIndexOf('\n');
        setState(() => _synonymes = fin < 0 ? const [] : lireSynonymes(_brut.substring(0, fin), widget.expression));
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            _erreur = '$e';
            _enCours = false;
          });
        }
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _enCours = false;
          _synonymes = lireSynonymes(_brut, widget.expression);
          if (_synonymes.isEmpty && _erreur == null) _erreur = "L'IA n'a proposé aucun synonyme. Essayez « Recommencer ».";
        });
      },
      cancelOnError: true,
    );
  }

  void _choisir(String s) => setState(() {
        _choisi = s;
        _choix.text = s;
        _choix.selection = TextSelection.collapsed(offset: s.length);
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texte = _choix.text.trim();
    final aucunModele = _erreur != null && (AssistantIa.instance.enLigne || AssistantIa.instance.choisi == null);
    return AlertDialog(
      title: Row(children: [
        Icon(Icons.format_list_bulleted, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text('Synonymes de « ${widget.expression} »', overflow: TextOverflow.ellipsis)),
      ]),
      content: SizedBox(
        width: 560,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.phrase, style: theme.textTheme.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
          const Divider(height: 24),
          Row(children: [
            Text('Propositions', style: theme.textTheme.labelMedium),
            const SizedBox(width: 8),
            if (_enCours) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            if (_enCours && AssistantIa.instance.chargement) ...[
              const SizedBox(width: 8),
              Text('Chargement du modèle en mémoire…', style: theme.textTheme.bodySmall),
            ],
          ]),
          const SizedBox(height: 8),
          if (_erreur != null) Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in _synonymes)
                  ChoiceChip(label: Text(s), selected: s == _choisi, onSelected: (_) => _choisir(s)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _choix,
            decoration: const InputDecoration(
              labelText: 'Remplacer par',
              helperText: 'Touchez une proposition, puis retouchez-la si besoin.',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (t) {
              if (t.trim().isNotEmpty) Navigator.of(context).pop(t.trim());
            },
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
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
        if (_enCours)
          OutlinedButton(onPressed: AssistantIa.instance.arreter, child: const Text('Arrêter'))
        else if (!aucunModele)
          TextButton(onPressed: _lancer, child: const Text('Recommencer')),
        TextButton(
          onPressed: texte.isEmpty ? null : () => Clipboard.setData(ClipboardData(text: texte)),
          child: const Text('Copier'),
        ),
        FilledButton(
          onPressed: texte.isEmpty ? null : () => Navigator.of(context).pop(texte),
          child: const Text('Remplacer'),
        ),
      ],
    );
  }
}
