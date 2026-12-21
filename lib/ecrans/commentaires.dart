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

/// Ce que l'auteur a saisi dans la fenêtre d'un commentaire.
typedef SaisieCommentaire = ({String texte, int couleur});

/// Demande le texte et la couleur d'un commentaire (texte vide ou annulé : null).
Future<SaisieCommentaire?> demanderCommentaire(BuildContext context, {String extrait = '', String texte = '', int? couleur}) =>
    showDialog<SaisieCommentaire>(
      context: context,
      builder: (_) => _DialogueCommentaire(extrait: extrait, texte: texte, couleur: couleur),
    ).then((s) {
      if (s == null || s.texte.isEmpty) return null;
      CouleursCommentaires.instance.derniere = s.couleur;
      return s;
    });

class _DialogueCommentaire extends StatefulWidget {
  const _DialogueCommentaire({required this.extrait, required this.texte, required this.couleur});
  final String extrait;
  final String texte;
  final int? couleur;

  @override
  State<_DialogueCommentaire> createState() => _DialogueCommentaireState();
}

class _DialogueCommentaireState extends State<_DialogueCommentaire> {
  late final _champ = TextEditingController(text: widget.texte);
  late int _couleur = widget.couleur ?? CouleursCommentaires.instance.proposee;

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CouleursCommentaires.instance,
        builder: (context, _) {
          final palette = CouleursCommentaires.instance.liste;
          return AlertDialog(
            title: Text(widget.texte.isEmpty ? 'Nouveau commentaire' : 'Modifier le commentaire'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (widget.extrait.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        color: Color(0x55000000 | _couleur),
                        child: Text('« ${_court(widget.extrait)} »', style: const TextStyle(fontStyle: FontStyle.italic)),
                      ),
                    ),
                  TextField(
                    controller: _champ,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      hintText: 'À vérifier, trop long, incohérent avec le chapitre 3…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Couleur', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  ChoixCouleurCommentaire(
                    palette: palette,
                    valeur: _couleur,
                    onChoix: (c) => setState(() => _couleur = c),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.palette_outlined, size: 18),
                      label: const Text('Gérer les couleurs…'),
                      onPressed: () => ouvrirCouleursCommentaires(context),
                    ),
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
              FilledButton(
                onPressed: () => Navigator.pop(context, (texte: _champ.text.trim(), couleur: _couleur)),
                child: const Text('Enregistrer'),
              ),
            ],
          );
        },
      );
}

/// Choix d'une couleur de la palette (avec son nom). Une couleur [valeur] retirée
/// de la palette reste proposée, sans nom.
class ChoixCouleurCommentaire extends StatelessWidget {
  const ChoixCouleurCommentaire({super.key, required this.palette, required this.valeur, required this.onChoix});
  final List<CouleurCommentaire> palette;
  final int valeur;
  final ValueChanged<int> onChoix;

  @override
  Widget build(BuildContext context) {
    final choix = [
      ...palette,
      if (!palette.any((c) => c.rvb == valeur)) CouleurCommentaire('', valeur),
    ];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in choix)
        ChoiceChip(
          avatar: PastilleCommentaire(c.rvb),
          label: Text(c.libelle.isEmpty ? 'Hors palette' : c.libelle),
          selected: c.rvb == valeur,
          showCheckmark: false,
          onSelected: (_) => onChoix(c.rvb),
        ),
    ]);
  }
}

/// Pastille ronde de la couleur d'un commentaire.
class PastilleCommentaire extends StatelessWidget {
  const PastilleCommentaire(this.rvb, {super.key, this.taille = 16});
  final int rvb;
  final double taille;

  @override
  Widget build(BuildContext context) {
    final nom = CouleursCommentaires.instance.de(rvb)?.libelle;
    final pastille = Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(color: Color(0xFF000000 | rvb), shape: BoxShape.circle),
    );
    return nom == null || nom.isEmpty ? pastille : Tooltip(message: nom, child: pastille);
  }
}

/// Fenêtre « Couleurs des commentaires » : la palette, à modifier.
Future<void> ouvrirCouleursCommentaires(BuildContext context) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Couleurs des commentaires'),
        content: const SizedBox(width: 480, child: SingleChildScrollView(child: EditeurCouleursCommentaires())),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
      ),
    );

/// Palette des couleurs des commentaires : renommer, recolorer, déplacer, ajouter,
/// retirer. Chaque modification est enregistrée aussitôt (pour tous les romans).
class EditeurCouleursCommentaires extends StatelessWidget {
  const EditeurCouleursCommentaires({super.key});

