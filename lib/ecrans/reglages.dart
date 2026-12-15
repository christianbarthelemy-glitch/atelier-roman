// Écran des réglages : apparence, écriture, sauvegarde, modèles de fiches.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../dictee_whisper.dart';
import '../orthographe.dart';
import '../reglages.dart';
import '../src/rust/api/grammaire.dart' show definirTypographie;
import '../src/rust/api/projet.dart';
import '../stockage.dart';
import '../synchro.dart';
import 'modeles.dart';

const _fonds = <int?>[null, 0xFFF3EDE4, 0xFFE9E3D8, 0xFFDDE6DA, 0xFFDCE3EC, 0xFFEDE0E6, 0xFF2B2724, 0xFF1E2228];
const _pages = <int?>[null, 0xFFFFFFFF, 0xFFFFFDF7, 0xFFFAF3E3, 0xFFF1F4F0, 0xFFF4F1EA, 0xFF2A2A2A, 0xFF1F1B16];

enum OngletReglages { apparence, ecriture, sauvegarde, modeles }

class EcranReglages extends StatelessWidget {
  const EcranReglages({super.key, this.projet, this.onglet = OngletReglages.apparence});

  /// Roman ouvert (pour ses modèles de fiches propres), ou null depuis l'accueil.
  final ProjetInfo? projet;
  final OngletReglages onglet;

  static Future<void> ouvrir(BuildContext context, {ProjetInfo? projet, OngletReglages onglet = OngletReglages.apparence}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => EcranReglages(projet: projet, onglet: onglet)));

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: OngletReglages.values.length,
      initialIndex: onglet.index,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Réglages'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.palette_outlined), text: 'Apparence'),
              Tab(icon: Icon(Icons.text_fields), text: 'Écriture'),
              Tab(icon: Icon(Icons.save_outlined), text: 'Sauvegarde'),
              Tab(icon: Icon(Icons.badge_outlined), text: 'Modèles de fiches'),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: Reglages.instance,
          builder: (context, _) => TabBarView(children: [
            const _Apparence(),
            const _Ecriture(),
            const _Sauvegarde(),
            EditeurModeles(projet: projet),
          ]),
        ),
      ),
    );
  }
}

Widget _section(BuildContext context, String titre, List<Widget> contenu, {String? aide}) {
  final theme = Theme.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titre, style: theme.textTheme.titleMedium),
      if (aide != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(aide, style: theme.textTheme.bodySmall)),
      const SizedBox(height: 10),
      ...contenu,
    ]),
  );
}

Widget _page(List<Widget> enfants) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(padding: const EdgeInsets.all(20), children: enfants),
      ),
    );

class _Nuancier extends StatelessWidget {
  const _Nuancier({required this.couleurs, required this.valeur, required this.onChoix});
  final List<int?> couleurs;
  final int? valeur;
  final ValueChanged<int?> onChoix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final c in couleurs)
        Tooltip(
          message: c == null ? 'Couleur du thème' : '#${c.toRadixString(16).substring(2).toUpperCase()}',
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => onChoix(c),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c == null ? theme.colorScheme.surfaceContainerHighest : Color(c),
                border: Border.all(
                  color: valeur == c ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                  width: valeur == c ? 3 : 1,
                ),
              ),
              child: c == null ? const Icon(Icons.auto_awesome, size: 18) : null,
            ),
          ),
        ),
    ]);
  }
}

class _Apparence extends StatelessWidget {
  const _Apparence();

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    return _page([
      _section(context, 'Thème', [
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Système'), icon: Icon(Icons.brightness_auto)),
            ButtonSegment(value: ThemeMode.light, label: Text('Clair'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: ThemeMode.dark, label: Text('Sombre'), icon: Icon(Icons.dark_mode_outlined)),
          ],
          selected: {r.theme},
          onSelectionChanged: (s) => r.modifier((r) => r.theme = s.first),
        ),
      ], aide: '« Système » suit le réglage clair/sombre de votre ordinateur ou téléphone.'),
      _section(context, 'Couleur du fond', [
        _Nuancier(couleurs: _fonds, valeur: r.couleurFond, onChoix: (c) => r.modifier((r) => r.couleurFond = c)),
      ], aide: "Autour de la page d'écriture."),
      _section(context, 'Couleur de la page', [
        _Nuancier(couleurs: _pages, valeur: r.couleurPage, onChoix: (c) => r.modifier((r) => r.couleurPage = c)),
      ], aide: "La couleur du texte s'adapte (foncé sur page claire, clair sur page sombre)."),
      _section(context, "Taille de l'interface", [
        Row(children: [
          const Text('A', style: TextStyle(fontSize: 13)),
          Expanded(
            child: Slider(
              value: r.tailleInterface,
              min: 0.85,
              max: 1.4,
              divisions: 11,
              label: '${(r.tailleInterface * 100).round()} %',
              onChanged: (v) => r.modifier((r) => r.tailleInterface = v),
            ),
          ),
          const Text('A', style: TextStyle(fontSize: 22)),
        ]),
      ], aide: 'Menus, boutons et listes.'),
    ]);
  }
}

