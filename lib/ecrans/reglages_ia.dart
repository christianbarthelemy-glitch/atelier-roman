// Réglages → Assistant IA : modèle (conseillé, Hugging Face ou fichier),
// mémoire de lecture, et paramètres de génération et d'analyse.
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../ia/assistant.dart';
import '../ia/modeles.dart';
import '../ia/telechargement_ia.dart';
import '../reglages.dart';
import '../src/rust/api/ia.dart';

class ReglagesIa extends StatefulWidget {
  const ReglagesIa({super.key});

  @override
  State<ReglagesIa> createState() => _ReglagesIaState();
}

class _ReglagesIaState extends State<ReglagesIa> {
  InfosMateriel? _materiel;
  List<String> _architectures = const [];
  List<FichierModele> _installes = const [];

  @override
  void initState() {
    super.initState();
    TelechargementsIa.instance.addListener(_actualiser);
    _charger();
  }

  @override
  void dispose() {
    TelechargementsIa.instance.removeListener(_actualiser);
    super.dispose();
  }

  void _actualiser() => _chargerInstalles();

  Future<void> _charger() async {
    _materiel = await infosMateriel();
    _architectures = await architecturesPrisesEnCharge();
    await _chargerInstalles();
  }

  Future<void> _chargerInstalles() async {
    final l = await TelechargementsIa.instance.installes();
    if (mounted) setState(() => _installes = l);
  }

  Verdict? _verdict(FichierModele m) =>
      _materiel == null ? null : evaluer(m, Reglages.instance.iaContexte, _materiel!, _architectures);

