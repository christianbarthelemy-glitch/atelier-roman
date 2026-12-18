// L'IA repère dans un passage les personnages et les lieux qui n'ont pas encore de fiche ;
// l'auteur coche ceux qu'il garde, et les fiches sont créées (la description dans les notes).
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../ia/fiches_ia.dart';
import '../modele.dart';
import '../src/rust/api/projet.dart';

/// Type de fiche du roman pour 'personnage' ou 'lieu' (null s'il n'existe pas).
TypeFicheInfo? typePour(ProjetInfo projet, String type) => projet.typesFiches
    .where((t) => t.id.toLowerCase().startsWith(type) || Modele.depuisJson(t.modeleJson).titreSingulier.toLowerCase() == type)
    .firstOrNull;

/// Ouvre la fenêtre ; renvoie le nombre de fiches créées.
Future<int> ouvrirReperageIa(BuildContext context, ProjetInfo projet, String texte) async =>
    await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Dialogue(projet: projet, texte: texte),
    ) ??
    0;

class _Dialogue extends StatefulWidget {
  const _Dialogue({required this.projet, required this.texte});
  final ProjetInfo projet;
  final String texte;

  @override
  State<_Dialogue> createState() => _DialogueState();
}

class _DialogueState extends State<_Dialogue> {
  List<FicheProposee>? _propositions;
  final Set<int> _acceptees = {};
  String? _erreur;
  String _etape = 'Préparation…';
  bool _enCours = true;
  bool _arrete = false;

  @override
  void initState() {
    super.initState();
    _lancer();
  }

  @override
  void dispose() {
    if (_enCours) AssistantIa.instance.arreter();
    super.dispose();
  }

  List<String> get _existants => [
        for (final t in widget.projet.typesFiches)
          for (final f in t.fiches) f.nom,
      ];

  Future<void> _lancer() async {
    setState(() {
      _enCours = true;
      _erreur = null;
      _propositions = null;
      _etape = AssistantIa.instance.enLigne || AssistantIa.instance.modele != null
          ? "L'IA lit le passage…"
          : 'Chargement du modèle en mémoire…';
    });
    try {
      final sb = StringBuffer();
      await for (final t in AssistantIa.instance.generer(
        consigneReperage(texte: widget.texte, existants: _existants),
        maxJetons: 1500,
        temperature: 0.2,
      )) {
        if (_arrete) return;
        sb.write(t);
        if (mounted && sb.length < 40) setState(() => _etape = "L'IA lit le passage…");
      }
      final p = lireReperage(sb.toString(), _existants);
      if (!mounted) return;
      setState(() {
        _propositions = p;
        _acceptees
          ..clear()
          ..addAll(List.generate(p.length, (i) => i));
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _creer() async {
    final p = _propositions!;
    setState(() {
      _enCours = true;
      _etape = 'Création des fiches…';
    });
    var n = 0;
    final echecs = <String>[];
    for (final i in _acceptees.toList()..sort()) {
      final f = p[i];
      final type = typePour(widget.projet, f.type);
      if (type == null) {
        echecs.add('${f.nom} (pas de type de fiche « ${f.type} »)');
        continue;
      }
      try {
        final chemin = await creerFiche(racine: widget.projet.racine, typeFiche: type.id, nom: f.nom);
        if (f.description.isNotEmpty) {
          final d = await lireDocument(racine: widget.projet.racine, chemin: chemin);
          await ecrireDocument(racine: widget.projet.racine, chemin: chemin, metaJson: d.metaJson, corps: '${f.description}\n');
        }
        n++;
      } catch (e) {
        echecs.add('${f.nom} ($e)');
      }
    }
    if (!mounted) return;
    if (echecs.isEmpty) {
      Navigator.pop(context, n);
    } else {
      setState(() {
        _enCours = false;
        _erreur = 'Fiches non créées : ${echecs.join(' ; ')}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _propositions;
    return AlertDialog(
      title: const Text('Personnages et lieux sans fiche'),
      content: SizedBox(
        width: 620,
        height: 440,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            "L'IA propose les personnages et les lieux nommés dans ce passage qui n'ont pas encore de fiche. "
            'Cochez ceux à créer : la description va dans les notes de la fiche.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_erreur != null) Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          Expanded(
            child: _enCours
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(_etape),
                    ]),
                  )
                : p == null
                    ? const SizedBox.shrink()
                    : p.isEmpty
                        ? const Center(child: Text('Aucun nouveau personnage ni lieu dans ce passage.'))
                        : ListView(children: [
                            for (final (i, f) in p.indexed)
                              CheckboxListTile(
                                value: _acceptees.contains(i),
                                dense: true,
                                controlAffinity: ListTileControlAffinity.leading,
                                secondary: Chip(
                                  avatar: Icon(f.type == 'lieu' ? Icons.place_outlined : Icons.person_outline, size: 16),
                                  label: Text(f.type == 'lieu' ? 'Lieu' : 'Personnage'),
                                  visualDensity: VisualDensity.compact,
                                ),
                                title: Text(f.nom, style: theme.textTheme.titleSmall),
                                subtitle: f.description.isEmpty ? null : Text(f.description),
                                onChanged: (v) => setState(() => v == true ? _acceptees.add(i) : _acceptees.remove(i)),
                              ),
                          ]),
          ),
          if (!_enCours && p != null && p.isNotEmpty)
            Row(children: [
              TextButton.icon(
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Tout accepter'),
                onPressed: () => setState(() => _acceptees.addAll(List.generate(p.length, (i) => i))),
              ),
              TextButton.icon(
                icon: const Icon(Icons.remove_done, size: 18),
                label: const Text('Tout rejeter'),
                onPressed: () => setState(_acceptees.clear),
              ),
              const Spacer(),
              Text('${_acceptees.length} sur ${p.length}', style: theme.textTheme.bodySmall),
            ]),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _arrete = true;
            Navigator.pop(context, 0);
          },
          child: const Text('Annuler'),
        ),
        if (!_enCours && (p == null || _erreur != null) && _propositions?.isNotEmpty != true)
          TextButton(onPressed: _lancer, child: const Text('Réessayer')),
        FilledButton(
          onPressed: _enCours || p == null || _acceptees.isEmpty ? null : _creer,
          child: Text(_acceptees.length > 1 ? 'Créer les ${_acceptees.length} fiches' : 'Créer la fiche'),
        ),
      ],
    );
  }
}