class _Ecriture extends StatefulWidget {
  const _Ecriture();

  @override
  State<_Ecriture> createState() => _EcritureState();
}

class _EcritureState extends State<_Ecriture> {
  bool _autreChoisi = false;
  late final _autre = TextEditingController(
    text: policesProposees.containsKey(Reglages.instance.policeTexte) ? '' : Reglages.instance.policeTexte,
  );

  @override
  void dispose() {
    _autre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    final connue = policesProposees.containsKey(r.policeTexte) && !_autreChoisi;
    final page = r.couleurPage == null ? theme.colorScheme.surface : Color(r.couleurPage!);
    final encre = page.computeLuminance() > 0.5 ? const Color(0xFF2B2520) : const Color(0xFFEDE6DD);
    return _page([
      _section(context, 'Police du texte', [
        DropdownButtonFormField<String>(
          initialValue: connue ? r.policeTexte : '',
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            for (final e in policesProposees.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value, style: TextStyle(fontFamily: e.key))),
            const DropdownMenuItem(value: '', child: Text('Autre police installée…')),
          ],
          onChanged: (v) {
            if (v == null) return;
            if (v.isEmpty) {
              setState(() => _autreChoisi = true);
              if (_autre.text.trim().isNotEmpty) r.modifier((r) => r.policeTexte = _autre.text.trim());
              return;
            }
            setState(() => _autreChoisi = false);
            r.modifier((r) => r.policeTexte = v);
          },
        ),
        if (!connue) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _autre,
            decoration: const InputDecoration(
              labelText: 'Nom exact de la police (ex. Cantarell)',
              helperText: 'Sous Ubuntu, la commande fc-list : family | sort -u liste les polices installées.',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (t) {
              if (t.trim().isNotEmpty) r.modifier((r) => r.policeTexte = t.trim());
            },
            onChanged: (t) {
              if (t.trim().isNotEmpty) r.modifier((r) => r.policeTexte = t.trim());
            },
          ),
        ],
      ]),
      _section(context, 'Taille du texte : ${r.tailleTexte.round()}', [
        Slider(
          value: r.tailleTexte,
          min: 12,
          max: 32,
          divisions: 20,
          label: '${r.tailleTexte.round()}',
          onChanged: (v) => r.modifier((r) => r.tailleTexte = v),
        ),
      ]),
      _section(context, 'Interligne : ${r.interligne.toStringAsFixed(1)}', [
        Slider(
          value: r.interligne,
          min: 1.0,
          max: 2.4,
          divisions: 14,
          label: r.interligne.toStringAsFixed(1),
          onChanged: (v) => r.modifier((r) => r.interligne = (v * 10).round() / 10),
        ),
      ]),
      _section(context, 'Correcteur orthographique', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Souligner les mots inconnus'),
          subtitle: const Text('Clic droit sur un mot souligné : propositions de remplacement, ou « Ajouter au dictionnaire ». '
              'Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement.'),
          value: r.correcteur,
          onChanged: (v) => r.modifier((r) => r.correcteur = v),
        ),
        const SizedBox(height: 8),
        const _DictionnairePerso(),
      ]),
      _section(context, 'Correcteur de grammaire (Grammalecte)', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Souligner les fautes de grammaire'),
          subtitle: const Text('Accords, conjugaisons, participes passés, homophones (a/à, ces/ses…), ponctuation. '
              'Soulignées en bleu ; clic droit pour l\'explication et les corrections. Fonctionne sans Internet.'),
          value: r.grammaire,
          onChanged: (v) => r.modifier((r) => r.grammaire = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Vérifier aussi la typographie fine'),
          subtitle: const Text('Apostrophe typographique (’ au lieu de \'), espaces insécables avant ; : ! ?'),
          value: r.typographie,
          onChanged: r.grammaire
              ? (v) {
                  r.modifier((r) => r.typographie = v);
                  definirTypographie(active: v);
                }
              : null,
        ),
      ]),
      const _SectionDictee(),
      _section(context, 'Aperçu', [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: page,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Text(
            "Le mistral s'était levé pendant la nuit et n'avait pas faibli depuis. Il descendait du mont Faron "
            'par rafales longues, tordait les câbles électriques au-dessus de la rue.',
            style: TextStyle(fontFamily: r.policeTexte, fontSize: r.tailleTexte, height: r.interligne, color: encre),
          ),
        ),
      ]),
    ]);
  }
}

