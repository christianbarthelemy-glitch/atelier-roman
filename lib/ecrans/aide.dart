// Aide : guide utilisateur (assets/guide.md) et « À propos » (version, licences).
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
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

class _Guide extends StatelessWidget {
  const _Guide();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<String>(
      future: rootBundle.loadString('assets/guide.md'),
      builder: (context, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Markdown(
              data: s.data!,
              selectable: true,
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
              onTapLink: (_, href, _) => _ouvrirLien(href),
              imageBuilder: (uri, _, alt) => _Capture(chemin: uri.path, legende: _sansEntites(alt)),
              styleSheet: MarkdownStyleSheet(
                a: TextStyle(color: theme.colorScheme.primary, decoration: TextDecoration.underline),
                code: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                strong: const TextStyle(fontWeight: FontWeight.w700),
                em: const TextStyle(fontStyle: FontStyle.italic),
                h1: theme.textTheme.headlineMedium,
                h2: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary),
                h3: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                h4: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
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
              ),
            ),
          ),
        );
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
