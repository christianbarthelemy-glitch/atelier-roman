import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'liste_centree.dart';

import '../date_souple.dart';
import '../ia/assistant.dart';
import '../ia/fiches_ia.dart';
import '../modele.dart';
import '../modifications.dart';
import '../reglages.dart';
import '../synchro.dart';
import '../src/rust/api/projet.dart';
import '../src/rust/api/idees.dart' show listerRelations, RelationInfo;
import '../stockage.dart';
import '../types_relations.dart';
import 'chronologie.dart' show AnnuaireFiches;
import 'editeur.dart' show imageDuProjet;
import 'dialogue_ia.dart';
import 'fiche_ia.dart';
import 'icone_ia.dart';

/// Formulaire d'une fiche, généré à partir de son modèle (`modeles/<type>.schema.json`).
class FormulaireFiche extends StatefulWidget {
  const FormulaireFiche({
    super.key,
    required this.projet,
    required this.chemin,
    required this.onModifie,
    this.onOuvrirFiche,
    this.onFicheCreee,
    this.onSupprimer,
    this.onRenommerPartout,
  });
  final ProjetInfo projet;
  final String chemin;
  final VoidCallback onModifie;
  final void Function(String chemin)? onOuvrirFiche;

  /// Une fiche vient d'être créée (clone) : recharger le roman et l'ouvrir.
  final Future<void> Function(String chemin)? onFicheCreee;

  /// Retire la fiche du roman (mise de côté dans le dossier de l'application).
  final Future<void> Function(String chemin)? onSupprimer;

  /// Ouvre le remplacement dans tout le manuscrit (ancien nom → nouveau).
  final void Function(String ancien, String nouveau)? onRenommerPartout;

  @override
  State<FormulaireFiche> createState() => _FormulaireFicheState();
}

class _FormulaireFicheState extends State<FormulaireFiche> {
  Map<String, dynamic> _meta = {};
  final _notes = TextEditingController();
  final Map<String, TextEditingController> _champsTexte = {};
  bool _charge = false;
  bool _modifie = false;
  String? _erreur;
  Timer? _minuterie;

  /// Onglet affiché, quand le modèle en définit.
  int _onglet = 0;
  List<RelationInfo> _toutesRelations = [];
  List<TypeRelation> _types = typesRelationsParDefaut();

  /// Les fiches de la même lignée (clones à d'autres époques), celle-ci comprise.
  List<({String chemin, String nom, String epoque})> _epoques = [];

