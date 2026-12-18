// Écran « Analyse du manuscrit », en quatre onglets : Volumes (par chapitre ou
// par scène, répartition dialogues / action / narration / description), Style
// (sans IA), Relecture par l'IA, et Historique des analyses conservées.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analyse.dart';
import '../src/rust/api/projet.dart';
import 'onglet_historique.dart';
import 'onglet_lisibilite.dart';
import 'onglet_presence.dart';
import 'onglet_relecture.dart';
import 'onglet_style.dart';

class EcranAnalyse extends StatefulWidget {
  const EcranAnalyse({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  @override
  State<EcranAnalyse> createState() => _EcranAnalyseState();
}

/// Onglet ouvert, retenu pendant la session (on revient au même après être allé à un passage).
var _ongletAnalyse = 0;

class _EcranAnalyseState extends State<EcranAnalyse> with SingleTickerProviderStateMixin {
  late final TabController _onglets = TabController(length: 6, vsync: this, initialIndex: _ongletAnalyse)
    ..addListener(() => setState(() => _ongletAnalyse = _onglets.index));
  final _historique = GlobalKey<OngletHistoriqueState>();

  @override
  void dispose() {
    _onglets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void conservee() => _historique.currentState?.recharger();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Text('Analyse', style: theme.textTheme.headlineSmall),
      ),
      TabBar(
        controller: _onglets,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: const [
          Tab(text: 'Volumes'),
          Tab(text: 'Style'),
          Tab(text: 'Lisibilité'),
          Tab(text: 'Personnages'),
          Tab(text: 'Relecture par l’IA'),
          Tab(text: 'Historique'),
        ],
      ),
      Expanded(
        child: IndexedStack(index: _onglets.index, children: [
          OngletVolumes(projet: widget.projet, onOuvrirScene: widget.onOuvrirScene),
          OngletStyle(projet: widget.projet, onOuvrirScene: widget.onOuvrirScene, onConservee: conservee),
          OngletLisibilite(projet: widget.projet, onOuvrirScene: widget.onOuvrirScene),
          OngletPresence(projet: widget.projet, onOuvrirScene: widget.onOuvrirScene),
          OngletRelecture(projet: widget.projet, onOuvrirScene: widget.onOuvrirScene, onConservee: conservee),
          OngletHistorique(key: _historique, projet: widget.projet, onOuvrirScene: widget.onOuvrirScene),
        ]),
      ),
    ]);
  }
}

const couleursCategories = {
  Categorie.dialogues: Color(0xFF3F7F8C),
  Categorie.action: Color(0xFFC8553D),
  Categorie.narration: Color(0xFFB8B08D),
  Categorie.description: Color(0xFFE0A458),
};

class _Element {
  _Element(this.etiquette, this.titre, this.premiereScene, this.repartition);
  final String etiquette; // « C1 », « 1.2 »
  final String titre;
  final String? premiereScene;
  final Repartition repartition;
}

class OngletVolumes extends StatefulWidget {
  const OngletVolumes({super.key, required this.projet, required this.onOuvrirScene});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;

  @override
  State<OngletVolumes> createState() => _OngletVolumesState();
}

class _OngletVolumesState extends State<OngletVolumes> {
  List<_Element>? _chapitres;
  List<_Element>? _scenes;
  String? _erreur;
  bool _parScene = false;
  bool _enSignes = false;
  bool _repartition = true;
  int? _choisi;

  @override
  void initState() {
    super.initState();
    _analyser();
  }