  Future<void> _enregistrer(List<CouleurCommentaire> l) => CouleursCommentaires.instance.enregistrer(l);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CouleursCommentaires.instance,
        builder: (context, _) {
          final theme = Theme.of(context);
          final liste = CouleursCommentaires.instance.liste;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, c) in liste.indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 22,
                  decoration: BoxDecoration(color: c.surlignage, borderRadius: BorderRadius.circular(4)),
                  alignment: Alignment.center,
                  child: Text('Abc', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 12)),
                ),
                title: Text(c.libelle.isEmpty ? '(sans nom)' : c.libelle),
                onTap: () => _modifier(context, liste, i),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Monter',
                    icon: const Icon(Icons.arrow_upward, size: 18),
                    onPressed: i == 0 ? null : () => _enregistrer([...liste]..insert(i - 1, liste[i])..removeAt(i + 1)),
                  ),
                  IconButton(
                    tooltip: 'Descendre',
                    icon: const Icon(Icons.arrow_downward, size: 18),
                    onPressed: i == liste.length - 1 ? null : () => _enregistrer([...liste]..insert(i + 2, liste[i])..removeAt(i)),
                  ),
                  IconButton(
                    tooltip: 'Modifier',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _modifier(context, liste, i),
                  ),
                  IconButton(
                    tooltip: 'Retirer',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: liste.length <= 1 ? null : () => _enregistrer([...liste]..removeAt(i)),
                  ),
                ]),
              ),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une couleur'),
                onPressed: () => _modifier(context, liste, null),
              ),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: const Text("Couleurs d'origine"),
                onPressed: () => CouleursCommentaires.instance.enregistrer(null),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "La première couleur est proposée tant que vous n'en avez pas choisi une autre. "
                "Les commentaires déjà posés gardent leur couleur, même retirée de la palette.",
                style: theme.textTheme.bodySmall,
              ),
            ),
          ]);
        },
      );

  Future<void> _modifier(BuildContext context, List<CouleurCommentaire> liste, int? i) async {
    final r = await showDialog<CouleurCommentaire>(
      context: context,
      builder: (_) => _DialogueCouleur(
        couleur: i == null ? null : liste[i],
        prises: [for (final (j, c) in liste.indexed) if (j != i) c.rvb],
      ),
    );
    if (r == null) return;
    final l = [...liste];
    if (i == null) {
      l.add(r);
    } else {
      l[i] = r;
    }
    await _enregistrer(l);
  }
}

class _DialogueCouleur extends StatefulWidget {
  const _DialogueCouleur({required this.couleur, required this.prises});
  final CouleurCommentaire? couleur;

  /// Couleurs déjà dans la palette (une couleur n'y figure qu'une fois).
  final List<int> prises;

  @override
  State<_DialogueCouleur> createState() => _DialogueCouleurState();
}

class _DialogueCouleurState extends State<_DialogueCouleur> {
  late final _nom = TextEditingController(text: widget.couleur?.libelle ?? '');
  late int? _rvb = widget.couleur?.rvb ??
      nuancesCommentaires.cast<int?>().firstWhere((c) => !widget.prises.contains(c), orElse: () => null);

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  void _valider() {
    final rvb = _rvb;
    if (rvb == null || widget.prises.contains(rvb)) return;
    Navigator.pop(context, CouleurCommentaire(_nom.text.trim(), rvb));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nuances = [
      ...nuancesCommentaires,
      if (widget.couleur != null && !nuancesCommentaires.contains(widget.couleur!.rvb)) widget.couleur!.rvb,
    ];
    final dejaPrise = _rvb != null && widget.prises.contains(_rvb);
    return AlertDialog(
      title: Text(widget.couleur == null ? 'Nouvelle couleur' : 'Modifier la couleur'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: _nom,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Ce que veut dire cette couleur', hintText: 'À revoir, Idée, Question…'),
            onSubmitted: (_) => _valider(),
          ),
          const SizedBox(height: 16),
          Text('Couleur', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in nuances)
              InkWell(
                onTap: () => setState(() => _rvb = c),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Color(0xFF000000 | c),
                    shape: BoxShape.circle,
                    border: Border.all(width: 3, color: c == _rvb ? theme.colorScheme.onSurface : Colors.transparent),
                  ),
                  child: widget.prises.contains(c) ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                ),
              ),
          ]),
          if (dejaPrise)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Cette couleur est déjà dans la palette (coche blanche).',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(onPressed: _rvb == null || dejaPrise ? null : _valider, child: const Text('OK')),
      ],
    );
  }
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
                        Padding(padding: const EdgeInsets.fromLTRB(8, 16, 0, 0), child: PastilleCommentaire(c.rvb, taille: 14)),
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
                            final t = await demanderCommentaire(context, extrait: c.extrait, texte: c.texte, couleur: c.rvb);
                            if (t == null) return;
                            c.texte = t.texte;
                            c.couleur = t.couleur;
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

  /// Couleurs montrées (vide : toutes).
  final _couleurs = <int>{};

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
            final presentes = <int>{for (final e in tous) e.$2.rvb};
            final palette = CouleursCommentaires.instance.liste;
            // Dans l'ordre de la palette, puis celles qui n'y sont plus.
            final ordre = [
              for (final c in palette)
                if (presentes.contains(c.rvb)) c.rvb,
              ...presentes.where((r) => !palette.any((c) => c.rvb == r)),
            ];
            final visibles = tous
                .where((e) => (_faits || !e.$2.fait) && (_couleurs.isEmpty || _couleurs.contains(e.$2.rvb)))
                .toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('$aFaire à traiter sur ${tous.length}.', style: theme.textTheme.bodyMedium)),
                FilterChip(label: const Text('Montrer les traités'), selected: _faits, onSelected: (v) => setState(() => _faits = v)),
              ]),
              if (ordre.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final r in ordre)
                    FilterChip(
                      avatar: PastilleCommentaire(r, taille: 14),
                      label: Text(switch (CouleursCommentaires.instance.de(r)?.libelle) {
                        final String l when l.isNotEmpty => l,
                        _ => 'Hors palette',
                      }),
                      showCheckmark: false,
                      selected: _couleurs.contains(r),
                      onSelected: (v) => setState(() => v ? _couleurs.add(r) : _couleurs.remove(r)),
                    ),
                ]),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: visibles.isEmpty
                    ? const Center(child: Text('Aucun commentaire à traiter.'))
                    : ListView(children: [
                        for (final (s, c) in visibles)
                          ListTile(
                            leading: Icon(c.fait ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                                color: Color(0xFF000000 | c.rvb)),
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