class _Sauvegarde extends StatefulWidget {
  const _Sauvegarde();

  @override
  State<_Sauvegarde> createState() => _SauvegardeState();
}

class _SauvegardeState extends State<_Sauvegarde> {
  String _dossier = '';

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final d = await dossierRomans();
    if (mounted) setState(() => _dossier = d.path);
  }

  /// Change le dossier des romans ; les modèles de fiches de l'application suivent.
  Future<void> _changer(String? nouveau) async {
    final ancienModeles = Directory('${(await dossierRomans()).path}${Platform.pathSeparator}$nomDossierModeles');
    await Reglages.instance.modifier((r) => r.dossierRomans = nouveau);
    final cible = (await dossierRomans()).path;
    final nouveauModeles = Directory('$cible${Platform.pathSeparator}$nomDossierModeles');
    if (await ancienModeles.exists() && !await nouveauModeles.exists()) {
      await nouveauModeles.create(recursive: true);
      await for (final f in ancienModeles.list()) {
        if (f is File) await f.copy('${nouveauModeles.path}${Platform.pathSeparator}${f.uri.pathSegments.last}');
      }
    }
    await _lire();
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final mobile = Platform.isAndroid || Platform.isIOS;
    return _page([
      _section(
        context,
        'Dossier des romans',
        [
          SelectableText(_dossier),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 8, children: [
            if (!mobile)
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
        ],
        aide: mobile
            ? "Sur Android, les romans restent dans l'espace de l'application (la synchronisation cloud viendra plus tard)."
            : "Là où l'accueil cherche vos romans et crée les nouveaux. Choisissez par exemple un dossier synchronisé "
                '(Nextcloud, Google Drive). Les romans déjà créés ne sont pas déplacés.',
      ),
      const _SectionNextcloud(),
      _section(context, 'Sauvegarde automatique', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enregistrer automatiquement'),
          subtitle: Text(r.sauvegardeAuto
              ? 'Votre texte est enregistré sans que vous ayez à y penser.'
              : 'Enregistrez avec Ctrl+S ou le bouton « Enregistrer ». Le texte est aussi enregistré quand vous changez de scène.'),
          value: r.sauvegardeAuto,
          onChanged: (v) => r.modifier((r) => r.sauvegardeAuto = v),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: intervallesSauvegarde.containsKey(r.intervalleSauvegarde) ? r.intervalleSauvegarde : 0,
          decoration: const InputDecoration(labelText: 'Fréquence', border: OutlineInputBorder()),
          items: [for (final e in intervallesSauvegarde.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: r.sauvegardeAuto ? (v) => r.modifier((r) => r.intervalleSauvegarde = v ?? 0) : null,
        ),
      ]),
    ]);
  }
}

/// Mots ajoutés au dictionnaire personnel, avec possibilité de les retirer.
class _DictionnairePerso extends StatefulWidget {
  const _DictionnairePerso();

  @override
  State<_DictionnairePerso> createState() => _DictionnairePersoState();
}

class _DictionnairePersoState extends State<_DictionnairePerso> {
  List<String>? _mots;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final m = await Orthographe.instance.lireMotsPerso();
    if (mounted) setState(() => _mots = m);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mots = _mots;
    if (mots == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Dictionnaire personnel (${mots.length} mot${mots.length > 1 ? 's' : ''})', style: theme.textTheme.labelLarge),
      const SizedBox(height: 6),
      if (mots.isEmpty) Text('Aucun mot ajouté pour l\'instant.', style: theme.textTheme.bodySmall),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final m in mots)
          InputChip(
            label: Text(m),
            onDeleted: () async {
              await Orthographe.instance.retirer(m);
              _lire();
            },
            deleteButtonTooltipMessage: 'Retirer du dictionnaire',
          ),
      ]),
    ]);
  }
}