  Future<void> _analyser() async {
    try {
      final chapitres = <_Element>[];
      final scenes = <_Element>[];
      final racine = widget.projet.racine;
      for (var i = 0; i < widget.projet.chapitres.length; i++) {
        final chap = widget.projet.chapitres[i];
        final rChap = Repartition();
        for (var j = 0; j < chap.scenes.length; j++) {
          final sc = chap.scenes[j];
          final doc = await lireDocument(racine: racine, chemin: sc.chemin);
          final r = analyserTexte(doc.corps);
          rChap.ajouter(r);
          scenes.add(_Element('${i + 1}.${j + 1}', sc.titre, sc.chemin, r));
        }
        chapitres.add(_Element('C${i + 1}', chap.titre, chap.scenes.firstOrNull?.chemin, rChap));
      }
      if (mounted) {
        setState(() {
          _chapitres = chapitres;
          _scenes = scenes;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  String _nombre(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return b.toString();
  }

  String get _unite => _enSignes ? 'signes' : 'mots';

  Widget _tuile(BuildContext context, IconData icone, String titre, String valeur, {String? detail}) {
    final theme = Theme.of(context);
    return Container(
      width: 220,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icone, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(titre, style: theme.textTheme.labelMedium),
        ]),
        const SizedBox(height: 6),
        Text(valeur, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        if (detail != null) Text(detail, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  Widget _legende(BuildContext context) => Wrap(spacing: 16, runSpacing: 6, children: [
        for (final c in Categorie.values)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: couleursCategories[c], borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 6),
            Text(c.libelle, style: Theme.of(context).textTheme.bodySmall),
          ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 18, child: CustomPaint(painter: _Tirets(Theme.of(context).colorScheme.outline), size: const Size(18, 2))),
          const SizedBox(width: 6),
          Text('Moyenne', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ]);

  Widget _barreRepartition(Repartition r, double largeur) {
    final total = r.total(enSignes: _enSignes);
    if (total == 0) return SizedBox(width: largeur, height: 10);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: largeur,
        height: 10,
        child: Row(children: [
          for (final c in Categorie.values)
            if (r.de(c, enSignes: _enSignes) > 0)
              Expanded(
                flex: r.de(c, enSignes: _enSignes),
                child: Container(color: couleursCategories[c]),
              ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    final elements = _parScene ? _scenes : _chapitres;
    if (elements == null) return const Center(child: CircularProgressIndicator());

    final valeurs = [for (final e in elements) e.repartition.total(enSignes: _enSignes)];
    final total = valeurs.fold(0, (a, b) => a + b);
    final moyenne = elements.isEmpty ? 0.0 : total / elements.length;
    final iMax = valeurs.isEmpty ? -1 : valeurs.indexOf(valeurs.reduce(math.max));
    final global = Repartition();
    for (final e in elements) {
      global.ajouter(e.repartition);
    }
    final partDialogues = total == 0 ? 0 : (100 * global.de(Categorie.dialogues, enSignes: _enSignes) / total).round();
    final choisi = _choisi != null && _choisi! < elements.length ? _choisi : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Chapitres'), icon: Icon(Icons.menu_book_outlined)),
              ButtonSegment(value: true, label: Text('Scènes'), icon: Icon(Icons.view_agenda_outlined)),
            ],
            selected: {_parScene},
            onSelectionChanged: (s) => setState(() {
              _parScene = s.first;
              _choisi = null;
            }),
          ),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Mots')), ButtonSegment(value: true, label: Text('Signes'))],
            selected: {_enSignes},
            onSelectionChanged: (s) => setState(() => _enSignes = s.first),
          ),
          FilterChip(
            label: const Text('Répartition'),
            selected: _repartition,
            onSelected: (v) => setState(() => _repartition = v),
          ),
          IconButton(
            tooltip: 'Recalculer',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _chapitres = null;
                _scenes = null;
              });
              _analyser();
            },
          ),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: [
          _tuile(context, Icons.functions, 'Total', '${_nombre(total)} $_unite'),
          _tuile(context, Icons.horizontal_rule, _parScene ? 'Moyenne par scène' : 'Moyenne par chapitre',
              '${_nombre(moyenne.round())} $_unite'),
          _tuile(context, Icons.vertical_align_top, 'Le plus long',
              iMax < 0 ? '—' : '${_nombre(valeurs[iMax])} $_unite',
              detail: iMax < 0 ? null : '${elements[iMax].etiquette} · ${elements[iMax].titre}'),
          _tuile(context, Icons.forum_outlined, 'Part des dialogues', '$partDialogues %'),
        ]),
        const SizedBox(height: 20),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_repartition) _legende(context),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, c) {
                final largeur = math.max(c.maxWidth, elements.length * 44.0 + 48);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: GestureDetector(
                    onTapUp: (d) {
                      final i = _Graphique.indexA(d.localPosition.dx, largeur, elements.length);
                      if (i != null) setState(() => _choisi = i == _choisi ? null : i);
                    },
                    child: CustomPaint(
                      size: Size(largeur, 260),
                      painter: _Graphique(
                        elements: elements,
                        enSignes: _enSignes,
                        repartition: _repartition,
                        moyenne: moyenne,
                        choisi: choisi,
                        couleurUnie: theme.colorScheme.primary,
                        couleurTexte: theme.colorScheme.onSurfaceVariant,
                        couleurGrille: theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                );
              }),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        Text(_parScene ? 'Scènes' : 'Chapitres', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (var i = 0; i < elements.length; i++) _ligne(context, i, elements[i], valeurs[i], total, moyenne, i == choisi),
        const SizedBox(height: 24),
        _explication(context),
      ],
    );
  }