  Future<void> _importer() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Modèle GGUF', extensions: ['gguf'])]);
    if (f == null || !mounted) return;
    final taille = await f.length();
    String? projection;
    if (!mounted) return;
    final avecImages = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Lecture des images'),
        content: const Text("Ce modèle a-t-il un fichier de projection d'images (nom commençant par « mmproj ») ? "
            'Il permet de transcrire un manuscrit photographié.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Non')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Oui, le choisir')),
        ],
      ),
    );
    var tailleProjection = 0;
    if (avecImages == true) {
      final p = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Projection mmproj', extensions: ['gguf'])]);
      if (p != null) {
        projection = p.path;
        tailleProjection = await p.length();
      }
    }
    await TelechargementsIa.instance.importer(FichierModele(
      depot: FichierModele.local_,
      fichier: f.path,
      taille: taille,
      projection: projection,
      tailleProjection: tailleProjection,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final choisi = AssistantIa.instance.choisi;
    final dl = TelechargementsIa.instance;
    final autresInstalles = _installes.where((m) => !modelesConseilles.any((c) => c.cle == m.cle)).toList();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Assistant IA', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            "Reformuler, corriger, développer, résumer les chapitres, vérifier la cohérence, lire un manuscrit photographié. "
            "Le modèle tourne sur cet appareil : votre texte n'est jamais envoyé sur Internet. "
            'Seul le téléchargement du modèle (une fois) demande une connexion.',
            style: theme.textTheme.bodySmall,
          ),
          if (_materiel != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Icon(Icons.memory, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cet appareil : ${enGo(_materiel!.ramTotale.toInt())} de mémoire '
                  '(${enGo(_materiel!.ramDisponible.toInt())} libres en ce moment), ${_materiel!.coeurs} cœurs.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ]),
          ],
          const SizedBox(height: 20),
          Text('Modèles conseillés', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final m in modelesConseilles)
            _CarteModele(
              modele: m,
              verdict: _verdict(m),
              installe: _installes.any((i) => i.cle == m.cle),
              actif: choisi?.cle == m.cle,
              telechargement: dl.de(m),
            ),
          if (autresInstalles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Autres modèles installés', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final m in autresInstalles)
              _CarteModele(modele: m, verdict: _verdict(m), installe: true, actif: choisi?.cle == m.cle, telechargement: dl.de(m)),
          ],
          for (final t in dl.enCours.values.where((t) => !modelesConseilles.any((c) => c.cle == t.modele.cle) && !_installes.any((i) => i.cle == t.modele.cle)))
            _CarteModele(modele: t.modele, verdict: _verdict(t.modele), installe: false, actif: false, telechargement: t),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.search),
              label: const Text('Chercher sur Hugging Face'),
              onPressed: _materiel == null
                  ? null
                  : () => showDialog(context: context, builder: (_) => _RechercheHf(materiel: _materiel!, architectures: _architectures)),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Importer un modèle (.gguf)'),
              onPressed: _importer,
            ),
          ]),
          const SizedBox(height: 24),
          Text('Mémoire de lecture', style: theme.textTheme.titleSmall),
          Text(
            "La quantité de texte que l'IA peut lire d'un coup (un chapitre entier pour les résumés et la cohérence). "
            'Plus elle est grande, plus il faut de mémoire. Les chapitres trop longs sont lus en plusieurs fois.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: contextesIa.containsKey(r.iaContexte) ? r.iaContexte : 4096,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [for (final e in contextesIa.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) {
              if (v != null) r.modifier((r) => r.iaContexte = v);
            },
          ),
          if (choisi != null && _verdict(choisi) != null) ...[
            const SizedBox(height: 6),
            _LigneVerdict(_verdict(choisi)!),
          ],
          const SizedBox(height: 24),
          Text('Reformuler et développer', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _Liste('Style', r.iaStyle, stylesIa, (v) => r.modifier((r) => r.iaStyle = v)),
          const SizedBox(height: 10),
          _Liste('Ton', r.iaTon, tonsIa, (v) => r.modifier((r) => r.iaTon = v)),
          const SizedBox(height: 10),
          _Liste('Format de la reformulation', r.iaFormat, formatsIa, (v) => r.modifier((r) => r.iaFormat = v)),
          const SizedBox(height: 10),
          _Liste('Longueur du développement', r.iaLongueur, longueursIa, (v) => r.modifier((r) => r.iaLongueur = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Imiter mon style'),
            subtitle: const Text("Des extraits de votre manuscrit sont donnés en exemple à l'IA (cela prend de la mémoire de lecture)."),
            value: r.iaImiterStyle,
            onChanged: (v) => r.modifier((r) => r.iaImiterStyle = v),
          ),
          const SizedBox(height: 16),
          Text('Analyse des chapitres', style: theme.textTheme.titleSmall),
          Row(children: [
            SizedBox(width: 260, child: Text('Longueur maximale des résumés : ${r.iaResumeMots} mots')),
            Expanded(
              child: Slider(
                value: r.iaResumeMots.toDouble().clamp(30, 200),
                min: 30,
                max: 200,
                divisions: 17,
                label: '${r.iaResumeMots}',
                onChanged: (v) => r.modifier((r) => r.iaResumeMots = v.round()),
              ),
            ),
          ]),
          Row(children: [
            SizedBox(width: 260, child: Text('Moments clés par chapitre : ${r.iaMomentsCles}')),
            Expanded(
              child: Slider(
                value: r.iaMomentsCles.toDouble().clamp(1, 10),
                min: 1,
                max: 10,
                divisions: 9,
                label: '${r.iaMomentsCles}',
                onChanged: (v) => r.modifier((r) => r.iaMomentsCles = v.round()),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Liste extends StatelessWidget {
  const _Liste(this.libelle, this.valeur, this.options, this.onChanged);
  final String libelle;
  final String valeur;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        key: ValueKey('$libelle$valeur'),
        initialValue: options.containsKey(valeur) ? valeur : options.keys.first,
        decoration: InputDecoration(labelText: libelle, border: const OutlineInputBorder()),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}

class _LigneVerdict extends StatelessWidget {
  const _LigneVerdict(this.verdict);
  final Verdict verdict;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icone, couleur) = switch (verdict.compatibilite) {
      Compatibilite.bonne => (Icons.check_circle_outline, Colors.green.shade700),
      Compatibilite.juste => (Icons.warning_amber_outlined, Colors.orange.shade800),
      Compatibilite.insuffisante || Compatibilite.nonPriseEnCharge => (Icons.block, theme.colorScheme.error),
      Compatibilite.inconnue => (Icons.help_outline, theme.colorScheme.outline),
    };
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icone, size: 16, color: couleur),
      const SizedBox(width: 6),
      Expanded(child: Text(verdict.explication, style: theme.textTheme.bodySmall?.copyWith(color: couleur))),
    ]);
  }
}

class _CarteModele extends StatelessWidget {
  const _CarteModele({required this.modele, required this.verdict, required this.installe, required this.actif, this.telechargement});
  final FichierModele modele;
  final Verdict? verdict;
  final bool installe;
  final bool actif;
  final TelechargementIa? telechargement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dl = TelechargementsIa.instance;
    final t = telechargement;
    final enCours = t != null && !t.fini;
    return Card(
      elevation: 0,
      color: actif ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5) : theme.colorScheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(modele.titre, style: theme.textTheme.titleSmall?.copyWith(fontWeight: actif ? FontWeight.bold : null)),
            ),
            if (modele.vision) Tooltip(message: 'Sait lire les images', child: Icon(Icons.image_outlined, size: 18, color: theme.colorScheme.primary)),
            const SizedBox(width: 8),
            Text(enGo(modele.taille + modele.tailleProjection), style: theme.textTheme.bodySmall),
          ]),
          if (modele.description.isNotEmpty) Text(modele.description, style: theme.textTheme.bodySmall),
          if (modele.local) Text(modele.fichier, style: theme.textTheme.bodySmall),
          if (!modele.local && modele.nom == null) Text(modele.depot, style: theme.textTheme.bodySmall),
          if (modele.licence.isNotEmpty) Text('Licence : ${modele.licence}', style: theme.textTheme.bodySmall),
          if (verdict != null) ...[const SizedBox(height: 4), _LigneVerdict(verdict!)],
          if (enCours) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: t.fraction),
            const SizedBox(height: 2),
            Text(
              t.total > 0 ? '${enGo(t.recus)} sur ${enGo(t.total)}' : 'Téléchargement…',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (t?.erreur != null)
            Text('Échec : ${t!.erreur}. Relancez pour reprendre où le téléchargement s\'est arrêté.',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            if (installe && !actif)
              FilledButton.tonal(
                onPressed: () => Reglages.instance.modifier((r) => r.iaModele = modele.versJson()),
                child: const Text('Utiliser'),
              ),
            if (installe && actif) const Chip(avatar: Icon(Icons.check, size: 16), label: Text('Modèle utilisé')),
            if (!installe && !enCours)
              FilledButton.tonalIcon(
                icon: const Icon(Icons.download),
                label: Text(t?.erreur != null ? 'Reprendre' : 'Télécharger'),
                onPressed: verdict?.compatibilite == Compatibilite.nonPriseEnCharge ? null : () => dl.installer(modele),
              ),
            if (enCours) TextButton(onPressed: dl.annuler, child: const Text('Interrompre')),
            if (installe)
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(modele.local ? 'Retirer ce modèle ?' : 'Supprimer ce modèle ?'),
                      content: Text(modele.local
                          ? "Il est retiré de la liste ; le fichier reste où il est."
                          : 'Les fichiers téléchargés (${enGo(modele.taille + modele.tailleProjection)}) sont supprimés de cet appareil.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    if (actif) AssistantIa.instance.liberer();
                    await dl.supprimer(modele);
                  }
                },
                child: Text(modele.local ? 'Retirer' : 'Supprimer'),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Recherche de modèles GGUF sur Hugging Face.
class _RechercheHf extends StatefulWidget {
  const _RechercheHf({required this.materiel, required this.architectures});
  final InfosMateriel materiel;
  final List<String> architectures;

  @override
  State<_RechercheHf> createState() => _RechercheHfState();
}

class _RechercheHfState extends State<_RechercheHf> {
  final _champ = TextEditingController(text: 'gemma 4');
  List<DepotHf>? _depots;
  String? _depot;
  List<FichierModele>? _fichiers;
  String? _erreur;
  bool _attente = false;

  @override
  void initState() {
    super.initState();
    _chercher();
  }

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  Future<void> _chercher() async {
    setState(() {
      _attente = true;
      _erreur = null;
      _depot = null;
      _fichiers = null;
    });
    try {
      final d = await chercherSurHuggingFace(_champ.text);
      if (mounted) setState(() => _depots = d);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Recherche impossible : $e');
    } finally {
      if (mounted) setState(() => _attente = false);
    }
  }

  Future<void> _ouvrir(String depot) async {
    setState(() {
      _attente = true;
      _erreur = null;
      _depot = depot;
      _fichiers = null;
    });
    try {
      final f = await fichiersDuDepot(depot);
      if (mounted) setState(() => _fichiers = f);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Lecture du dépôt impossible : $e');
    } finally {
      if (mounted) setState(() => _attente = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contexte = Reglages.instance.iaContexte;
    return AlertDialog(
      title: Row(children: [
        if (_depot != null)
          IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _depot = null)),
        Expanded(child: Text(_depot ?? 'Modèles sur Hugging Face')),
      ]),
      content: SizedBox(
        width: 640,
        height: 520,
        child: Column(children: [
          if (_depot == null)
            TextField(
              controller: _champ,
              decoration: InputDecoration(
                hintText: 'Nom du modèle (gemma, mistral, qwen…)',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _chercher),
              ),
              onSubmitted: (_) => _chercher(),
            ),
          if (_depot != null)
            Text(
              'Chaque fichier est une version plus ou moins compressée du même modèle : '
              'Q4 est le bon compromis, Q8 est plus fidèle mais deux fois plus lourd.',
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 8),
          if (_attente) const LinearProgressIndicator(),
          if (_erreur != null) Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          Expanded(
            child: _depot == null
                ? ListView(children: [
                    for (final d in _depots ?? const <DepotHf>[])
                      ListTile(
                        dense: true,
                        title: Text(d.id),
                        subtitle: Text('${d.telechargements} téléchargements · ${d.jaime} ♥'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _ouvrir(d.id),
                      ),
                  ])
                : ListView(children: [
                    if (_fichiers != null && _fichiers!.isEmpty) const ListTile(title: Text('Aucun fichier GGUF utilisable dans ce dépôt.')),
                    for (final f in _fichiers ?? const <FichierModele>[])
                      Builder(builder: (context) {
                        final v = evaluer(f, contexte, widget.materiel, widget.architectures);
                        return ListTile(
                          title: Text(f.fichier.split('/').last),
                          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text([
                              enGo(f.taille + f.tailleProjection),
                              if (f.architecture.isNotEmpty) f.architecture,
                              if (f.vision) 'lit les images',
                              if (f.licence.isNotEmpty) 'licence ${f.licence}',
                            ].join(' · ')),
                            _LigneVerdict(v),
                          ]),
                          trailing: FilledButton.tonal(
                            onPressed: v.compatibilite == Compatibilite.nonPriseEnCharge || v.compatibilite == Compatibilite.insuffisante
                                ? null
                                : () {
                                    TelechargementsIa.instance.installer(f);
                                    Navigator.of(context).pop();
                                  },
                            child: const Text('Télécharger'),
                          ),
                        );
                      }),
                  ]),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer'))],
    );
  }
}
