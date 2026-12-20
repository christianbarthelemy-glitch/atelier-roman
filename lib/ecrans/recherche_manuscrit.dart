// Rechercher et remplacer dans tout le manuscrit : toutes les scènes, dans l'ordre
// de lecture. Un clic sur un passage ouvre sa scène, l'occurrence sélectionnée.
// « Tout remplacer » modifie les fichiers ; une copie de chaque scène modifiée est
// gardée dans le dossier de l'application (versions-ecartees), hors synchronisation.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../conflits.dart' show dossierVersionsEcartees;
import '../instantanes.dart';
import '../markdown.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';

/// Ce que l'on cherche, avec les mêmes options que la recherche de l'éditeur.
class RequeteRecherche {
  RequeteRecherche({this.texte = '', this.remplacement = '', this.casse = false, this.motEntier = false});
  String texte;
  String remplacement;
  bool casse;
  bool motEntier;

  RegExp? get motif {
    if (texte.isEmpty) return null;
    final e = RegExp.escape(texte);
    return RegExp(motEntier ? '(?<![\\p{L}\\p{N}])$e(?![\\p{L}\\p{N}])' : e, caseSensitive: casse, unicode: true);
  }
}

/// Une scène où le texte apparaît.
class ResultatScene {
  ResultatScene(this.chemin, this.lieu, this.extraits, this.nombre);
  final String chemin;

  /// « Chapitre 3. Le phare › La tempête ».
  final String lieu;

  /// Passages : avant, trouvé, après.
  final List<(String, String, String)> extraits;
  final int nombre;
}

/// Texte d'une scène tel qu'affiché dans l'éditeur (sans la syntaxe Markdown).
String texteDeScene(String corps) {
  final b = StringBuffer();
  for (final op in markdownVersDelta(corps)) {
    final i = op['insert'];
    b.write(i is String ? i : ' ');
  }
  return b.toString();
}

/// Remplace dans le texte des opérations Delta (pas dans les notes ni les images) ;
/// renvoie les opérations modifiées et le nombre de remplacements.
(List<Map<String, dynamic>>, int) remplacerDansDelta(List<Map<String, dynamic>> ops, RegExp motif, String par) {
  var n = 0;
  final sortie = <Map<String, dynamic>>[];
  for (final op in ops) {
    final i = op['insert'];
    if (i is String && motif.hasMatch(i)) {
      final nouveau = i.replaceAllMapped(motif, (m) {
        if (m.end == m.start) return m[0]!;
        n++;
        return par;
      });
      if (nouveau.isEmpty) continue;
      sortie.add({...op, 'insert': nouveau});
    } else {
      sortie.add(op);
    }
  }
  return (sortie, n);
}

/// Résultat de la fenêtre : la scène à ouvrir (et le texte à y sélectionner), si des
/// fichiers ont été modifiés, et si l'auteur est revenu à la recherche dans la scène.
typedef ResultatRechercheManuscrit = ({String? scene, String? texte, bool modifie, bool versScene});

/// Fenêtre de recherche dans le manuscrit. Avec [depuisScene] (ouverte depuis l'éditeur),
/// le choix « Cette scène / Tout le manuscrit » est proposé, comme dans la barre de l'éditeur.
Future<ResultatRechercheManuscrit> rechercherDansManuscrit(
  BuildContext context, {
  required ProjetInfo projet,
  required RequeteRecherche requete,
  required bool sansScenes,
  bool depuisScene = false,
}) async {
  final r = await showDialog<ResultatRechercheManuscrit>(
    context: context,
    builder: (_) => _Recherche(projet: projet, requete: requete, sansScenes: sansScenes, depuisScene: depuisScene),
  );
  return r ?? (scene: null, texte: null, modifie: false, versScene: false);
}

/// Choix de la portée de la recherche, commun à la barre de l'éditeur et à la fenêtre
/// du manuscrit. Le choix est retenu (Ctrl+F ouvre ensuite la même recherche).
class ChoixPortee extends StatelessWidget {
  const ChoixPortee({super.key, required this.manuscrit, required this.onChoix});
  final bool manuscrit;
  final ValueChanged<bool> onChoix;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        segments: const [
          ButtonSegment(value: false, label: Text('Scène'), tooltip: 'Chercher dans la scène ouverte'),
          ButtonSegment(value: true, label: Text('Manuscrit'), tooltip: 'Chercher dans tout le manuscrit (Ctrl+Maj+F)'),
        ],
        selected: {manuscrit},
        onSelectionChanged: (s) {
          Reglages.instance.modifier((r) => r.rechercheManuscrit = s.first);
          onChoix(s.first);
        },
      );
}