/// Compte Nextcloud pour la synchronisation.
class _SectionNextcloud extends StatefulWidget {
  const _SectionNextcloud();

  @override
  State<_SectionNextcloud> createState() => _SectionNextcloudState();
}

class _SectionNextcloudState extends State<_SectionNextcloud> {
  final s = Synchro.instance;
  late final _adresse = TextEditingController(text: s.compte.adresse);
  late final _utilisateur = TextEditingController(text: s.compte.utilisateur);
  late final _motDePasse = TextEditingController(text: s.compte.motDePasse);
  late final _dossier = TextEditingController(text: s.compte.dossier);
  late bool _active = s.active;
  bool _voir = false;
  bool _test = false;
  String? _resultat;
  bool _ok = false;

  @override
  void dispose() {
    for (final c in [_adresse, _utilisateur, _motDePasse, _dossier]) {
      c.dispose();
    }
    super.dispose();
  }

  CompteNextcloud get _compte => CompteNextcloud(
        adresse: _adresse.text.trim(),
        utilisateur: _utilisateur.text.trim(),
        motDePasse: _motDePasse.text,
        dossier: _dossier.text.trim().isEmpty ? 'Atelier Roman' : _dossier.text.trim(),
      );

  Future<void> _enregistrer() async {
    s.compte = _compte;
    s.active = _active;
    await s.enregistrer();
  }

  Future<void> _tester() async {
    setState(() {
      _test = true;
      _resultat = null;
    });
    try {
      final n = await s.tester(_compte);
      _ok = true;
      _resultat = n == 0
          ? 'Connexion réussie. Le dossier « ${_compte.dossier} » est prêt (vide pour l\'instant).'
          : 'Connexion réussie. Le dossier « ${_compte.dossier} » contient déjà $n fichier${n > 1 ? 's' : ''}.';
      await _enregistrer();
    } catch (e) {
      _ok = false;
      _resultat = '$e';
    }
    if (mounted) setState(() => _test = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    InputDecoration deco(String l, {String? aide}) =>
        InputDecoration(labelText: l, helperText: aide, helperMaxLines: 3, border: const OutlineInputBorder());
    return _section(
      context,
      'Synchronisation Nextcloud',
      [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Synchroniser mes romans avec Nextcloud'),
          subtitle: const Text("À l'ouverture du logiciel, en quittant un roman, et avec le bouton « Synchroniser »."),
          value: _active,
          onChanged: (v) {
            setState(() => _active = v);
            _enregistrer();
          },
        ),
        if (_active) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _adresse,
            keyboardType: TextInputType.url,
            decoration: deco('Adresse du serveur', aide: 'Celle que vous tapez dans le navigateur, ex. https://cloud.exemple.fr'),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          TextField(controller: _utilisateur, decoration: deco('Identifiant Nextcloud'), onChanged: (_) => _enregistrer()),
          const SizedBox(height: 12),
          TextField(
            controller: _motDePasse,
            obscureText: !_voir,
            decoration: deco(
              "Mot de passe d'application",
              aide: 'Dans Nextcloud : votre avatar → Paramètres personnels → Sécurité → « Créer un nouveau mot de passe '
                  "d'application ». Il est rangé sur cet appareil, lisible par vous seul.",
            ).copyWith(
              suffixIcon: IconButton(
                icon: Icon(_voir ? Icons.visibility_off : Icons.visibility),
                tooltip: _voir ? 'Masquer' : 'Afficher',
                onPressed: () => setState(() => _voir = !_voir),
              ),
            ),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dossier,
            decoration: deco('Dossier sur Nextcloud', aide: 'Créé automatiquement s\'il n\'existe pas.'),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton.tonalIcon(
              onPressed: _test ? null : _tester,
              icon: _test
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.wifi_tethering),
              label: const Text('Tester la connexion'),
            ),
          ]),
          if (_resultat != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_resultat!, style: TextStyle(color: _ok ? theme.colorScheme.primary : theme.colorScheme.error)),
            ),
        ],
      ],
      aide: "Tout le dossier des romans (et vos modèles de fiches) est copié sur votre Nextcloud. Un fichier modifié sur deux "
          "appareils n'est jamais écrasé : les deux versions sont gardées.",
    );
  }
}