  TypeFicheInfo? get _type =>
      widget.projet.typesFiches.where((t) => widget.chemin.startsWith('fiches/${t.id}/')).firstOrNull;
  late final Modele? _modele = _type == null ? null : Modele.depuisJson(_type!.modeleJson);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final d = await lireDocument(racine: widget.projet.racine, chemin: widget.chemin);
      _meta = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
      _nomInitial = '${_meta['nom'] ?? ''}'.trim();
      _notes.text = d.corps;
      setState(() => _charge = true);
      await _chargerEpoques();
      final r = await listerRelations(dossier: widget.projet.racine, modelesAppli: await dossierModelesAppli());
      final types = await typesRelations(widget.projet.racine);
      if (mounted) {
        setState(() {
          _toutesRelations = r;
          _types = types;
        });
      }
    } catch (e) {
      setState(() => _erreur = '$e');
    }
  }

  /// Lit les fiches du même type pour retrouver les autres époques de celle-ci
  /// (liées par `clone_de`).
  Future<void> _chargerEpoques() async {
    final type = _type;
    if (type == null) return;
    final parent = <String, String?>{};
    final infos = <String, ({String nom, String epoque})>{};
    for (final f in type.fiches) {
      try {
        final m = f.chemin == widget.chemin
            ? _meta
            : (jsonDecode((await lireDocument(racine: widget.projet.racine, chemin: f.chemin)).metaJson) as Map);
        parent[f.chemin] = m['clone_de'] as String?;
        infos[f.chemin] = (nom: f.nom, epoque: '${m['epoque'] ?? ''}');
      } catch (_) {}
    }
    String racine(String c) {
      final vus = <String>{};
      while (parent[c] != null && infos.containsKey(parent[c]) && vus.add(c)) {
        c = parent[c]!;
      }
      return c;
    }

    final ici = racine(widget.chemin);
    final liste = [
      for (final c in infos.keys)
        if (racine(c) == ici) (chemin: c, nom: infos[c]!.nom, epoque: infos[c]!.epoque),
    ]..sort((a, b) => a.epoque.compareTo(b.epoque));
    if (mounted) setState(() => _epoques = liste.length > 1 ? liste : []);
  }

  /// Nom au chargement (ou après la dernière proposition de remplacement).
  String _nomInitial = '';
  bool _nomEnSaisie = false;
  Timer? _minuterieNom;

  /// Remplacements proposés après un changement de nom : le nom complet, puis chaque
  /// mot qui change quand les deux noms ont autant de mots (« Morvan » → « Lebrun »).
  List<(String, String)> get _renommages {
    final ancien = _nomInitial, nouveau = '${_meta['nom'] ?? ''}'.trim();
    if (ancien.isEmpty || nouveau.isEmpty || ancien == nouveau) return const [];
    final a = ancien.split(RegExp(r'\s+')), n = nouveau.split(RegExp(r'\s+'));
    return [
      (ancien, nouveau),
      if (a.length == n.length && a.length > 1)
        for (var i = 0; i < a.length; i++)
          if (a[i] != n[i] && a[i].length > 1) (a[i], n[i]),
    ];
  }

  Widget _bandeauRenommer(ThemeData theme) {
    final r = _renommages;
    if (r.isEmpty || _nomEnSaisie || widget.onRenommerPartout == null) return const SizedBox.shrink();
    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vous avez renommé « ${r.first.$1} » en « ${r.first.$2} ». Remplacer aussi dans le manuscrit ?'),
          const SizedBox(height: 4),
          Text("Chaque bouton ouvre la recherche dans tout le manuscrit (mots entiers, majuscules respectées) : "
              "vous voyez les passages avant de tout remplacer.", style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (a, n) in r)
              FilledButton.tonal(
                onPressed: () async {
                  await _enregistrer();
                  widget.onRenommerPartout!(a, n);
                },
                child: Text('« $a » → « $n »'),
              ),
            TextButton(onPressed: () => setState(() => _nomInitial = '${_meta['nom'] ?? ''}'.trim()), child: const Text('Non merci')),
          ]),
        ]),
      ),
    );
  }

  bool get _estPersonnage =>
      _type?.id == 'personnages' || (_modele?.titreSingulier.toLowerCase().contains('personnage') ?? false);

  String get _nom => '${_meta['nom'] ?? ''}'.trim().isEmpty
      ? widget.projet.typesFiches.expand((t) => t.fiches).where((f) => f.chemin == widget.chemin).firstOrNull?.nom ?? ''
      : '${_meta['nom']}'.trim();

  Future<void> _genererIa() async {
    final modele = _modele;
    if (modele == null) return;
    final r = await DialogueGenererFiche.ouvrir(context, projet: widget.projet, modele: modele, meta: Map.of(_meta), notes: _notes.text);
    if (r == null || r.isEmpty) return;
    for (final e in r.entries) {
      _champsTexte[e.key]?.text = e.value is String ? e.value as String : '${e.value}';
      _changer(e.key, e.value);
    }
    await _enregistrer();
  }

  List<EchangeQa> get _qa => [
        for (final j in (_meta['qa'] as List?) ?? const []) ?EchangeQa.depuisJson(j),
      ];

  Future<void> _ouvrirQa() async {
    final r = await DialogueQa.ouvrir(context, projet: widget.projet, nom: _nom, meta: Map.of(_meta), notes: _notes.text);
    if (r == null || r.isEmpty) return;
    _changer('qa', [for (final e in [..._qa, ...r]) e.versJson()]);
    await _enregistrer();
  }

  Future<void> _cloner() async {
    final type = _type;
    if (type == null) return;
    final r = await showDialog<({String nom, String epoque, String epoqueOrigine})>(
      context: context,
      builder: (_) => _DialogueClone(nom: _nom, epoqueOrigine: '${_meta['epoque'] ?? ''}'),
    );
    if (r == null) return;
    try {
      if (r.epoqueOrigine != '${_meta['epoque'] ?? ''}') {
        _controleurTexte('epoque').text = r.epoqueOrigine;
        _changer('epoque', r.epoqueOrigine);
      }
      await _enregistrer();
      final copie = Map<String, dynamic>.of(_meta)
        ..remove('qa')
        ..['nom'] = r.nom
        ..['epoque'] = r.epoque
        ..['clone_de'] = widget.chemin;
      if (r.epoque.isEmpty) copie.remove('epoque');
      final c = await creerFiche(racine: widget.projet.racine, typeFiche: type.id, nom: r.nom);
      await ecrireDocument(racine: widget.projet.racine, chemin: c, metaJson: jsonEncode(copie), corps: _notes.text);
      if (widget.onFicheCreee != null) {
        await widget.onFicheCreee!(c);
      } else {
        widget.onModifie();
      }
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Widget _barreActions(ThemeData theme) => Wrap(spacing: 8, runSpacing: 8, children: [
        if (_modele != null)
          FilledButton.tonalIcon(
            onPressed: _genererIa,
            icon: const IconeIa(size: 18),
            label: const Text('Générer / compléter'),
          ),
        if (_estPersonnage)
          FilledButton.tonalIcon(
            onPressed: _ouvrirQa,
            icon: const Icon(Icons.forum_outlined, size: 18),
            label: const Text('Q&A'),
          ),
        OutlinedButton.icon(
          onPressed: _cloner,
          icon: const Icon(Icons.history_toggle_off, size: 18),
          label: const Text('Autre époque…'),
        ),
        MenuAnchor(
          builder: (context, c, _) => IconButton(
            tooltip: 'Plus',
            icon: const Icon(Icons.more_vert),
            onPressed: () => c.isOpen ? c.close() : c.open(),
          ),
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(Icons.edit_calendar_outlined),
              onPressed: _renommerEpoque,
              child: const Text('Renommer cette époque…'),
            ),
            if (widget.onSupprimer != null)
              MenuItemButton(
                leadingIcon: const Icon(Icons.delete_outline),
                onPressed: _supprimer,
                child: Text(_epoques.isNotEmpty ? 'Supprimer cette époque…' : 'Supprimer la fiche…'),
              ),
          ],
        ),
      ]);

  /// Change l'époque et le nom de la fiche ensemble.
  Future<void> _renommerEpoque() async {
    final r = await showDialog<({String nom, String epoque})>(
      context: context,
      builder: (_) => _DialogueEpoque(nom: _nom, epoque: '${_meta['epoque'] ?? ''}'),
    );
    if (r == null) return;
    _controleurTexte('epoque').text = r.epoque;
    _changer('epoque', r.epoque);
    if (r.nom.isNotEmpty && r.nom != _nom) {
      _controleurTexte('nom').text = r.nom;
      _changer('nom', r.nom);
    }
    await _enregistrer();
    await _chargerEpoques();
  }

  /// Supprime la fiche. Les autres époques restent reliées entre elles.
  Future<void> _supprimer() async {
    final autres = _epoques.where((e) => e.chemin != widget.chemin).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Supprimer « $_nom » ?'),
        content: SizedBox(
          width: 460,
          child: Text([
            "La fiche quitte le roman. Une copie est rangée dans le dossier de l'application (elements-supprimes), au cas où.",
            if (autres.isNotEmpty) 'Les autres époques (${autres.map((e) => e.nom).join(', ')}) sont gardées et restent reliées.',
          ].join('\n\n')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _enregistrer();
      // Les fiches copiées depuis celle-ci se rattachent à celle dont elle était la copie,
      // ou, à défaut, à la première d'entre elles.
      final parent = _meta['clone_de'] as String?;
      String? nouvelleRacine = parent;
      for (final e in autres) {
        final d = await lireDocument(racine: widget.projet.racine, chemin: e.chemin);
        final m = (jsonDecode(d.metaJson) as Map).cast<String, dynamic>();
        if (m['clone_de'] != widget.chemin) continue;
        if (nouvelleRacine == null) {
          nouvelleRacine = e.chemin;
          m.remove('clone_de');
        } else {
          m['clone_de'] = nouvelleRacine;
        }
        await ecrireDocument(racine: widget.projet.racine, chemin: e.chemin, metaJson: jsonEncode(m), corps: d.corps);
      }
      _modifie = false;
      _minuterie?.cancel();
      await widget.onSupprimer!(widget.chemin);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Widget _champEpoque(ThemeData theme) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: _controleurTexte('epoque'),
          decoration: const InputDecoration(
            labelText: 'Époque',
            helperText: 'Facultatif. Le moment du roman que décrit cette fiche : 1968, 2028-05, « à 60 ans »…',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.schedule),
          ),
          onChanged: (t) => _changer('epoque', t.trim()),
        ),
        if (_epoques.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Autres époques', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _epoques)
              if (e.chemin == widget.chemin)
                Chip(label: Text(_libelleEpoque(e.nom, e.epoque)), avatar: const Icon(Icons.check, size: 16))
              else
                ActionChip(
                  label: Text(_libelleEpoque(e.nom, e.epoque)),
                  onPressed: widget.onOuvrirFiche == null ? null : () => widget.onOuvrirFiche!(e.chemin),
                ),
          ]),
        ],
      ]);

  /// « Alice (1910) » plutôt que « Alice (1910) · 1910 ».
  static String _libelleEpoque(String nom, String epoque) =>
      epoque.isEmpty || nom.contains(epoque) ? nom : '$nom · $epoque';

  Widget _sectionQa(ThemeData theme) {
    final qa = _qa;
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        leading: const Icon(Icons.forum_outlined),
        title: Text('Q&A (${qa.length})'),
        subtitle: const Text('Questions posées au personnage et ses réponses'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
        children: [
          for (final (i, e) in qa.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(e.question, style: theme.textTheme.labelLarge),
              subtitle: SelectableText(e.reponse),
              trailing: IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.delete_outline),
                onPressed: () {
                  final l = qa..removeAt(i);
                  _changer('qa', l.isEmpty ? null : [for (final e in l) e.versJson()]);
                },
              ),
            ),
        ],
      ),
    );
  }

  TextEditingController _controleurTexte(String cle) => _champsTexte.putIfAbsent(
        cle,
        () => TextEditingController(text: _meta[cle] == null ? '' : '${_meta[cle]}'),
      );

  void _changer(String cle, Object? valeur) {
    if (cle == 'nom') {
      _nomEnSaisie = true;
      _minuterieNom?.cancel();
      _minuterieNom = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _nomEnSaisie = false);
      });
    }
    setState(() {
      if (valeur == null || valeur == '') {
        _meta.remove(cle);
      } else {
        _meta[cle] = valeur;
      }
    });
    _planifier();
  }

  void _planifier() {
    _modifie = true;
    Modifications.instance.modifie(this, _enregistrer);
    if (Reglages.instance.intervalleSauvegarde <= 0) _minuterie?.cancel();
    if (!Reglages.instance.sauvegardeAuto) return;
    if (Reglages.instance.intervalleSauvegarde > 0 && (_minuterie?.isActive ?? false)) return;
    _minuterie = Timer(Reglages.instance.delaiSauvegarde, _enregistrer);
  }

  Future<void> _enregistrer() async {
    _minuterie?.cancel();
    if (!_modifie) return;
    _modifie = false;
    try {
      await ecrireDocument(
        racine: widget.projet.racine,
        chemin: widget.chemin,
        metaJson: jsonEncode(_meta),
        corps: _notes.text,
      );
      Modifications.instance.enregistre(this);
      widget.onModifie();
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  @override
  void dispose() {
    if (_modifie) {
      suivreEnregistrement(_enregistrer());
    } else {
      Modifications.instance.oublier(this);
    }
    _minuterie?.cancel();
    _minuterieNom?.cancel();
    _notes.dispose();
    for (final c in _champsTexte.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Champs de texte qui peuvent recevoir la description d'une image.
  static const _cleNotes = '\u0000notes';

  Future<void> _decrireImage(String src) async {
    final champs = [for (final c in _modele?.champs ?? const <Champ>[]) if (c.sorte == SorteChamp.texte || c.estTexteLong) c];
    final cibles = {for (final c in champs) c.cle: c.titre, _cleNotes: 'Notes'};
    bool parle(Champ c) => RegExp(r'descri|physique|apparence|portrait|aspect|visage', caseSensitive: false).hasMatch('${c.cle} ${c.titre}');
    final cible = champs.where(parle).firstOrNull?.cle ?? champs.where((c) => c.estTexteLong).firstOrNull?.cle ?? _cleNotes;
    final racine = widget.projet.racine;
    final chemin = '$racine${Platform.pathSeparator}${src.replaceAll('/', Platform.pathSeparator)}';
    final r = await DialogueIa.ouvrir(
      context,
      action: ActionIa.decrireImage,
      image: chemin,
      cibles: cibles,
      cible: cible,
      consigne: (o, demande) async => consigneDecrireImage(
        demande: demande,
        sujet: _nom,
        options: o,
        extraits: o.imiter ? await extraitsDeStyle(widget.projet) : null,
      ),
    );
    if (r == null || !mounted) return;
    final cle = r.cible ?? cible;
    if (cle == _cleNotes) {
      final avant = _notes.text.trimRight();
      _notes.text = r.remplacer || avant.isEmpty ? r.texte : '$avant\n\n${r.texte}';
      _planifier();
      setState(() {});
    } else {
      final avant = '${_meta[cle] ?? ''}'.trimRight();
      final texte = r.remplacer || avant.isEmpty ? r.texte : '$avant\n\n${r.texte}';
      _controleurTexte(cle).text = texte;
      _changer(cle, texte);
    }
    await _enregistrer();
  }

  Future<void> _choisirImage(String cle) async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'], uniformTypeIdentifiers: ['public.image']),
    ]);
    if (f == null) return;
    try {
      _changer(cle, await importerMedia(racine: widget.projet.racine, source: f.path));
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    }
  }

  Widget _champ(Champ champ) {
    final valeur = _meta[champ.cle];
    if (champ.estImage) {
      final src = valeur is String && valeur.isNotEmpty ? valeur : null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(champ.titre, style: Theme.of(context).textTheme.labelLarge),
        if (champ.description.isNotEmpty) Text(champ.description, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
          if (src != null)
            FutureBuilder(
              future: imageDuProjet(widget.projet.racine, src),
              builder: (context, s) => s.hasData
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(s.data!, height: 200, fit: BoxFit.cover),
                    )
                  : const SizedBox(width: 120, height: 120),
            ),
          OutlinedButton(onPressed: () => _choisirImage(champ.cle), child: Text(src == null ? 'Choisir une image…' : 'Changer…')),
          if (src != null)
            FilledButton.tonalIcon(
              onPressed: () => _decrireImage(src),
              icon: const IconeIa(size: 18),
              label: const Text("Décrire avec l'IA"),
            ),
          if (src != null) TextButton(onPressed: () => _changer(champ.cle, null), child: const Text('Retirer')),
        ]),
      ]);
    }
    final aide = champ.description.isEmpty ? null : champ.description;
    if (champ.estCase) {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(champ.titre),
        subtitle: aide == null ? null : Text(aide),
        value: valeur == true,
        onChanged: (v) => _changer(champ.cle, v == true ? true : null),
      );
    }
    if (champ.estDate) {
      final date = valeur is String ? DateTime.tryParse(valeur) : null;
      return InputDecorator(
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        child: Row(children: [
          Expanded(
            child: Text(date == null
                ? (valeur is String && valeur.isNotEmpty ? valeur : '—')
                : MaterialLocalizations.of(context).formatFullDate(date)),
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'Choisir une date',
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: date ?? DateTime.now(),
                firstDate: DateTime(1),
                lastDate: DateTime(9999),
              );
              if (d != null) {
                _changer(champ.cle, '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
              }
            },
          ),
          if (valeur != null)
            IconButton(icon: const Icon(Icons.clear), tooltip: 'Effacer', onPressed: () => _changer(champ.cle, null)),
        ]),
      );
    }
    if (champ.estDateSouple) {
      final texte = valeur is String ? valeur : (valeur == null ? '' : '$valeur');
      final ctrl = _controleurTexte(champ.cle);
      final lue = DateSouple.lire(texte);
      final theme = Theme.of(context);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: champ.titre,
            hintText: 'Par exemple : 12 mars 1908, vers 1908, printemps 1912',
            helperText: aide,
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: const Icon(Icons.calendar_month_outlined),
              tooltip: 'Choisir une date',
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: lue.pourCalendrier ?? DateTime.now(),
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999),
                );
                if (d == null) return;
                final t = DateSouple.ecrire(d);
                ctrl.text = t;
                _changer(champ.cle, t);
              },
            ),
          ),
          onChanged: (t) => _changer(champ.cle, t.trim().isEmpty ? null : t),
        ),
        if (texte.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Row(children: [
              Icon(lue.comprise ? Icons.event_available_outlined : Icons.help_outline,
                  size: 14, color: lue.comprise ? theme.colorScheme.primary : theme.colorScheme.outline),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  lue.comprise
                      ? 'Compris : ${lue.comprehension} (sert à la chronologie)'
                      : 'Gardé tel quel : sans année, ce texte ne sert pas à la chronologie',
                  style: theme.textTheme.bodySmall?.copyWith(color: lue.comprise ? null : theme.colorScheme.outline),
                ),
              ),
            ]),
          ),
      ]);
    }
    if (champ.estChoix) {
      return DropdownButtonFormField<String>(
        key: ValueKey('${champ.cle}=$valeur'),
        initialValue: champ.choix.contains(valeur) ? valeur as String : null,
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final c in champ.choix) DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) => _changer(champ.cle, v),
      );
    }
    if (champ.estLienFiche) {
      final fiches = widget.projet.typesFiches
          .where((t) => champ.typeFicheLiee == null || t.id == champ.typeFicheLiee)
          .expand((t) => t.fiches)
          .toList();
      return DropdownButtonFormField<String>(
        key: ValueKey('${champ.cle}=$valeur'),
        initialValue: fiches.any((f) => f.chemin == valeur) ? valeur as String : null,
        decoration: InputDecoration(labelText: champ.titre, helperText: aide, border: const OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: null, child: Text('—')),
          for (final f in fiches) DropdownMenuItem(value: f.chemin, child: Text(f.nom)),
        ],
        onChanged: (v) => _changer(champ.cle, v),
      );
    }
    return TextField(
      controller: _controleurTexte(champ.cle),
      decoration: InputDecoration(labelText: champ.titre, helperText: aide, helperMaxLines: 3, border: const OutlineInputBorder()),
      keyboardType: champ.estNombre ? TextInputType.number : TextInputType.multiline,
      minLines: champ.estTexteLong ? 3 : 1,
      maxLines: champ.estTexteLong ? 8 : 1,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (t) => _changer(champ.cle, champ.estNombre ? num.tryParse(t.replaceAll(',', '.')) : t),
    );
  }

  /// Relations écrites dans cette fiche : `relations: [{fiche, type, note}]`.
  List<Map<String, dynamic>> get _relations => [
        for (final r in (_meta['relations'] as List?) ?? const [])
          if (r is Map) r.cast<String, dynamic>(),
      ];

  void _ecrireRelations(List<Map<String, dynamic>> v) => _changer('relations', v.isEmpty ? null : v);

  Future<void> _editerRelation([int? indice]) async {
    // Relit les natures à chaque ouverture : une relation ou un type créé ailleurs
    // (écran Relations du manuscrit, réglages) doit être proposé tout de suite.
    try {
      final r = await listerRelations(dossier: widget.projet.racine, modelesAppli: await dossierModelesAppli());
      final types = await typesRelations(widget.projet.racine);
      _toutesRelations = r;
      _types = types;
    } catch (_) {}
    if (!mounted) return;
    final liste = _relations;
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => DialogueRelation(
        projet: widget.projet,
        depuis: widget.chemin,
        initiale: indice == null ? null : liste[indice],
        natures: {
          for (final t in _types) t.nom,
          for (final r in _toutesRelations) r.nature,
          for (final r in liste) '${r['type'] ?? ''}',
        }.where((n) => n.isNotEmpty).toList(),
      ),
    );
    if (r == null) return;
    indice == null ? liste.add(r) : liste[indice] = r;
    _ecrireRelations(liste);
  }

  Widget _sectionRelations(ThemeData theme) {
    final annuaire = AnnuaireFiches(widget.projet);
    final liste = _relations;
    final entrantes = _toutesRelations.where((r) => r.vers == widget.chemin && r.de != widget.chemin).toList();
    final nomIci = (_meta['nom'] as String?) ?? 'cette fiche';
    Widget lien(String chemin) => InkWell(
          onTap: widget.onOuvrirFiche == null ? null : () => widget.onOuvrirFiche!(chemin),
          child: Text(annuaire.nom(chemin), style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Relations', style: theme.textTheme.titleMedium)),
        TextButton.icon(onPressed: () => _editerRelation(), icon: const Icon(Icons.add_link), label: const Text('Ajouter une relation')),
      ]),
      if (liste.isEmpty && entrantes.isEmpty)
        Text('Aucune relation. Exemple : « sœur de » Jean, « habite à » Le port.', style: theme.textTheme.bodySmall),
      for (final (i, r) in liste.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(AnnuaireFiches.icone(annuaire.fiches['${r['fiche']}']?.typeId ?? '')),
          title: Wrap(spacing: 6, children: [Text('${r['type'] ?? ''}'), lien('${r['fiche']}')]),
          subtitle: '${r['note'] ?? ''}'.isEmpty ? null : Text('${r['note']}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit_outlined), onPressed: () => _editerRelation(i)),
            IconButton(
              tooltip: 'Retirer',
              icon: const Icon(Icons.link_off),
              onPressed: () => _ecrireRelations(liste..removeAt(i)),
            ),
          ]),
        ),
      if (entrantes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Indiquées dans d\'autres fiches', style: theme.textTheme.labelLarge),
        for (final r in entrantes)
          if (inverseDe(r.nature, _types) case final inverse?)
            // Inverse connu : « enfant de Jean » plutôt que « Jean parent de Alice ».
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(AnnuaireFiches.icone(annuaire.fiches[r.de]?.typeId ?? '')),
              title: Wrap(spacing: 6, children: [Text(inverse), lien(r.de)]),
              subtitle: Text([if (r.note.isNotEmpty) r.note, 'indiqué dans la fiche de ${annuaire.nom(r.de)}'].join(' · ')),
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(AnnuaireFiches.icone(annuaire.fiches[r.de]?.typeId ?? '')),
              title: Wrap(spacing: 6, children: [lien(r.de), Text(r.nature), Text(nomIci)]),
              subtitle: r.note.isEmpty ? null : Text(r.note),
            ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_erreur != null) return Center(child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)));
    if (!_charge) return const Center(child: CircularProgressIndicator());
    final modele = _modele;
    return ListeCentree(largeurMax: 720, padding: const EdgeInsets.all(24),
          children: [
            Row(children: [
              Expanded(child: Text((modele?.titreSingulier ?? 'Fiche').toUpperCase(), style: theme.textTheme.labelMedium)),
              if (!Reglages.instance.sauvegardeAuto)
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await _enregistrer();
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Enregistrer'),
                ),
            ]),
            const SizedBox(height: 12),
            _bandeauRenommer(theme),
            _barreActions(theme),
            const SizedBox(height: 16),
            _champEpoque(theme),
            const SizedBox(height: 16),
            if (_estPersonnage && _qa.isNotEmpty) ...[_sectionQa(theme), const SizedBox(height: 16)],
            // Les relations sont dans le dernier onglet, même quand le modèle n'en définit pas.
            Builder(builder: (context) {
              final onglets = [if (modele != null && modele.onglets.isNotEmpty) ...modele.onglets else 'Fiche'];
              final relations = onglets.length;
              final courant = _onglet.clamp(0, relations);
              final n = _relations.length +
                  _toutesRelations.where((r) => r.vers == widget.chemin && r.de != widget.chemin).length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DefaultTabController(
                  key: ValueKey('onglets-${onglets.length}'),
                  length: relations + 1,
                  initialIndex: courant,
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    onTap: (i) => setState(() => _onglet = i),
                    tabs: [for (final o in onglets) Tab(text: o), Tab(text: n > 0 ? 'Relations ($n)' : 'Relations')],
                  ),
                ),
                const SizedBox(height: 20),
                if (courant == relations)
                  Card.outlined(
                    margin: EdgeInsets.zero,
                    child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 8), child: _sectionRelations(theme)),
                  )
                else ...[
                  if (modele != null)
                    for (final champ in modele.onglets.isEmpty ? modele.champs : modele.champsDe(onglets[courant])) ...[
                      _champ(champ),
                      const SizedBox(height: 16),
                    ],
                  TextField(
                      controller: _notes,
                      decoration: const InputDecoration(labelText: 'Notes libres', border: OutlineInputBorder(), alignLabelWithHint: true),
                      minLines: 6,
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _planifier(),
                    ),
                ],
              ]);
            }),
            const SizedBox(height: 16),
            Text(
              _type?.source == 'roman'
                  ? 'Les champs viennent du modèle propre à ce roman. Pour les changer : bouton ⚙ Réglages, onglet « Modèles de fiches ».'
                  : "Les champs viennent du modèle de l'application. Pour les changer : bouton ⚙ Réglages, onglet « Modèles de fiches ».",
              style: theme.textTheme.bodySmall,
            ),
          ],
        );
  }
}