class _Recherche extends StatefulWidget {
  const _Recherche({required this.projet, required this.requete, required this.sansScenes, required this.depuisScene});
  final ProjetInfo projet;
  final RequeteRecherche requete;
  final bool sansScenes;
  final bool depuisScene;

  @override
  State<_Recherche> createState() => _RechercheState();
}

class _RechercheState extends State<_Recherche> {
  late final _texte = TextEditingController(text: widget.requete.texte);
  late final _remplacement = TextEditingController(text: widget.requete.remplacement);

  /// Scènes dans l'ordre de lecture : (chemin, lieu, corps).
  List<(String, String, String)>? _scenes;
  List<ResultatScene> _resultats = const [];
  bool _modifie = false;
  bool _enCours = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _texte.dispose();
    _remplacement.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final scenes = <(String, String, String)>[];
    final chapitres = widget.projet.chapitres;
    for (var i = 0; i < chapitres.length; i++) {
      final c = chapitres[i];
      for (final s in c.scenes) {
        try {
          final d = await lireDocument(racine: widget.projet.racine, chemin: s.chemin);
          final lieu = 'Chapitre ${i + 1}. ${c.titre}${widget.sansScenes && c.scenes.length <= 1 ? '' : ' › ${s.titre}'}';
          scenes.add((s.chemin, lieu, d.corps));
        } catch (_) {}
      }
    }
    if (!mounted) return;
    setState(() => _scenes = scenes);
    _chercher();
  }

  void _chercher() {
    final scenes = _scenes;
    if (scenes == null) return;
    widget.requete
      ..texte = _texte.text
      ..remplacement = _remplacement.text;
    final motif = widget.requete.motif;
    final resultats = <ResultatScene>[];
    if (motif != null) {
      for (final (chemin, lieu, corps) in scenes) {
        final t = texteDeScene(corps);
        final trouves = motif.allMatches(t).where((m) => m.end > m.start).toList();
        if (trouves.isEmpty) continue;
        String propre(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
        final extraits = [
          for (final m in trouves.take(5))
            (
              propre(t.substring((m.start - 50).clamp(0, t.length), m.start)).trimLeft(),
              m[0]!,
              propre(t.substring(m.end, (m.end + 60).clamp(0, t.length))).trimRight(),
            ),
        ];
        resultats.add(ResultatScene(chemin, lieu, extraits, trouves.length));
      }
    }
    setState(() {
      _resultats = resultats;
      _message = null;
    });
  }

  int get _total => _resultats.fold(0, (n, r) => n + r.nombre);

  Future<void> _toutRemplacer() async {
    final motif = widget.requete.motif;
    if (motif == null || _resultats.isEmpty) return;
    final par = _remplacement.text;
    final total = _total;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tout remplacer dans le manuscrit ?'),
        content: SizedBox(
          width: 440,
          child: Text(
            '« ${_texte.text} » → « ${par.isEmpty ? '(rien)' : par} » : $total occurrence${total > 1 ? 's' : ''} '
            'dans ${_resultats.length} scène${_resultats.length > 1 ? 's' : ''}.\n\n'
            'Ctrl+Z ne pourra pas l\'annuler, mais un instantané de chaque scène est pris avant le remplacement '
            '(bouton Instantanés de l\'éditeur, pour comparer et restaurer).',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tout remplacer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _enCours = true);
    var n = 0;
    var scenesModifiees = 0;
    final sep = Platform.pathSeparator;
    final t = DateTime.now();
    String d2(int v) => v.toString().padLeft(2, '0');
    final copie = '${(await dossierVersionsEcartees()).path}$sep${t.year}-${d2(t.month)}-${d2(t.day)}${sep}remplacements-'
        '${d2(t.hour)}h${d2(t.minute)}${d2(t.second)}';
    final scenes = [...?_scenes];
    try {
      for (var i = 0; i < scenes.length; i++) {
        final (chemin, lieu, _) = scenes[i];
        if (!_resultats.any((r) => r.chemin == chemin)) continue;
        final doc = await lireDocument(racine: widget.projet.racine, chemin: chemin);
        final (ops, k) = remplacerDansDelta(markdownVersDelta(doc.corps), motif, par);
        if (k == 0) continue;
        final corps = deltaVersMarkdown(ops);
        final source = File('${widget.projet.racine}$sep${chemin.replaceAll('/', sep)}');
        final sauvegarde = File('$copie$sep${chemin.replaceAll('/', sep)}');
        await sauvegarde.parent.create(recursive: true);
        await source.copy(sauvegarde.path);
        await prendreInstantane(widget.projet.racine, chemin, doc.corps, note: 'Avant « ${_texte.text} » → « $par »', auto: true);
        await ecrireDocument(racine: widget.projet.racine, chemin: chemin, metaJson: doc.metaJson, corps: corps);
        scenes[i] = (chemin, lieu, corps);
        n += k;
        scenesModifiees++;
      }
      _message = '$n remplacement${n > 1 ? 's' : ''} dans $scenesModifiees scène${scenesModifiees > 1 ? 's' : ''}.';
      if (n < total) {
        _message = '${_message!} ${total - n} occurrence${total - n > 1 ? 's' : ''} à cheval sur une mise en forme '
            '(un mot à moitié en gras…) : à remplacer dans la scène.';
      }
    } catch (e) {
      _message = 'Erreur : $e';
    }
    if (!mounted) return;
    final message = _message;
    setState(() {
      _enCours = false;
      _modifie = _modifie || n > 0;
      _scenes = scenes;
    });
    _chercher();
    setState(() => _message = message);
  }

  void _fermer({String? scene, String? texte, bool versScene = false}) {
    widget.requete
      ..texte = _texte.text
      ..remplacement = _remplacement.text;
    Navigator.of(context).pop((scene: scene, texte: texte, modifie: _modifie, versScene: versScene));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = widget.requete;
    Widget option(String libelle, String aide, bool valeur, ValueChanged<bool> changer) => Tooltip(
          message: aide,
          child: FilterChip(
            label: Text(libelle),
            selected: valeur,
            visualDensity: VisualDensity.compact,
            onSelected: (v) {
              setState(() => changer(v));
              _chercher();
            },
          ),
        );
    final total = _total;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (fait, _) {
        if (!fait) _fermer();
      },
      child: AlertDialog(
        title: Row(children: [
          const Expanded(child: Text('Rechercher dans tout le manuscrit')),
          if (widget.depuisScene) ChoixPortee(manuscrit: true, onChoix: (m) {
            if (!m) _fermer(versScene: true);
          }),
        ]),
        content: SizedBox(
          width: 680,
          height: 520,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _texte,
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Rechercher',
                prefixIcon: Icon(Icons.search, size: 20),
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => _chercher(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _remplacement,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Remplacer par',
                prefixIcon: Icon(Icons.find_replace, size: 20),
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => q.remplacement = _remplacement.text,
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              option('Aa', 'Respecter les majuscules', q.casse, (v) => q.casse = v),
              option('Mot entier', 'Mots entiers seulement', q.motEntier, (v) => q.motEntier = v),
              if (_scenes != null && _texte.text.isNotEmpty)
                Text(
                  total == 0
                      ? 'Aucun résultat'
                      : '$total occurrence${total > 1 ? 's' : ''} dans ${_resultats.length} scène${_resultats.length > 1 ? 's' : ''}',
                  style: theme.textTheme.bodyMedium,
                ),
            ]),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_message!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary)),
              ),
            const Divider(height: 20),
            Expanded(
              child: _scenes == null || _enCours
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(children: [
                      for (final r in _resultats) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 2),
                          child: Text(
                            '${r.lieu}  (${r.nombre})',
                            style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                          ),
                        ),
                        for (final (avant, trouve, apres) in r.extraits)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _fermer(scene: r.chemin, texte: trouve),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(text: avant.isEmpty ? '' : '…$avant'),
                                  TextSpan(
                                    text: trouve,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      backgroundColor: theme.colorScheme.tertiaryContainer,
                                    ),
                                  ),
                                  TextSpan(text: apres.isEmpty ? '' : '$apres…'),
                                ]),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        if (r.nombre > r.extraits.length)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text('et ${r.nombre - r.extraits.length} autre${r.nombre - r.extraits.length > 1 ? 's' : ''}…',
                                style: theme.textTheme.bodySmall),
                          ),
                      ],
                    ]),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => _fermer(), child: const Text('Fermer')),
          FilledButton.icon(
            onPressed: _enCours || _resultats.isEmpty ? null : _toutRemplacer,
            icon: const Icon(Icons.find_replace),
            label: Text(total > 0 ? 'Tout remplacer ($total)' : 'Tout remplacer'),
          ),
        ],
      ),
    );
  }
}

/// Pour les essais : remplace dans le corps Markdown d'une scène.
String remplacerDansCorps(String corps, RegExp motif, String par) =>
    deltaVersMarkdown(remplacerDansDelta(markdownVersDelta(corps), motif, par).$1);

