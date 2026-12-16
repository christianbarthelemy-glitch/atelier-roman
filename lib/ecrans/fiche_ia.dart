// Fenêtres de l'IA pour les fiches : générer ou compléter une fiche, et Q&A
// avec un personnage.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../ia/fiches_ia.dart';
import '../modele.dart';
import '../src/rust/api/projet.dart';
import 'icone_ia.dart';
import 'reglages.dart';

/// Place laissée aux extraits du manuscrit dans la mémoire de lecture.
int _placeExtraits({int reponse = 1500}) => (AssistantIa.instance.placePourTexte(reponse: reponse) - 800).clamp(500, 1 << 20);

/// Générer ou compléter une fiche. Renvoie les valeurs à écrire dans la fiche.
class DialogueGenererFiche extends StatefulWidget {
  const DialogueGenererFiche({
    super.key,
    required this.projet,
    required this.modele,
    required this.meta,
    required this.notes,
  });
  final ProjetInfo projet;
  final Modele modele;
  final Map<String, dynamic> meta;
  final String notes;

  static Future<Map<String, dynamic>?> ouvrir(BuildContext context,
          {required ProjetInfo projet, required Modele modele, required Map<String, dynamic> meta, required String notes}) =>
      showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DialogueGenererFiche(projet: projet, modele: modele, meta: meta, notes: notes),
      );

  @override
  State<DialogueGenererFiche> createState() => _DialogueGenererFicheState();
}

class _DialogueGenererFicheState extends State<DialogueGenererFiche> {
  final _description = TextEditingController();
  bool _preserver = true;
  bool _manuscrit = true;
  bool _enCours = false;
  bool _arrete = false;
  String? _etape;
  String? _erreur;

  /// Propositions de l'IA, et celles que l'utilisateur garde.
  Map<String, dynamic>? _proposition;
  final Set<String> _gardes = {};

  bool get _vide => widget.modele.champs.every((c) => widget.meta[c.cle] == null || '${widget.meta[c.cle]}'.isEmpty || c.cle == 'nom');

  @override
  void dispose() {
    if (_enCours) AssistantIa.instance.arreter();
    _description.dispose();
    super.dispose();
  }

