// Réglages → Sauvegarde : ce que l'application range hors de vos romans (modèles d'IA,
// dictée, corbeille…), avec sa taille, et de quoi le supprimer, par exemple avant de
// désinstaller. Les romans ne sont jamais touchés ici.
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ia/telechargement_ia.dart' show enOctets;
import '../romans.dart' show dossierApplication;
import '../stockage.dart';

class _Categorie {
  const _Categorie(this.titre, this.explication, this.noms, {this.autres = false});
  final String titre;
  final String explication;

  /// Dossiers ou fichiers (dans le dossier de l'application) de cette catégorie.
  final List<String> noms;

  /// Tout ce qui n'est dans aucune autre catégorie.
  final bool autres;
}

const _categories = [
  _Categorie("Modèles d'IA", "Téléchargés pour l'assistant IA sur l'appareil.", ['modeles-ia']),
  _Categorie('Dictée (Whisper)', 'Modèles de reconnaissance vocale hors ligne.', ['dictee']),
  _Categorie(
    'Corbeille et versions mises de côté',
    'Romans mis à la corbeille, versions écartées lors des conflits, images et éléments retirés.',
    ['corbeille', 'versions-ecartees', 'images-retirees', 'elements-supprimes'],
  ),
  _Categorie(
    'Réglages, comptes et dictionnaire',
    'Vos réglages, le compte du cloud (Nextcloud ou WebDAV), les clés des IA en ligne et votre dictionnaire personnel.',
    [],
    autres: true,
  ),
];

class DonneesAppli extends StatefulWidget {
  const DonneesAppli({super.key});

  @override
  State<DonneesAppli> createState() => _DonneesAppliState();
}

class _DonneesAppliState extends State<DonneesAppli> {
  String? _dossier;
  final Map<String, int> _tailles = {};
  bool _calcul = true;

  @override
  void initState() {
    super.initState();
    _mesurer();
  }

  Future<int> _taille(FileSystemEntity e) async {
    if (e is File) return e.length();
    if (e is Directory) {
      var n = 0;
      await for (final f in e.list(recursive: true, followLinks: false)) {
        if (f is File) n += await f.length().catchError((_) => 0);
      }
      return n;
    }
    return 0;
  }

  /// Entrées du dossier de l'application qui appartiennent à une catégorie.
  Future<List<FileSystemEntity>> _entrees(_Categorie c) async {
    final d = Directory(_dossier!);
    if (!await d.exists()) return [];
    final connus = _categories.expand((c) => c.noms).toSet();
    final romans = (await dossierRomans()).path;
    final sortie = <FileSystemEntity>[];
    await for (final e in d.list(followLinks: false)) {
      final nom = e.path.split(Platform.pathSeparator).last;
      // Par sécurité : jamais un dossier qui contiendrait les romans.
      if (romans.startsWith(e.path)) continue;
      if (c.autres ? !connus.contains(nom) : c.noms.contains(nom)) sortie.add(e);
    }
    return sortie;
  }

  Future<void> _mesurer() async {
    _dossier ??= await dossierApplication();
    final t = <String, int>{};
    for (final c in _categories) {
      var n = 0;
      for (final e in await _entrees(c)) {
        n += await _taille(e);
      }
      t[c.titre] = n;
    }
    if (!mounted) return;
    setState(() {
      _tailles
        ..clear()
        ..addAll(t);
      _calcul = false;
    });
  }

  Future<void> _supprimer(List<_Categorie> categories, String question, String detail) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(question),
        content: SizedBox(width: 460, child: Text('$detail\n\nVos romans ne sont pas touchés.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _calcul = true);
    for (final c in categories) {
      for (final e in await _entrees(c)) {
        try {
          await e.delete(recursive: true);
        } catch (_) {}
      }
    }
    await _mesurer();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _tailles.values.fold<int>(0, (a, b) => a + b);
    final ordinateur = !Platform.isAndroid && !Platform.isIOS;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_dossier != null) SelectableText(_dossier!, style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      for (final c in _categories)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(c.titre),
          subtitle: Text('${c.explication}\n${_calcul ? 'Calcul…' : enOctets(_tailles[c.titre] ?? 0)}'),
          isThreeLine: true,
          trailing: c.autres
              ? null
              : IconButton(
                  tooltip: 'Supprimer',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _calcul || (_tailles[c.titre] ?? 0) == 0
                      ? null
                      : () => _supprimer([c], 'Supprimer : ${c.titre} ?', c.explication),
                ),
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 12, runSpacing: 8, children: [
        if (ordinateur)
          OutlinedButton.icon(
            onPressed: _dossier == null ? null : () => launchUrl(Uri.directory(_dossier!)),
            icon: const Icon(Icons.folder_open),
            label: const Text('Ouvrir le dossier'),
          ),
        FilledButton.tonalIcon(
          onPressed: _calcul || total == 0
              ? null
              : () => _supprimer(
                    _categories,
                    'Tout supprimer avant de désinstaller ?',
                    "Modèles d'IA, dictée, corbeille, réglages, comptes et dictionnaire personnel "
                        '(${enOctets(total)}) sont supprimés. Fermez ensuite l\'application et désinstallez-la.',
                  ),
          icon: const Icon(Icons.cleaning_services_outlined),
          label: const Text('Tout supprimer avant de désinstaller'),
        ),
      ]),
      const SizedBox(height: 8),
      Text(
        Platform.isAndroid
            ? "Attention : sur Android, désinstaller l'application efface aussi les romans rangés dans son espace. "
                'Synchronisez-les ou exportez-les avant.'
            : 'Désinstaller le logiciel ne supprime pas ces données : utilisez ce bouton avant, si vous ne comptez pas '
                'le réinstaller. Vos romans restent dans leur dossier.',
        style: theme.textTheme.bodySmall,
      ),
    ]);
  }
}
