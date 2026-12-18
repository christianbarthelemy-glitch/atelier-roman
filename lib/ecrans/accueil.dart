import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'liste_centree.dart';
import 'package:url_launcher/url_launcher.dart';

import '../src/rust/api/projet.dart';
import '../reglages.dart' show Reglages;
import '../import_manuscrit.dart';
import '../romans.dart';
import '../stockage.dart';
import 'projet.dart';
import 'aide.dart';
import 'synchro_demarrage.dart';
import 'reglages.dart';
import 'reglages_ia.dart' show SuiviTelechargementsIa;
import '../synchro.dart';
import 'saisie.dart';

/// Premier écran : liste des romans, création, ouverture, exemple.
class EcranAccueil extends StatefulWidget {
  const EcranAccueil({super.key});

  @override
  State<EcranAccueil> createState() => _EcranAccueilState();
}

class _EcranAccueilState extends State<EcranAccueil> {
  List<ProjetResume> _projets = [];
  List<RomanSupprime> _corbeille = [];
  String _dossier = '';
  bool _charge = false;

  @override
  void initState() {
    super.initState();
    _rafraichir().then((_) => _synchroniser());
  }

  /// Synchronise avec le cloud (si configuré) puis relit la liste des romans. Au lancement
  /// du logiciel, on attend la fin de la synchronisation avant de laisser travailler.
  /// [demandee] : bouton Synchroniser. Sinon, après le lancement, seulement si la
  /// synchronisation automatique est activée dans les réglages.
  Future<void> _synchroniser({bool complete = false, bool demandee = false}) async {
    if (!Synchro.instance.configuree || !mounted) return;
    if (!Synchro.instance.demarrageFait) {
      await synchroniserAuDemarrage(context);
      if (mounted) await _rafraichir();
      return;
    }
    if (!demandee && !Reglages.instance.synchroAuto) return;
    if (await synchroniserAvecMessage(context, complete: complete)) await _rafraichir();
  }

  Future<void> _rafraichir() async {
    final d = await dossierRomans();
    final projets = await listerProjets(dossier: d.path);
    // Romans rangés ailleurs (ouverts par « Ouvrir un dossier… » ou déplacés).
    for (final racine in Reglages.instance.romansAilleurs) {
      if (projets.any((p) => p.racine == racine)) continue;
      try {
        final j = jsonDecode(await File('$racine${Platform.pathSeparator}projet.json').readAsString()) as Map;
        projets.add(ProjetResume(racine: racine, titre: (j['titre'] as String?) ?? nomDe(racine)));
      } catch (_) {
        projets.add(ProjetResume(racine: racine, titre: nomDe(racine)));
      }
    }
    projets.sort((a, b) => a.titre.toLowerCase().compareTo(b.titre.toLowerCase()));
    final corbeille = await listerCorbeille();
    if (!mounted) return;
    setState(() {
      _dossier = d.path;
      _projets = projets;
      _corbeille = corbeille;
      _charge = true;
    });
  }

