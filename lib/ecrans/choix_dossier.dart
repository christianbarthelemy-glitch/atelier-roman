// Choix du dossier des romans : dans les Réglages et au premier lancement.
//
// Sur ordinateur : n'importe quel dossier. Sur Android : l'espace privé de
// l'application (effacé si on la désinstalle) ou Documents/Graphiarium (visible
// et conservé), qui demande l'autorisation « Accès à tous les fichiers ».
// Sur iPad : pas de choix, le dossier de Graphiarium dans l'app Fichiers.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import '../stockage.dart';
import '../stockage_android.dart';

class ChoixDossierRomans extends StatefulWidget {
  const ChoixDossierRomans({super.key});

  @override
  State<ChoixDossierRomans> createState() => _ChoixDossierRomansState();
}

class _ChoixDossierRomansState extends State<ChoixDossierRomans> {
  String _dossier = '';
  String? _documents;
  bool _attenteAcces = false;
  String? _erreur;
  late final AppLifecycleListener _cycle;

  @override
  void initState() {
    super.initState();
    // Au retour de l'écran d'autorisation d'Android, on vérifie l'accès.
    _cycle = AppLifecycleListener(onResume: _retour);
    _lire();
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    String d;
    try {
      d = (await dossierRomans()).path;
    } catch (e) {
      d = '';
      if (mounted) setState(() => _erreur = 'Dossier des romans introuvable : $e. Choisissez-en un autre.');
    }
    final docs = await dossierDocumentsAndroid();
    if (mounted) {
      setState(() {
        _dossier = d;
        _documents = docs;
      });
    }
  }

  Future<void> _retour() async {
    if (!_attenteAcces) return;
    _attenteAcces = false;
    if (await accesTousFichiers()) {
      await _choisirDocuments();
    } else if (mounted) {
      setState(() => _erreur = "L'accès n'a pas été accordé : les romans restent dans l'application.");
    }
  }

  Future<void> _choisirDocuments() async {
    final docs = _documents;
    if (docs == null) return;
    if (!await accesTousFichiers()) {
      setState(() {
        _attenteAcces = true;
        _erreur = null;
      });
      await demanderAccesTousFichiers();
      return;
    }
    await _changer(docs, emporter: true);
  }

  /// Change le dossier des romans. Les modèles de fiches de l'application suivent ;
  /// avec `emporter`, les romans aussi, si le nouveau dossier ne contient encore rien.
  Future<void> _changer(String? nouveau, {bool emporter = false}) async {
    try {
      // L'ancien dossier peut être introuvable (dossier par défaut impossible à créer) :
      // le nouveau choix doit quand même être retenu.
      Directory? ancien;
      try {
        ancien = await dossierRomans();
      } catch (_) {}
      await Reglages.instance.modifier((r) => r.dossierRomans = nouveau);
      final cible = await dossierRomans();
      if (ancien != null && cible.path != ancien.path) await _emporter(ancien, cible, emporter);
      if (mounted) setState(() => _erreur = null);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Erreur : $e');
    }
    await _lire();
  }

  Future<void> _emporter(Directory ancien, Directory cible, bool emporter) async {
    {
      final vide = await cible.list().where((e) => !e.path.endsWith('${Platform.pathSeparator}.synchro')).isEmpty;
      if (emporter && vide) {
        await _copier(ancien, cible);
      } else {
        final ancienModeles = Directory('${ancien.path}${Platform.pathSeparator}$nomDossierModeles');
        final nouveauModeles = Directory('${cible.path}${Platform.pathSeparator}$nomDossierModeles');
        if (await ancienModeles.exists() && !await nouveauModeles.exists()) await _copier(ancienModeles, nouveauModeles);
      }
    }
  }

  static Future<void> _copier(Directory de, Directory vers) async {
    await vers.create(recursive: true);
    await for (final e in de.list(followLinks: false)) {
      final nom = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      final dest = '${vers.path}${Platform.pathSeparator}$nom';
      if (e is Directory) {
        await _copier(e, Directory(dest));
      } else if (e is File) {
        await e.copy(dest);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final docs = _documents;
    final erreur = _erreur;
    if (Platform.isAndroid) {
      final dansDocuments = docs != null && _dossier == docs;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (docs != null)
          _Option(
            choisi: dansDocuments,
            titre: 'Dossier Documents/Graphiarium (recommandé)',
            detail: "Visible dans le gestionnaire de fichiers et conservé si vous désinstallez l'application. "
                'Android vous demandera d\'autoriser « Accès à tous les fichiers » pour Graphiarium.',
            onTap: dansDocuments ? null : _choisirDocuments,
          ),
        _Option(
          choisi: !dansDocuments && r.dossierRomans == null,
          titre: "Dans l'application",
          detail: "Invisible pour les autres applications, et effacé si vous désinstallez Graphiarium : "
              'gardez alors une synchronisation cloud.',
          onTap: r.dossierRomans == null ? null : () => _changer(null),
        ),
        if (!dansDocuments && r.dossierRomans != null) Text('Dossier actuel : $_dossier', style: theme.textTheme.bodySmall),
        if (_attenteAcces)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Activez « Autoriser l\'accès pour gérer tous les fichiers », puis revenez ici.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary)),
          ),
        if (erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(erreur, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ]);
    }
    if (Platform.isIOS) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(cheminLisible(_dossier)),
        const SizedBox(height: 6),
        Text("Visible dans l'app Fichiers, mais effacé si vous supprimez Graphiarium de l'iPad : "
            'gardez une synchronisation cloud.', style: theme.textTheme.bodySmall),
        if (erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(erreur, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SelectableText(_dossier),
      const SizedBox(height: 10),
      Wrap(spacing: 12, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final d = await getDirectoryPath(confirmButtonText: 'Choisir ce dossier', initialDirectory: _dossier);
            if (d != null) await _changer(d);
          },
          icon: const Icon(Icons.folder_open),
          label: const Text('Changer…'),
        ),
        if (r.dossierRomans != null)
          TextButton(onPressed: () => _changer(null), child: const Text('Revenir au dossier par défaut')),
      ]),
      if (erreur != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(erreur, style: TextStyle(color: theme.colorScheme.error)),
        ),
    ]);
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.choisi, required this.titre, required this.detail, this.onTap});
  final bool choisi;
  final String titre;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(choisi ? Icons.radio_button_checked : Icons.radio_button_unchecked,
            color: choisi ? Theme.of(context).colorScheme.primary : null),
        title: Text(titre),
        subtitle: Text(detail),
        onTap: onTap,
      );
}
