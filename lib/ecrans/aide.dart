// Aide : guide utilisateur (assets/guide.md) et « À propos » (version, licences).
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'liste_centree.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class EcranAide extends StatelessWidget {
  const EcranAide({super.key, this.ongletInitial = 0});
  final int ongletInitial;

  static Future<void> ouvrir(BuildContext context, {bool aPropos = false}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => EcranAide(ongletInitial: aPropos ? 1 : 0)));

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: ongletInitial,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Aide'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.menu_book_outlined), text: 'Guide utilisateur'),
              Tab(icon: Icon(Icons.info_outline), text: 'À propos'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Guide(), _APropos()]),
      ),
    );
  }
}

Future<void> _ouvrirLien(String? url) async {
  if (url == null) return;
  final u = Uri.tryParse(url);
  if (u != null && (u.scheme == 'https' || u.scheme == 'http')) await launchUrl(u);
}

/// Une partie du guide : un titre « ## » ou « ### » et son texte.
class PartieGuide {
  PartieGuide(this.niveau, this.titre, this.texte, this.parent);
  final int niveau;
  final String titre;
  final String texte;

  /// Titre de la partie « ## » qui contient cette sous-partie.
  final String? parent;
  final cle = GlobalKey();
}

/// Découpe le guide en parties, à chaque titre de niveau 2 ou 3.
List<PartieGuide> decouperGuide(String guide) {
  // Fins de ligne Windows (\r\n) : sans cela, aucun titre n'est reconnu.
  guide = guide.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final parties = <PartieGuide>[];
  var niveau = 1;
  var titre = '';
  String? parent;
  String? parentCourant;
  final lignes = <String>[];
  void fermer() {
    if (lignes.join().trim().isNotEmpty || titre.isNotEmpty) {
      parties.add(PartieGuide(niveau, titre, lignes.join('\n').trim(), parent));
    }
    lignes.clear();
  }

  for (final l in guide.split('\n')) {
    final m = RegExp(r'^(#{1,3}) (.+)$').firstMatch(l);
    if (m != null && m[1]!.length >= 2) {
      fermer();
      niveau = m[1]!.length;
      titre = m[2]!.trim();
      if (niveau == 2) parentCourant = titre;
      parent = niveau == 3 ? parentCourant : null;
    }
    lignes.add(l);
  }
  fermer();
  return parties;
}

/// Minuscules sans accents, caractère pour caractère (les positions ne bougent pas).
String normaliserRecherche(String s) {
  const avec = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ’';
  const sans = "aaaaaaceeeeiiiinooooouuuuyyoa'";
  final b = StringBuffer();
  for (final c in s.split('')) {
    final m = c.toLowerCase();
    final i = avec.indexOf(m);
    b.write(i < 0 ? (m.length == c.length ? m : c) : sans[i]);
  }
  return b.toString();
}

/// Termes d'une recherche dans le guide, normalisés : chaque mot d'au moins 2 lettres,
/// et chaque expression entre guillemets ("…", « … » ou “…”) gardée entière.
/// Un guillemet non refermé prend le reste de la saisie comme expression.
List<String> termesRecherche(String saisie) {
  final termes = <String>[];
  void mots(String s) =>
      termes.addAll(normaliserRecherche(s).split(RegExp(r'\s+')).where((m) => m.length >= 2));
  final guillemets = RegExp(r'["«“]([^"»”]*)(["»”]|$)');
  var pos = 0;
  for (final m in guillemets.allMatches(saisie)) {
    mots(saisie.substring(pos, m.start));
    final expression = normaliserRecherche(m[1]!).trim().replaceAll(RegExp(r'[\s\u00a0\u202f]+'), ' ');
    if (expression.length >= 2) termes.add(expression);
    pos = m.end;
  }
  mots(saisie.substring(pos));
  return termes;
}

/// Texte normalisé pour la recherche, espaces (dont insécables et retours à la ligne)
/// ramenées à des espaces simples, une par une : les positions ne bougent pas.
String _espacesSimples(String s) => s.replaceAll(RegExp(r'[\s\u00a0\u202f]'), ' ');

/// Vrai si le texte contient tous les termes (mots et expressions) cherchés.
bool contientTermes(String texte, List<String> termes) {
  if (termes.isEmpty) return true;
  final n = _espacesSimples(normaliserRecherche(texte)).replaceAll(RegExp(' {2,}'), ' ');
  return termes.every(n.contains);
}

const _debutMarque = '\uE000';
const _finMarque = '\uE001';