  Widget _ligne(BuildContext context, int i, _Element e, int valeur, int total, double moyenne, bool choisi) {
    final theme = Theme.of(context);
    final ecart = moyenne == 0 ? 0 : ((valeur - moyenne) / moyenne * 100).round();
    final r = e.repartition;
    final t = r.total(enSignes: _enSignes);
    String pct(Categorie c) => t == 0 ? '0 %' : '${(100 * r.de(c, enSignes: _enSignes) / t).round()} %';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: choisi ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _choisi = choisi ? null : i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 44, child: Text(e.etiquette, style: theme.textTheme.labelLarge)),
              Expanded(child: Text(e.titre, style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
              Text('${_nombre(valeur)} $_unite', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              SizedBox(
                width: 140,
                child: Text(
                  '${ecart >= 0 ? '+' : ''}$ecart % / moyenne',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: ecart.abs() >= 40 ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (e.premiereScene != null)
                IconButton(
                  tooltip: _parScene ? 'Ouvrir la scène' : 'Ouvrir le chapitre',
                  icon: const Icon(Icons.edit_note),
                  onPressed: () => widget.onOuvrirScene(e.premiereScene!),
                ),
            ]),
            if (_repartition) ...[
              const SizedBox(height: 6),
              Row(children: [
                const SizedBox(width: 44),
                Expanded(child: LayoutBuilder(builder: (context, c) => _barreRepartition(r, c.maxWidth))),
                const SizedBox(width: 8),
              ]),
              if (choisi) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 44),
                  child: Wrap(spacing: 14, children: [
                    Text(total == 0 ? '' : '${(100 * valeur / total).toStringAsFixed(1)} % du total',
                        style: theme.textTheme.bodySmall),
                    for (final c in Categorie.values) Text('${c.libelle} ${pct(c)}', style: theme.textTheme.bodySmall),
                  ]),
                ),
              ],
            ],
          ]),
        ),
      ),
    );
  }

  Widget _explication(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.info_outline, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text('Comment la répartition est-elle estimée ?', style: theme.textTheme.titleSmall),
        ]),
        const SizedBox(height: 8),
        Text(
          "C'est une estimation instantanée, calculée à partir de la ponctuation et de la longueur des phrases "
          '(sans intelligence artificielle) :\n'
          '• Dialogues : paragraphes qui commencent par un tiret, et passages entre « guillemets ».\n'
          '• Action : phrases courtes, de moins de $seuilAction mots, hors dialogues.\n'
          '• Narration : phrases de $seuilAction à $seuilDescription mots.\n'
          '• Description : phrases amples, de plus de $seuilDescription mots.\n'
          'Les signes comptent les espaces. Les images et les séparateurs de scène ne comptent pas.',
          style: theme.textTheme.bodySmall,
        ),
      ]),
    );
  }
}

