// Fenêtres des commentaires de révision : ceux de la scène (ajouter, cocher, modifier,
// retirer, aller au passage) et ceux de tout le roman.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../commentaires.dart';
import '../src/rust/api/projet.dart';

/// Ce que l'utilisateur a demandé en fermant la fenêtre de la scène.
sealed class ActionCommentaire {}

class AllerAuCommentaire extends ActionCommentaire {
  AllerAuCommentaire(this.commentaire);
  final Commentaire commentaire;
}

class VoirTousLesCommentaires extends ActionCommentaire {}

/// Demande le texte d'un commentaire (vide ou annulé : null).
Future<String?> demanderCommentaire(BuildContext context, {String extrait = '', String texte = ''}) {
  final champ = TextEditingController(text: texte);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(texte.isEmpty ? 'Nouveau commentaire' : 'Modifier le commentaire'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (extrait.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('« ${_court(extrait)} »', style: const TextStyle(fontStyle: FontStyle.italic)),
            ),
          TextField(
            controller: champ,
            autofocus: true,
            minLines: 2,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText: 'À vérifier, trop long, incohérent avec le chapitre 3…',
              border: OutlineInputBorder(),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(c, champ.text.trim()), child: const Text('Enregistrer')),
      ],
    ),
  ).then((t) => (t == null || t.isEmpty) ? null : t);
}

String _court(String s, [int n = 140]) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length <= n ? t : '${t.substring(0, n)}…';
}

/// Fenêtre des commentaires de la scène. [liste] est modifiée sur place ;
/// [onModifie] est appelé à chaque changement.
Future<ActionCommentaire?> ouvrirCommentairesScene(
  BuildContext context, {
  required List<Commentaire> liste,
  required String texte,
  required VoidCallback onModifie,
}) =>
    showDialog<ActionCommentaire>(
      context: context,
      builder: (_) => _CommentairesScene(liste: liste, texte: texte, onModifie: onModifie),
    );

class _CommentairesScene extends StatefulWidget {
  const _CommentairesScene({required this.liste, required this.texte, required this.onModifie});
  final List<Commentaire> liste;
  final String texte;
  final VoidCallback onModifie;

  @override
  State<_CommentairesScene> createState() => _CommentairesSceneState();
}

class _CommentairesSceneState extends State<_CommentairesScene> {
  void _change() {
    widget.onModifie();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final liste = [...widget.liste]..sort((a, b) {
        if (a.fait != b.fait) return a.fait ? 1 : -1;
        return (placeDuCommentaire(widget.texte, a) ?? 1 << 30).compareTo(placeDuCommentaire(widget.texte, b) ?? 1 << 30);
      });
    return AlertDialog(
      title: const Text('Commentaires de la scène'),
      content: SizedBox(
        width: 560,
        child: liste.isEmpty
            ? const Text(
                "Aucun commentaire. Sélectionnez un passage puis touchez le bouton « Commenter » de la barre. "
                "Les commentaires ne sont jamais exportés.")
            : ListView(shrinkWrap: true, children: [
                for (final c in liste)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Checkbox(
                          value: c.fait,
                          onChanged: (v) {
                            c.fait = v ?? false;
                            _change();
                          },
                        ),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const SizedBox(height: 10),
                            Text(c.texte,
                                style: c.fait
                                    ? TextStyle(decoration: TextDecoration.lineThrough, color: theme.colorScheme.outline)
                                    : null),
                            const SizedBox(height: 4),
                            Text(
                              placeDuCommentaire(widget.texte, c) == null
                                  ? '« ${_court(c.extrait, 80)} » (passage modifié ou supprimé)'
                                  : '« ${_court(c.extrait, 80)} »',
                              style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                            ),
                          ]),
                        ),
                        IconButton(
                          icon: const Icon(Icons.my_location),
                          tooltip: 'Aller au passage',
                          onPressed: placeDuCommentaire(widget.texte, c) == null
                              ? null
                              : () => Navigator.pop(context, AllerAuCommentaire(c)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          tooltip: 'Modifier',
                          onPressed: () async {
                            final t = await demanderCommentaire(context, extrait: c.extrait, texte: c.texte);
                            if (t == null) return;
                            c.texte = t;
                            _change();
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Retirer',
                          onPressed: () {
                            widget.liste.remove(c);
                            _change();
                          },
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context, VoirTousLesCommentaires()),
          icon: const Icon(Icons.list_alt),
          label: const Text('Tous les commentaires du roman'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }
}

/// Fenêtre des commentaires de tout le roman. Renvoie (scène, extrait) du passage
/// à ouvrir, ou null.
Future<(String, String)?> ouvrirCommentairesDuRoman(BuildContext context, ProjetInfo projet) =>
    showDialog<(String, String)>(context: context, builder: (_) => _CommentairesRoman(projet: projet));

class _CommentairesRoman extends StatefulWidget {
  const _CommentairesRoman({required this.projet});
  final ProjetInfo projet;

  @override
  State<_CommentairesRoman> createState() => _CommentairesRomanState();
}

class _CommentairesRomanState extends State<_CommentairesRoman> {
  late final Future<List<(SceneInfo, Commentaire)>> _tous = _lire();
  bool _faits = false;

  Future<List<(SceneInfo, Commentaire)>> _lire() async {
    final sortie = <(SceneInfo, Commentaire)>[];
    for (final c in widget.projet.chapitres) {
      for (final s in c.scenes) {
        try {
          final doc = await lireDocument(racine: widget.projet.racine, chemin: s.chemin);
          final meta = (jsonDecode(doc.metaJson) as Map).cast<String, dynamic>();
          for (final k in commentairesDe(meta)) {
            sortie.add((s, k));
          }
        } catch (_) {}
      }
    }
    return sortie;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Commentaires du roman'),
      content: SizedBox(
        width: 620,
        height: 480,
        child: FutureBuilder<List<(SceneInfo, Commentaire)>>(
          future: _tous,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final tous = snap.data!;
            final aFaire = tous.where((e) => !e.$2.fait).length;
            final visibles = tous.where((e) => _faits || !e.$2.fait).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('$aFaire à traiter sur ${tous.length}.', style: theme.textTheme.bodyMedium)),
                FilterChip(label: const Text('Montrer les traités'), selected: _faits, onSelected: (v) => setState(() => _faits = v)),
              ]),
              const SizedBox(height: 8),
              Expanded(
                child: visibles.isEmpty
                    ? const Center(child: Text('Aucun commentaire à traiter.'))
                    : ListView(children: [
                        for (final (s, c) in visibles)
                          ListTile(
                            leading: Icon(c.fait ? Icons.check_box_outlined : Icons.check_box_outline_blank),
                            title: Text(c.texte),
                            subtitle: Text('${s.titre} · « ${_court(c.extrait, 70)} »'),
                            onTap: () => Navigator.pop(context, (s.chemin, c.extrait)),
                          ),
                      ]),
              ),
            ]);
          },
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
    );
  }
}