/// Encadre les mots cherchés pour les surligner, sauf dans les lignes d'images
/// et les adresses de liens.
String marquerRecherche(String texte, List<String> mots) {
  if (mots.isEmpty) return texte;
  return texte.split('\n').map((ligne) {
    if (ligne.trimLeft().startsWith('![') || ligne.contains('](')) return ligne;
    final n = _espacesSimples(normaliserRecherche(ligne));
    final plages = <(int, int)>[];
    for (final m in mots) {
      var i = n.indexOf(m);
      while (i >= 0) {
        plages.add((i, i + m.length));
        i = n.indexOf(m, i + m.length);
      }
    }
    if (plages.isEmpty) return ligne;
    plages.sort((a, b) => a.$1.compareTo(b.$1));
    final b = StringBuffer();
    var pos = 0;
    for (final (d, f) in plages) {
      if (d < pos) continue;
      b
        ..write(ligne.substring(pos, d))
        ..write(_debutMarque)
        ..write(ligne.substring(d, f))
        ..write(_finMarque);
      pos = f;
    }
    b.write(ligne.substring(pos));
    return b.toString();
  }).join('\n');
}

class _SyntaxeSurligne extends md.InlineSyntax {
  _SyntaxeSurligne() : super('$_debutMarque([^$_finMarque]*)$_finMarque');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('surligne', match[1]!));
    return true;
  }
}

class _ConstructeurSurligne extends MarkdownElementBuilder {
  _ConstructeurSurligne(this.couleur);
  final Color couleur;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) =>
      Text.rich(TextSpan(text: element.textContent, style: (parentStyle ?? preferredStyle)?.copyWith(backgroundColor: couleur) ??
          TextStyle(backgroundColor: couleur)));
}

class _Guide extends StatefulWidget {
  const _Guide();

  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> {
  late final Future<List<PartieGuide>> _parties =
      rootBundle.loadString('assets/guide.md').then(decouperGuide);
  final _recherche = TextEditingController();
  final _defilement = ScrollController();
  List<String> _mots = const [];

  @override
  void dispose() {
    _recherche.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _chercher(String t) {
    setState(() => _mots = termesRecherche(t));
    if (_defilement.hasClients) _defilement.jumpTo(0);
  }

  bool _correspond(PartieGuide p) {
    return contientTermes(p.texte, _mots);
  }

  Future<void> _allerA(PartieGuide p) async {
    if (_mots.isNotEmpty) {
      _recherche.clear();
      _chercher('');
      await WidgetsBinding.instance.endOfFrame;
    }
    final c = p.cle.currentContext;
    if (c != null && c.mounted) {
      await Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  /// Lien interne du guide (« #titre ») : va à la partie qui porte ce titre.
  void _lien(List<PartieGuide> parties, String? href) {
    if (href == null) return;
    if (!href.startsWith('#')) {
      _ouvrirLien(href);
      return;
    }
    final cible = normaliserRecherche(Uri.decodeComponent(href.substring(1))).replaceAll('-', ' ');
    for (final p in parties) {
      if (normaliserRecherche(p.titre).replaceAll(RegExp(r'[^a-z0-9 ]'), '').trim() == cible.trim()) {
        _allerA(p);
        return;
      }
    }
  }

  MarkdownStyleSheet _style(ThemeData theme) => MarkdownStyleSheet(
        a: TextStyle(color: theme.colorScheme.primary, decoration: TextDecoration.underline),
        code: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
        strong: const TextStyle(fontWeight: FontWeight.w700),
        em: const TextStyle(fontStyle: FontStyle.italic),
        h1: theme.textTheme.headlineMedium,
        h2: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary),
        h3: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        h4: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        h2Padding: const EdgeInsets.only(top: 16),
        h3Padding: const EdgeInsets.only(top: 8),
        p: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
        listBullet: theme.textTheme.bodyLarge,
        blockSpacing: 12,
        tableHead: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        tableBody: theme.textTheme.bodyLarge,
        tableColumnWidth: const FlexColumnWidth(),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        tableBorder: TableBorder.all(color: theme.colorScheme.outlineVariant),
        tableHeadAlign: TextAlign.left,
      );

  Widget _sommaire(ThemeData theme, List<PartieGuide> parties, {VoidCallback? apres}) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final p in parties)
            if (p.niveau >= 2)
              InkWell(
                onTap: () {
                  apres?.call();
                  _allerA(p);
                },
                child: Padding(
                  padding: EdgeInsets.fromLTRB(p.niveau == 2 ? 16 : 32, p.niveau == 2 ? 8 : 4, 12, p.niveau == 2 ? 4 : 4),
                  child: Text(
                    p.titre,
                    style: p.niveau == 2
                        ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.primary)
                        : theme.textTheme.bodyMedium,
                  ),
                ),
              ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<List<PartieGuide>>(
      future: _parties,
      builder: (context, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final parties = s.data!;
        final visibles = parties.where(_correspond).toList();
        final style = _style(theme);
        final surligne = theme.colorScheme.tertiaryContainer;
        return LayoutBuilder(builder: (context, c) {
          final large = c.maxWidth >= 1000;
          final contenuLargeur = large ? c.maxWidth - 280 : c.maxWidth;
          final barre = Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _recherche,
                  onChanged: _chercher,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Chercher : mots, ou "expression exacte"',
                    border: const OutlineInputBorder(),
                    suffixIcon: _recherche.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _recherche.clear();
                              _chercher('');
                            },
                          ),
                  ),
                ),
              ),
              if (!large) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.toc),
                  label: const Text('Sommaire'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (f) => SizedBox(
                      height: MediaQuery.of(f).size.height * 0.75,
                      child: _sommaire(theme, parties, apres: () => Navigator.of(f).pop()),
                    ),
                  ),
                ),
              ],
            ]),
          );
          final contenu = SingleChildScrollView(
            controller: _defilement,
            padding: margesCentrees(contenuLargeur, 820, const EdgeInsets.fromLTRB(24, 8, 24, 48)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_mots.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    visibles.isEmpty
                        ? 'Aucune partie du guide ne contient cette recherche.'
                        : '${visibles.length} partie${visibles.length > 1 ? 's' : ''} du guide contien${visibles.length > 1 ? 'nent' : 't'} cette recherche. '
                            'Touchez un titre du sommaire pour revenir au guide complet.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline),
                  ),
                ),
              for (final p in visibles)
                Column(key: p.cle, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_mots.isNotEmpty && p.parent != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(p.parent!, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary)),
                    ),
                  MarkdownBody(
                    data: marquerRecherche(p.texte, _mots),
                    selectable: true,
                    onTapLink: (_, href, _) => _lien(parties, href),
                    imageBuilder: (uri, _, alt) => _Capture(chemin: uri.path, legende: _sansEntites(alt)),
                    inlineSyntaxes: [_SyntaxeSurligne()],
                    builders: {'surligne': _ConstructeurSurligne(surligne)},
                    styleSheet: style,
                  ),
                  const SizedBox(height: 12),
                ]),
            ]),
          );
          final principal = Column(children: [barre, Expanded(child: contenu)]);
          if (!large) return principal;
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 280,
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border(right: BorderSide(color: theme.colorScheme.outlineVariant))),
                child: _sommaire(theme, parties),
              ),
            ),
            Expanded(child: principal),
          ]);
        });
      },
    );
  }
}