  Future<void> _generer() async {
    setState(() {
      _enCours = true;
      _arrete = false;
      _erreur = null;
      _proposition = null;
      _etape = 'Préparation…';
    });
    try {
      var extraits = '';
      if (_manuscrit) {
        setState(() => _etape = 'Lecture du manuscrit…');
        extraits = await extraitsPourFiche(widget.projet, '${widget.meta['nom'] ?? ''}', _placeExtraits());
      }
      if (_arrete) return;
      setState(() => _etape = AssistantIa.instance.enLigne || AssistantIa.instance.modele != null
          ? "L'IA rédige la fiche…"
          : 'Chargement du modèle en mémoire…');
      final messages = consigneFiche(
        modele: widget.modele,
        actuel: widget.meta,
        notes: widget.notes,
        description: _description.text,
        extraits: extraits,
        preserver: _preserver,
      );
      final sb = StringBuffer();
      await for (final t in AssistantIa.instance.generer(messages, maxJetons: 1500, temperature: 0.5)) {
        if (_arrete) break;
        sb.write(t);
        if (mounted && sb.length < 40) setState(() => _etape = "L'IA rédige la fiche…");
      }
      if (_arrete) return;
      var p = lireReponseFiche(sb.toString(), widget.modele);
      if (_preserver) {
        p = {
          for (final e in p.entries)
            if (widget.meta[e.key] == null || '${widget.meta[e.key]}'.trim().isEmpty) e.key: e.value,
        };
      }
      p.remove('nom');
      // Rien à proposer pour un champ que l'IA recopie tel quel.
      p.removeWhere((k, v) => '${widget.meta[k] ?? ''}'.trim() == '$v'.trim());
      if (p.isEmpty) throw const IaException("L'IA n'a rien proposé de nouveau. Décrivez davantage ce que vous attendez, ou décochez « Garder ce qui est déjà rempli ».");
      setState(() {
        _proposition = p;
        _gardes
          ..clear()
          ..addAll(p.keys);
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) {
        setState(() {
          _enCours = false;
          _etape = null;
        });
      }
    }
  }

  void _arreter() {
    _arrete = true;
    AssistantIa.instance.arreter();
  }

  Widget _formulaire(ThemeData theme) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          _vide
              ? "Décrivez ${widget.modele.titreSingulier.toLowerCase()} en quelques mots : l'IA remplit la fiche."
              : "L'IA complète la fiche à partir de ce qu'elle contient déjà.",
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'Ce que vous voulez (facultatif)',
            hintText: 'Ex. : une couturière discrète, née hors mariage, qui cache sa tristesse sous l\'humour',
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _manuscrit,
          onChanged: (v) => setState(() => _manuscrit = v ?? true),
          title: const Text("S'appuyer sur le manuscrit"),
          subtitle: const Text("L'IA lit les passages où ce nom apparaît, et les résumés des chapitres."),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _preserver,
          onChanged: (v) => setState(() => _preserver = v ?? true),
          title: const Text('Garder ce qui est déjà rempli'),
          subtitle: const Text('Seuls les champs vides sont proposés.'),
        ),
        if (AssistantIa.instance.nomModele case final m?)
          Text('Modèle : $m', style: theme.textTheme.bodySmall),
      ]);

  Widget _propositions(ThemeData theme) {
    final p = _proposition!;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Cochez ce que vous gardez. Vous pourrez retoucher chaque champ dans la fiche.', style: theme.textTheme.bodyMedium),
      const SizedBox(height: 8),
      Flexible(
        child: ListView(shrinkWrap: true, children: [
          for (final c in widget.modele.champs)
            if (p.containsKey(c.cle))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _gardes.contains(c.cle),
                onChanged: (v) => setState(() => v == true ? _gardes.add(c.cle) : _gardes.remove(c.cle)),
                title: Text(c.titre, style: theme.textTheme.labelLarge),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (widget.meta[c.cle] != null && '${widget.meta[c.cle]}'.isNotEmpty)
                    Text('Avant : ${widget.meta[c.cle]}',
                        style: theme.textTheme.bodySmall?.copyWith(decoration: TextDecoration.lineThrough)),
                  Text(p[c.cle] == true ? 'Oui' : '${p[c.cle]}', style: theme.textTheme.bodyMedium),
                ]),
              ),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aucunModele = _erreur != null && !AssistantIa.instance.enLigne && AssistantIa.instance.choisi == null;
    return AlertDialog(
      title: Row(children: [
        IconeIa(color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(_vide ? 'Générer la fiche' : 'Compléter la fiche')),
      ]),
      content: SizedBox(
        width: 640,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(child: _proposition == null ? SingleChildScrollView(child: _formulaire(theme)) : _propositions(theme)),
          if (_enCours) ...[
            const SizedBox(height: 16),
            Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 12),
              Expanded(child: Text(_etape ?? '', style: theme.textTheme.bodyMedium)),
            ]),
          ],
          if (_erreur != null) ...[
            const SizedBox(height: 12),
            Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          ],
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
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        if (_enCours)
          OutlinedButton(onPressed: _arreter, child: const Text('Arrêter'))
        else if (_proposition != null) ...[
          TextButton(onPressed: () => setState(() => _proposition = null), child: const Text('Recommencer')),
          FilledButton(
            onPressed: _gardes.isEmpty
                ? null
                : () => Navigator.of(context).pop({for (final k in _gardes) k: _proposition![k]}),
            child: const Text('Remplir la fiche'),
          ),
        ] else
          FilledButton.icon(
            onPressed: _generer,
            icon: const Icon(Icons.auto_awesome),
            label: Text(_vide ? 'Générer' : 'Compléter'),
          ),
      ],
    );
  }
}

/// Q&A : l'auteur pose des questions au personnage. À la fermeture, les échanges
/// sont renvoyés seulement si l'auteur choisit de les garder.
class DialogueQa extends StatefulWidget {
  const DialogueQa({super.key, required this.projet, required this.nom, required this.meta, required this.notes});
  final ProjetInfo projet;
  final String nom;
  final Map<String, dynamic> meta;
  final String notes;

  static Future<List<EchangeQa>?> ouvrir(BuildContext context,
          {required ProjetInfo projet, required String nom, required Map<String, dynamic> meta, required String notes}) =>
      showDialog<List<EchangeQa>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DialogueQa(projet: projet, nom: nom, meta: meta, notes: notes),
      );

  @override
  State<DialogueQa> createState() => _DialogueQaState();
}

class _DialogueQaState extends State<DialogueQa> {
  final _question = TextEditingController();
  final _situation = TextEditingController();
  final _defilement = ScrollController();
  final List<EchangeQa> _echanges = [];
  StreamSubscription<String>? _flux;
  String? _extraits;
  bool _enCours = false;
  bool _chargement = false;
  String? _erreur;