/// Fenêtre d'une relation. Sans [depuis], on choisit aussi la fiche de départ ;
/// elle est alors renvoyée sous la clé `de`.
class DialogueRelation extends StatefulWidget {
  const DialogueRelation({super.key, required this.projet, this.depuis, required this.natures, this.initiale});
  final ProjetInfo projet;
  final String? depuis;
  final List<String> natures;
  final Map<String, dynamic>? initiale;

  @override
  State<DialogueRelation> createState() => DialogueRelationState();
}

class DialogueRelationState extends State<DialogueRelation> {
  late String? _fiche = widget.initiale?['fiche'] as String?;
  late String? _de = widget.depuis ?? widget.initiale?['de'] as String?;
  late final _nature = TextEditingController(text: '${widget.initiale?['type'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.initiale?['note'] ?? ''}');

  void _valider() {
    if (_de == null || _fiche == null || _fiche == _de || _nature.text.trim().isEmpty) return;
    Navigator.of(context).pop(<String, dynamic>{
      if (widget.depuis == null) 'de': _de,
      'fiche': _fiche,
      'type': _nature.text.trim(),
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final annuaire = AnnuaireFiches(widget.projet);
    final toutes = annuaire.fiches.entries.toList()
      ..sort((a, b) => a.value.nom.toLowerCase().compareTo(b.value.nom.toLowerCase()));
    final fiches = toutes.where((e) => e.key != _de).toList();
    DropdownMenuItem<String> entree(MapEntry<String, ({String nom, String type, String typeId})> e) => DropdownMenuItem(
          value: e.key,
          child: Row(children: [
            Icon(AnnuaireFiches.icone(e.value.typeId), size: 18),
            const SizedBox(width: 8),
            Text(e.value.nom),
            const SizedBox(width: 6),
            Text('(${e.value.type})', style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
    return AlertDialog(
      title: Text(widget.initiale == null ? 'Nouvelle relation' : 'Relation'),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.depuis == null) ...[
            DropdownButtonFormField<String>(
              initialValue: _de,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Qui (ou quoi)'),
              items: [for (final e in toutes) entree(e)],
              onChanged: (v) => setState(() => _de = v),
            ),
            const SizedBox(height: 12),
          ],
          Autocomplete<String>(
            initialValue: _nature.value,
            optionsBuilder: (v) {
              final q = simplifierTexte(v.text.trim());
              return widget.natures.where((n) => simplifierTexte(n).contains(q));
            },
            onSelected: (v) => _nature.text = v,
            fieldViewBuilder: (context, c, focus, _) => TextField(
              controller: c,
              focusNode: focus,
              autofocus: true,
              onChanged: (v) => _nature.text = v,
              decoration: const InputDecoration(labelText: 'Nature du lien', helperText: 'Par exemple : sœur de, habite à, rival de'),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: fiches.any((e) => e.key == _fiche) ? _fiche : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Avec'),
            items: [for (final e in fiches) entree(e)],
            onChanged: (v) => setState(() => _fiche = v),
          ),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'Précision (facultatif)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _valider, child: const Text('Valider')),
      ],
    );
  }
}

/// Minuscules sans accents, pour chercher « soeur » et trouver « sœur ».
String simplifierTexte(String s) {
  const de = 'àâäáãéèêëíìîïóòôöõúùûüçÿñ';
  const vers = 'aaaaaeeeeiiiiooooouuuucyn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(c == 'œ' ? 'oe' : c == 'æ' ? 'ae' : i >= 0 ? vers[i] : c);
  }
  return b.toString();
}

/// Cloner une fiche pour la décrire à une autre époque du roman.
class _DialogueClone extends StatefulWidget {
  const _DialogueClone({required this.nom, required this.epoqueOrigine});
  final String nom;
  final String epoqueOrigine;

  @override
  State<_DialogueClone> createState() => _DialogueCloneState();
}

class _DialogueCloneState extends State<_DialogueClone> {
  late final _nom = TextEditingController(text: nomSansPrecision(widget.nom));
  final _epoque = TextEditingController();
  late final _origine = TextEditingController(text: widget.epoqueOrigine);

  /// Le nom suit l'époque tapée, tant que l'auteur ne l'a pas changé lui-même.
  bool _nomLibre = false;

  void _epoqueChangee(String e) {
    if (_nomLibre) return;
    final base = nomSansPrecision(widget.nom);
    _nom.text = e.trim().isEmpty ? base : '$base (${e.trim()})';
  }

  @override
  void dispose() {
    _nom.dispose();
    _epoque.dispose();
    _origine.dispose();
    super.dispose();
  }

  void _valider() {
    if (_nom.text.trim().isEmpty) return;
    Navigator.of(context).pop((nom: _nom.text.trim(), epoque: _epoque.text.trim(), epoqueOrigine: _origine.text.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Décrire à une autre époque'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              "Une copie de la fiche est créée : vous pourrez y changer l'image et tous les champs. "
              'Les deux fiches restent liées (« Autres époques »).',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _origine,
              decoration: InputDecoration(labelText: 'Époque de « ${widget.nom} »', hintText: 'Ex. : 1968, à 28 ans'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _epoque,
              autofocus: true,
              onChanged: _epoqueChangee,
              decoration: const InputDecoration(labelText: 'Époque de la nouvelle fiche', hintText: 'Ex. : 2028, à 60 ans'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nom,
              decoration: const InputDecoration(labelText: 'Nom de la nouvelle fiche', helperText: 'Ex. : Marianne (60 ans)'),
              onChanged: (_) => _nomLibre = true,
              onSubmitted: (_) => _valider(),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          FilledButton(onPressed: _valider, child: const Text('Créer la fiche')),
        ],
      );
}

/// Renommer une époque : son libellé et le nom de la fiche.
class _DialogueEpoque extends StatefulWidget {
  const _DialogueEpoque({required this.nom, required this.epoque});
  final String nom;
  final String epoque;

  @override
  State<_DialogueEpoque> createState() => _DialogueEpoqueState();
}

class _DialogueEpoqueState extends State<_DialogueEpoque> {
  late final _epoque = TextEditingController(text: widget.epoque);
  late final _nom = TextEditingController(text: widget.nom);

  /// Si le nom contient l'ancienne époque, il suit la nouvelle.
  void _epoqueChangee(String e) {
    final ancien = widget.epoque.trim();
    if (ancien.isEmpty || !widget.nom.contains(ancien)) return;
    _nom.text = widget.nom.replaceFirst(ancien, e.trim());
  }

  @override
  void dispose() {
    _epoque.dispose();
    _nom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Renommer cette époque'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _epoque,
              autofocus: true,
              onChanged: _epoqueChangee,
              decoration: const InputDecoration(labelText: 'Époque', hintText: 'Ex. : 1968, à 28 ans'),
            ),
            const SizedBox(height: 12),
            TextField(controller: _nom, decoration: const InputDecoration(labelText: 'Nom de la fiche')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop((nom: _nom.text.trim(), epoque: _epoque.text.trim())),
            child: const Text('Renommer'),
          ),
        ],
      );
}