/// Choix du moteur de dictée et installation des modèles Whisper (hors ligne).
class _SectionDictee extends StatefulWidget {
  const _SectionDictee();

  @override
  State<_SectionDictee> createState() => _SectionDicteeState();
}

class _SectionDicteeState extends State<_SectionDictee> {
  final Map<String, bool> _installes = {};

  /// Modèle en cours de téléchargement et avancement (0 à 1).
  String? _enCours;
  double _avancement = 0;
  String? _erreur;

  static bool get _mobile => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _verifier();
  }

  Future<void> _verifier() async {
    for (final m in modelesWhisper) {
      _installes[m.id] = await modeleInstalle(m);
    }
    if (mounted) setState(() {});
  }

  Future<void> _installer(ModeleWhisper m) async {
    setState(() {
      _enCours = m.id;
      _avancement = 0;
      _erreur = null;
    });
    try {
      await for (final a in installerModele(m)) {
        if (mounted) setState(() => _avancement = a);
      }
      await Reglages.instance.modifier((r) => r.modeleWhisper = m.id);
    } catch (e) {
      final texte = e.toString();
      _erreur = texte.contains('annulé') ? null : 'Échec du téléchargement : ${texte.replaceFirst('Exception: ', '')}';
    }
    _enCours = null;
    await _verifier();
  }

  Future<void> _supprimer(ModeleWhisper m) async {
    await supprimerModeleWhisper(m);
    await _verifier();
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    final whisper = r.moteurDictee == 'whisper' || !_mobile;
    return _section(
      context,
      'Dictée',
      aide: 'Touchez le micro de la barre d\'outils pour dicter. Dites « virgule », « point », « à la ligne »… pour la ponctuation.',
      [
        if (_mobile) ...[
          RadioGroup<String>(
            groupValue: r.moteurDictee,
            onChanged: (v) => r.modifier((r) => r.moteurDictee = v ?? 'systeme'),
            child: const Column(children: [
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: 'systeme',
                title: Text('Reconnaissance du système'),
                subtitle: Text('Celle d\'Android (Google). Rapide, affiche le texte pendant que vous parlez. '
                    'Hors ligne seulement si le pack français est installé sur l\'appareil.'),
              ),
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: 'whisper',
                title: Text('Hors ligne (Whisper)'),
                subtitle: Text('Tout se passe sur l\'appareil, sans Internet. Le texte apparaît phrase par phrase, '
                    'à chaque pause. Nécessite de télécharger un modèle une fois.'),
              ),
            ]),
          ),
          const SizedBox(height: 8),
        ] else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Sur ordinateur, la dictée fonctionne hors ligne avec Whisper. Téléchargez un modèle une fois :',
                style: theme.textTheme.bodyMedium),
          ),
        if (whisper)
          for (final m in modelesWhisper)
            Card.outlined(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(m.titre, style: theme.textTheme.titleSmall)),
                    if (_installes[m.id] == true)
                      Chip(
                        avatar: Icon(r.modeleWhisper == m.id ? Icons.check_circle : Icons.download_done, size: 18),
                        label: Text(r.modeleWhisper == m.id ? 'Utilisé' : 'Installé'),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text('${m.description} Téléchargement : ${m.aTelecharger}, place occupée : ${m.installe}.',
                      style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  if (_enCours == m.id) ...[
                    LinearProgressIndicator(value: _avancement > 0 ? _avancement : null),
                    const SizedBox(height: 6),
                    Row(children: [
                      Text(_avancement >= 0.99 ? 'Installation…' : '${(_avancement * 100).floor()} %'),
                      const Spacer(),
                      TextButton(onPressed: annulerInstallation, child: const Text('Annuler')),
                    ]),
                  ] else
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (_installes[m.id] != true)
                        FilledButton.tonalIcon(
                          onPressed: _enCours == null ? () => _installer(m) : null,
                          icon: const Icon(Icons.download),
                          label: const Text('Télécharger'),
                        )
                      else ...[
                        if (r.modeleWhisper != m.id)
                          FilledButton.tonal(
                            onPressed: () => r.modifier((r) => r.modeleWhisper = m.id),
                            child: const Text('Utiliser ce modèle'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _enCours == null ? () => _supprimer(m) : null,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Supprimer'),
                        ),
                      ],
                    ]),
                ]),
              ),
            ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ],
    );
  }
}