  @override
  void dispose() {
    _flux?.cancel();
    if (_enCours) AssistantIa.instance.arreter();
    _question.dispose();
    _situation.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _enBas() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_defilement.hasClients) _defilement.jumpTo(_defilement.position.maxScrollExtent);
      });

  Future<void> _poser([String? texte]) async {
    final q = (texte ?? _question.text).trim();
    if (q.isEmpty || _enCours) return;
    _question.clear();
    final echange = EchangeQa(q, '');
    setState(() {
      _erreur = null;
      _enCours = true;
      _chargement = !AssistantIa.instance.enLigne && AssistantIa.instance.modele == null;
      _echanges.add(echange);
    });
    _enBas();
    try {
      _extraits ??= await extraitsPourFiche(widget.projet, widget.nom, _placeExtraits(reponse: 2500));
      final messages = consigneQa(
        nom: widget.nom,
        fiche: widget.meta,
        notes: widget.notes,
        extraits: _extraits!,
        situation: _situation.text,
        historique: _echanges.sublist(0, _echanges.length - 1),
        question: q,
      );
      final fini = Completer<void>();
      _flux = AssistantIa.instance.generer(messages, maxJetons: 600, temperature: 0.8).listen(
        (t) {
          if (!mounted) return;
          setState(() {
            _chargement = false;
            echange.reponse = (echange.reponse + t).replaceFirst(RegExp(r'^\s+'), '');
          });
          _enBas();
        },
        onError: (Object e) {
          if (!fini.isCompleted) fini.completeError(e);
        },
        onDone: () {
          if (!fini.isCompleted) fini.complete();
        },
        cancelOnError: true,
      );
      await fini.future;
      echange.reponse = echange.reponse.trim();
      if (echange.reponse.isEmpty) _echanges.remove(echange);
    } catch (e) {
      _echanges.remove(echange);
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) {
        setState(() {
          _enCours = false;
          _chargement = false;
        });
      }
    }
  }

  Future<void> _fermer() async {
    if (_enCours) {
      AssistantIa.instance.arreter();
      await _flux?.cancel();
    }
    final echanges = _echanges.where((e) => e.reponse.trim().isNotEmpty).toList();
    if (echanges.isEmpty) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (!mounted) return;
    final garder = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Garder ces Q&A ?'),
        content: Text(
          '${echanges.length == 1 ? 'La question et sa réponse peuvent' : 'Les ${echanges.length} questions et leurs réponses peuvent'} '
          'être enregistrées dans la fiche de ${widget.nom}. Sinon, elles seront oubliées.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Continuer la discussion')),
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Oublier')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Enregistrer dans la fiche')),
        ],
      ),
    );
    if (garder == null || !mounted) return;
    Navigator.of(context).pop(garder ? echanges : null);
  }

  Widget _bulle(ThemeData theme, String texte, {required bool auteur}) => Align(
        alignment: auteur ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: auteur ? theme.colorScheme.primaryContainer : theme.colorScheme.surface,
              border: auteur ? null : Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(texte, style: theme.textTheme.bodyMedium),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aucunModele = _erreur != null && !AssistantIa.instance.enLigne && AssistantIa.instance.choisi == null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _fermer();
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 16, 8, 0),
        title: Row(children: [
          const Icon(Icons.forum_outlined),
          const SizedBox(width: 8),
          Expanded(child: Text('Q&A avec ${widget.nom}', overflow: TextOverflow.ellipsis)),
          IconButton(tooltip: 'Fermer', icon: const Icon(Icons.close), onPressed: _fermer),
        ]),
        content: SizedBox(
          width: 640,
          height: 520,
          child: Column(children: [
            TextField(
              controller: _situation,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.theater_comedy_outlined),
                labelText: 'Situation (facultatif)',
                hintText: 'Ex. : le soir, dans son atelier, après la visite de sa tante',
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _echanges.isEmpty
                  ? Center(
                      child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                        for (final q in questionsQa) ActionChip(label: Text(q), onPressed: () => _poser(q)),
                      ]),
                    )
                  : ListView(controller: _defilement, children: [
                      for (final e in _echanges) ...[
                        _bulle(theme, e.question, auteur: true),
                        if (e.reponse.isNotEmpty) _bulle(theme, e.reponse, auteur: false),
                      ],
                      if (_chargement)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text('Chargement du modèle en mémoire…', style: theme.textTheme.bodySmall),
                        )
                      else if (_enCours && _echanges.last.reponse.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(8),
                          child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                        ),
                    ]),
            ),
            if (_erreur != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error))),
                  if (aucunModele)
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        EcranReglages.ouvrir(context, onglet: OngletReglages.assistant);
                      },
                      child: const Text("Réglages de l'assistant"),
                    ),
                ]),
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _question,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _poser(),
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: 'Posez votre question à ${nomSansPrecision(widget.nom)}…',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _enCours
                  ? IconButton.outlined(tooltip: 'Arrêter', icon: const Icon(Icons.stop), onPressed: AssistantIa.instance.arreter)
                  : IconButton.filled(tooltip: 'Envoyer', icon: const Icon(Icons.send), onPressed: _poser),
            ]),
          ]),
        ),
      ),
    );
  }
}