  Future<void> _ouvrir(String racine) async {
    try {
      final projet = await ouvrirRoman(racine);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EcranProjet(projetInitial: projet)));
      await _rafraichir();
      await _synchroniser(); // envoie ce qui vient d'être écrit
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _nouveau() async {
    final titre = await demanderTexte(context, titre: 'Nouveau roman', libelle: 'Titre', valeur: 'Mon roman');
    if (titre == null) return;
    try {
      final projet = await creerRoman('$_dossier${Platform.pathSeparator}${nomDeDossier(titre)}', titre);
      await _ouvrir(projet.racine);
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _importer() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Manuscrits', extensions: ['docx', 'odt', 'md', 'markdown', 'txt']),
    ]);
    if (f == null || !mounted) return;
    ManuscritImporte m;
    try {
      m = await lireManuscrit(f.path);
    } catch (e) {
      _erreur('lecture impossible : $e');
      return;
    }
    if (!mounted) return;
    final champ = TextEditingController(text: m.titre);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Importer un manuscrit'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: champ, decoration: const InputDecoration(labelText: 'Titre du roman')),
              const SizedBox(height: 16),
              Text('${m.chapitres.length} chapitre(s), ${m.nombreScenes} scène(s) trouvé(s).'),
              const SizedBox(height: 8),
              Text(
                m.avecScenes
                    ? 'Structure : Chapitre > Scène (séparateurs ⁂ ou *** repérés).'
                    : 'Structure : Chapitre seul.',
                style: Theme.of(c).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Scrivener, novelWriter ou Word : exportez d\'abord en DOCX ou ODT, '
                'avec des styles de titres pour les chapitres.',
                style: Theme.of(c).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Importer')),
        ],
      ),
    );
    final titre = champ.text.trim().isEmpty ? m.titre : champ.text.trim();
    champ.dispose();
    if (ok != true) return;
    try {
      final projet = await creerRomanImporte('$_dossier${Platform.pathSeparator}${nomDeDossier(titre)}', m, titre: titre);
      await _ouvrir(projet.racine);
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _ouvrirAutre() async {
    final dossier = await getDirectoryPath(confirmButtonText: 'Ouvrir');
    if (dossier == null) return;
    if (!await File('$dossier${Platform.pathSeparator}projet.json').exists()) {
      _erreur("ce dossier n'est pas un roman de Graphiarium (il n'y a pas de fichier projet.json).");
      return;
    }
    await retenirRoman(dossier);
    await _ouvrir(dossier);
  }

  bool get _ordinateur => !Platform.isAndroid && !Platform.isIOS;

  Future<void> _action(String action, ProjetResume p) async {
    try {
      switch (action) {
        case 'ouvrir':
          await _ouvrir(p.racine);
        case 'renommer':
          final r = await showDialog<(String, bool)>(
            context: context,
            builder: (_) => _DialogueRenommer(titre: p.titre),
          );
          if (r == null) return;
          await renommerRoman(p.racine, r.$1, dossierAussi: r.$2);
          _info('Roman renommé : « ${r.$1} ».');
        case 'dupliquer':
          final c = await dupliquerRoman(p.racine, p.titre);
          _info('Copie créée : ${nomDe(c)}.');
        case 'deplacer':
          final parent = await getDirectoryPath(
            confirmButtonText: 'Déplacer ici',
            initialDirectory: File(p.racine).parent.path,
          );
          if (parent == null) return;
          final c = await deplacerRoman(p.racine, parent);
          _info('Roman déplacé dans $parent.');
          if (!c.startsWith(_dossier) && Synchro.instance.configuree) {
            _info('Roman déplacé hors du dossier des romans : il ne sera plus synchronisé avec le cloud.');
          }
        case 'dossier':
          await launchUrl(Uri.directory(p.racine));
        case 'images':
          await _imagesInutilisees(p);
        case 'retirer':
          await oublierRoman(p.racine);
        case 'corbeille':
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text('Mettre « ${p.titre} » à la corbeille ?'),
              content: SizedBox(
                width: 460,
                child: Text(
                  [
                    "Le roman quitte la liste et son dossier est rangé dans la corbeille de l'application, "
                        "d'où vous pourrez le restaurer (en bas de cet écran).",
                    if (Synchro.instance.configuree) 'À la prochaine synchronisation, il sera aussi supprimé du cloud (la copie de la corbeille reste sur cet appareil).',
                  ].join('\n\n'),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Mettre à la corbeille')),
              ],
            ),
          );
          if (ok != true) return;
          await supprimerRoman(p.racine);
          _info('« ${p.titre} » est dans la corbeille.');
      }
    } catch (e) {
      _erreur(e);
    }
    await _rafraichir();
    if (action != 'ouvrir' && action != 'dossier' && action != 'retirer') await _synchroniser();
  }

  /// Propose de retirer les images que ni les scènes ni les fiches n'utilisent.
  Future<void> _imagesInutilisees(ProjetResume p) async {
    final inutiles = await mediasInutilises(racine: p.racine);
    if (!mounted) return;
    if (inutiles.isEmpty) {
      _info('Aucune image inutilisée dans « ${p.titre} ».');
      return;
    }
    var taille = 0;
    for (final c in inutiles) {
      try {
        taille += await File('${p.racine}${Platform.pathSeparator}$c').length();
      } catch (_) {}
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          '${inutiles.length} image${inutiles.length > 1 ? 's' : ''} inutilisée${inutiles.length > 1 ? 's' : ''}',
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Aucune scène ni aucune fiche de « ${p.titre} » ne les utilise '
                '(${(taille / 1048576).toStringAsFixed(1).replaceAll('.', ',')} Mo) :',
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final i in inutiles)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: Image.file(
                                  File('${p.racine}${Platform.pathSeparator}$i'),
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox(width: 48, height: 48, child: Icon(Icons.image)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(nomDe(i))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "Elles seront rangées dans le dossier de l'application (images-retirees), "
                'hors du roman : vous pourrez encore les récupérer.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (ok != true) return;
    await retirerMedias(p.racine, inutiles);
    _info('${inutiles.length} image${inutiles.length > 1 ? 's' : ''} retirée${inutiles.length > 1 ? 's' : ''}.');
  }

  Future<void> _restaurer(RomanSupprime r) async {
    try {
      final c = await restaurerRoman(r);
      _info('« ${r.titre} » est de retour (${nomDe(c)}).');
    } catch (e) {
      _erreur(e);
    }
    await _rafraichir();
    await _synchroniser();
  }

  Future<void> _effacer(RomanSupprime? r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r == null ? 'Vider la corbeille ?' : 'Supprimer définitivement « ${r.titre} » ?'),
        content: const Text('Cette suppression est définitive : les fichiers seront effacés de cet appareil.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Supprimer définitivement'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      for (final x in r == null ? _corbeille : [r]) {
        await effacerDefinitivement(x);
      }
    } catch (e) {
      _erreur(e);
    }
    await _rafraichir();
  }

  void _info(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _exemple() async {
    try {
      await _ouvrir(await installerExemple());
    } catch (e) {
      _erreur(e);
    }
  }

  void _erreur(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
  }

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'reglages',
            tooltip: 'Réglages',
            onPressed: () async {
              await EcranReglages.ouvrir(context);
              await _rafraichir();
              await _synchroniser();
            },
            child: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
          FloatingActionButton.small(
            heroTag: 'aide',
            tooltip: 'Aide : guide utilisateur et version',
            onPressed: () => EcranAide.ouvrir(context),
            child: const Icon(Icons.help_outline),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      body: SafeArea(
        child: ListeCentree(largeurMax: 560, padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 32),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/icone.png', width: 64, height: 64),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text('Graphiarium', style: texte.displaySmall?.copyWith(fontFamily: 'serif')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Vos romans sont de simples fichiers, rangés dans $_dossier', style: texte.bodyMedium),
                ListenableBuilder(
                  listenable: Synchro.instance,
                  builder: (context, _) {
                    final s = Synchro.instance;
                    if (!s.configuree) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(
                            switch (s.etat) {
                              EtatSynchro.erreur => Icons.cloud_off_outlined,
                              EtatSynchro.enCours => Icons.cloud_sync_outlined,
                              _ => Icons.cloud_done_outlined,
                            },
                            size: 18,
                            color: s.etat == EtatSynchro.erreur ? Theme.of(context).colorScheme.error : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: s.etat == EtatSynchro.enCours
                                ? const _AvancementSynchro()
                                : Text(
                                    '${s.compte.nextcloud ? 'Nextcloud' : 'Cloud'} : ${s.resume}',
                                    style: texte.bodySmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                          ),
                          TextButton.icon(
                            onPressed: s.etat == EtatSynchro.enCours ? null : () => _synchroniser(complete: true, demandee: true),
                            icon: const Icon(Icons.sync, size: 18),
                            label: const Text('Synchroniser'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SuiviTelechargementsIa(),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: _nouveau,
                      icon: const Icon(Icons.add),
                      label: const Text('Nouveau roman'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _importer,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Importer un manuscrit…'),
                    ),
                    if (!Platform.isAndroid && !Platform.isIOS)
                      OutlinedButton.icon(
                        onPressed: _ouvrirAutre,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Ouvrir un dossier…'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _exemple,
                      icon: const Icon(Icons.menu_book),
                      label: const Text("Roman d'exemple"),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Text('Mes romans', style: texte.titleMedium),
                const SizedBox(height: 8),
                if (_charge && _projets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text("Aucun roman pour l'instant. Créez-en un, ou ouvrez le roman d'exemple."),
                  ),
                for (final p in _projets)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.book_outlined),
                      title: Text(p.titre),
                      subtitle: Text(p.racine, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => _ouvrir(p.racine),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Gérer ce roman',
                        onSelected: (a) => _action(a, p),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'ouvrir',
                            child: ListTile(leading: Icon(Icons.menu_book_outlined), title: Text('Ouvrir')),
                          ),
                          const PopupMenuItem(
                            value: 'renommer',
                            child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Renommer…')),
                          ),
                          const PopupMenuItem(
                            value: 'dupliquer',
                            child: ListTile(leading: Icon(Icons.copy_outlined), title: Text('Dupliquer')),
                          ),
                          if (_ordinateur) ...[
                            const PopupMenuItem(
                              value: 'deplacer',
                              child: ListTile(leading: Icon(Icons.drive_file_move_outlined), title: Text('Déplacer…')),
                            ),
                            const PopupMenuItem(
                              value: 'dossier',
                              child: ListTile(
                                leading: Icon(Icons.folder_open_outlined),
                                title: Text('Ouvrir le dossier'),
                              ),
                            ),
                          ],
                          const PopupMenuItem(
                            value: 'images',
                            child: ListTile(
                              leading: Icon(Icons.hide_image_outlined),
                              title: Text('Retirer les images inutilisées…'),
                            ),
                          ),
                          if (Reglages.instance.romansAilleurs.contains(p.racine))
                            const PopupMenuItem(
                              value: 'retirer',
                              child: ListTile(leading: Icon(Icons.playlist_remove), title: Text('Retirer de la liste')),
                            ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'corbeille',
                            child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Mettre à la corbeille')),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_corbeille.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Card.outlined(
                    child: ExpansionTile(
                      leading: const Icon(Icons.delete_outline),
                      title: Text('Corbeille (${_corbeille.length})'),
                      subtitle: const Text('Romans supprimés, récupérables sur cet appareil'),
                      shape: const Border(),
                      children: [
                        for (final r in _corbeille)
                          ListTile(
                            title: Text(r.titre),
                            subtitle: Text(
                              'Supprimé le ${Synchro.horodatage(r.date)} · ${r.origine}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(onPressed: () => _restaurer(r), child: const Text('Restaurer')),
                                IconButton(
                                  tooltip: 'Supprimer définitivement',
                                  icon: const Icon(Icons.delete_forever_outlined),
                                  onPressed: () => _effacer(r),
                                ),
                              ],
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: TextButton(onPressed: () => _effacer(null), child: const Text('Vider la corbeille')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
      ),
    );
  }
}

/// Nouveau titre d'un roman, et choix de renommer aussi son dossier.
class _DialogueRenommer extends StatefulWidget {
  const _DialogueRenommer({required this.titre});
  final String titre;

  @override
  State<_DialogueRenommer> createState() => _DialogueRenommerState();
}

class _DialogueRenommerState extends State<_DialogueRenommer> {
  late final _titre = TextEditingController(text: widget.titre);
  bool _dossier = true;

  @override
  void dispose() {
    _titre.dispose();
    super.dispose();
  }

  void _valider() {
    final t = _titre.text.trim();
    if (t.isNotEmpty) Navigator.of(context).pop((t, _dossier));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Renommer le roman'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titre,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Titre'),
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _valider(),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _dossier,
            onChanged: (v) => setState(() => _dossier = v ?? true),
            title: const Text('Renommer aussi le dossier'),
            subtitle: const Text('Le dossier du roman prend le nouveau titre.'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
      FilledButton(onPressed: _valider, child: const Text('Renommer')),
    ],
  );
}

/// Avancement de la synchronisation en cours, sous le titre de l'accueil.
class _AvancementSynchro extends StatefulWidget {
  const _AvancementSynchro();

  @override
  State<_AvancementSynchro> createState() => _AvancementSynchroState();
}

class _AvancementSynchroState extends State<_AvancementSynchro> {
  (int, int) _avancement = (0, 0);
  late final Timer _minuterie = Timer.periodic(const Duration(milliseconds: 200), (_) {
    if (mounted) setState(() => _avancement = Synchro.instance.avancement);
  });

  @override
  void initState() {
    super.initState();
    _minuterie;
  }

  @override
  void dispose() {
    _minuterie.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (faits, total) = _avancement;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        total == 0
            ? 'Synchronisation : lecture de la liste…'
            : 'Synchronisation : fichier $faits sur $total',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 4),
      LinearProgressIndicator(value: total == 0 ? null : faits / total),
    ]);
  }
}