/// Le texte alternatif d'une image arrive avec les entités HTML (&#x27;…).
String? _sansEntites(String? t) => t
    ?.replaceAll('&#x27;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

/// Capture d'écran du guide : encadrée et légendée, pour ne pas la confondre
/// avec l'interface.
class _Capture extends StatelessWidget {
  final String chemin;
  final String? legende;
  const _Capture({required this.chemin, this.legende});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [BoxShadow(color: theme.shadowColor.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(chemin, errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
          ),
          if (legende != null && legende!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(legende!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ),
        ],
      ),
    );
  }
}

class _APropos extends StatelessWidget {
  const _APropos();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, s) {
        final version = s.data == null ? '…' : s.data!.version;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset('assets/icone.png', width: 96, height: 96),
                  ),
                  const SizedBox(height: 12),
                  Text('Graphiarium', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  SelectableText('Version $version', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('Logiciel d\'écriture de romans', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Composants', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    const Text('• Correcteur de grammaire : Grammalecte, par Olivier R. (licence GPL v3).'),
                    const Text('• Dictionnaire orthographique français de Grammalecte (licence MPL 2.0).'),
                    const Text('• Police des PDF exportés : PT Serif, par ParaType (licence SIL Open Font License 1.1).'),
                    const Text("• Moteur d'IA locale : llama.cpp, par Georgi Gerganov et ses contributeurs (licence MIT)."),
                    const Text('• Modèles conseillés : Gemma 4, par Google (licence Apache 2.0), téléchargés à la demande.'),
                    const Text('• Interface : Flutter et flutter_quill ; cœur : Rust.'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _ouvrirLien('https://grammalecte.net'),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('grammalecte.net'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              showLicensePage(context: context, applicationName: 'Graphiarium', applicationVersion: version),
                          icon: const Icon(Icons.gavel_outlined, size: 18),
                          label: const Text('Licences des composants'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