class _Tirets extends CustomPainter {
  _Tirets(this.couleur);
  final Color couleur;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = couleur
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + 3, size.width), size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(_Tirets old) => old.couleur != couleur;
}

/// Histogramme empilé : une barre par chapitre ou par scène.
class _Graphique extends CustomPainter {
  _Graphique({
    required this.elements,
    required this.enSignes,
    required this.repartition,
    required this.moyenne,
    required this.choisi,
    required this.couleurUnie,
    required this.couleurTexte,
    required this.couleurGrille,
  });

  final List<_Element> elements;
  final bool enSignes;
  final bool repartition;
  final double moyenne;
  final int? choisi;
  final Color couleurUnie;
  final Color couleurTexte;
  final Color couleurGrille;

  static const double gauche = 48;
  static const double bas = 24;
  static const double haut = 8;

  static int? indexA(double x, double largeur, int n) {
    if (n == 0 || x < gauche) return null;
    final pas = (largeur - gauche) / n;
    final i = ((x - gauche) / pas).floor();
    return i >= 0 && i < n ? i : null;
  }

  TextPainter _texte(String t, double taille) =>
      TextPainter(text: TextSpan(text: t, style: TextStyle(color: couleurTexte, fontSize: taille)), textDirection: TextDirection.ltr)
        ..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final n = elements.length;
    final valeurs = [for (final e in elements) e.repartition.total(enSignes: enSignes)];
    final maxi = math.max(1, valeurs.fold(0, math.max)).toDouble();
    final hZone = size.height - bas - haut;
    double y(double v) => haut + hZone * (1 - v / maxi);

    // Graduations.
    final grille = Paint()
      ..color = couleurGrille.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var k = 0; k <= 4; k++) {
      final v = maxi * k / 4;
      final yy = y(v);
      canvas.drawLine(Offset(gauche, yy), Offset(size.width, yy), grille);
      final etiquette = v >= 1000 ? '${(v / 1000).toStringAsFixed(1)} k' : v.round().toString();
      final tp = _texte(etiquette, 10);
      tp.paint(canvas, Offset(gauche - tp.width - 6, yy - tp.height / 2));
    }
    if (n == 0) return;

    final pas = (size.width - gauche) / n;
    final largeurBarre = math.min(56.0, pas * 0.6);
    for (var i = 0; i < n; i++) {
      final cx = gauche + pas * (i + 0.5);
      final x0 = cx - largeurBarre / 2;
      if (i == choisi) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(gauche + pas * i + 2, haut, pas - 4, hZone), const Radius.circular(8)),
          Paint()..color = couleurGrille.withValues(alpha: 0.35),
        );
      }
      final r = elements[i].repartition;
      final rect = Rect.fromLTRB(x0, y(valeurs[i].toDouble()), x0 + largeurBarre, y(0));
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndCorners(rect, topLeft: const Radius.circular(5), topRight: const Radius.circular(5)));
      if (repartition) {
        var base = 0.0;
        for (final c in Categorie.values.reversed) {
          final v = r.de(c, enSignes: enSignes).toDouble();
          if (v == 0) continue;
          canvas.drawRect(Rect.fromLTRB(x0, y(base + v), x0 + largeurBarre, y(base)), Paint()..color = couleursCategories[c]!);
          base += v;
        }
      } else {
        canvas.drawRect(rect, Paint()..color = couleurUnie.withValues(alpha: 0.75));
      }
      canvas.restore();
      final tp = _texte(elements[i].etiquette, 11);
      tp.paint(canvas, Offset(cx - tp.width / 2, size.height - bas + 6));
    }

    // Moyenne en pointillés.
    final ym = y(moyenne);
    final tirets = Paint()
      ..color = couleurTexte
      ..strokeWidth = 1.2;
    for (var x = gauche; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, ym), Offset(math.min(x + 4, size.width), ym), tirets);
    }
  }

  @override
  bool shouldRepaint(_Graphique old) => true;
}
