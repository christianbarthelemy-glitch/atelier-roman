// Éditeur des modèles de fiches (onglet « Modèles de fiches » des réglages).
//
// Deux niveaux :
//  - les modèles de l'application, communs à tous les romans (dossier _modeles
//    à côté des romans) ;
//  - les modèles propres à un roman (dossier modeles/ du roman), qui remplacent
//    ceux de l'application portant le même identifiant.
import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../scenes.dart';
import '../src/rust/api/projet.dart';
import '../stockage.dart';
import 'saisie.dart';

enum Portee { application, roman }

class EditeurModeles extends StatefulWidget {
  const EditeurModeles({super.key, this.projet});

  /// Roman ouvert, s'il y en a un : permet de définir des modèles propres à ce roman.
  final ProjetInfo? projet;

  @override
  State<EditeurModeles> createState() => _EditeurModelesState();
}

class _EditeurModelesState extends State<EditeurModeles> {
  late Portee _portee = widget.projet == null ? Portee.application : Portee.roman;
  Map<String, Map<String, dynamic>> _appli = {};
  Map<String, Map<String, dynamic>> _roman = {};
  String? _dossierAppli;
  String? _id;
  Modele? _travail;
  bool _modifie = false;
  bool _charge = false;

  String? get _dossierRoman => widget.projet == null ? null : dossierModelesRoman(widget.projet!.racine);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({String? selection}) async {
    final dAppli = await dossierModelesAppli();
    final appli = await lireModeles(dAppli);
    final roman = _dossierRoman == null ? <String, Map<String, dynamic>>{} : await lireModeles(_dossierRoman!);
    if (!mounted) return;
    setState(() {
      _dossierAppli = dAppli;
      _appli = appli;
      _roman = roman;
      _charge = true;
    });
    final ids = _ids;
    _selectionner(selection != null && ids.contains(selection) ? selection : ids.firstOrNull);
  }

  /// Identifiants visibles dans la portée choisie.
  List<String> get _ids {
    final ids = {..._appli.keys, if (_portee == Portee.roman) ..._roman.keys}.toList()..sort();
    return ids;
  }

  Map<String, dynamic>? _json(String id) => _portee == Portee.roman ? (_roman[id] ?? _appli[id]) : _appli[id];

  bool _propreAuRoman(String id) => _portee == Portee.roman && _roman.containsKey(id);

  Future<bool> _confirmerAbandon() async {
    if (!_modifie) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifications non enregistrées'),
        content: const Text('Abandonner les modifications de ce modèle ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Rester')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Abandonner')),
        ],
      ),
    );
    return ok == true;
  }

  void _selectionner(String? id) {
    final j = id == null ? null : _json(id);
    setState(() {
      _id = id;
      _travail = j == null ? null : Modele.depuisCarte(j);
      _modifie = false;
    });
  }

  void _change() => setState(() => _modifie = true);

  Future<void> _enregistrer() async {
    final id = _id;
    final m = _travail;
    if (id == null || m == null) return;
    final dossier = _portee == Portee.roman ? _dossierRoman! : _dossierAppli!;
    // Les nouveaux champs prennent une clé tirée de leur nom (« Date de naissance » → date-de-naissance).
    for (final c in m.champs.where((c) => c.nouveau)) {
      c.cle = m.nouvelleCle(identifiant(c.titre), sauf: c);
      c.nouveau = false;
    }
    try {
      await ecrireModele(dossier, id, m.versJson());
      _message(_portee == Portee.roman ? 'Modèle enregistré pour ce roman.' : "Modèle de l'application enregistré.");
      await _charger(selection: id);
    } catch (e) {
      _message('Erreur : $e');
    }
  }

  Future<void> _nouveauType() async {
    if (!await _confirmerAbandon()) return;
    if (!mounted) return;
    final nom = await demanderTexte(context, titre: 'Nouveau type de fiche', libelle: 'Nom au pluriel (ex. Objets)');
    if (nom == null || !mounted) return;
    final singulier =
        await demanderTexte(context, titre: 'Nouveau type de fiche', libelle: 'Nom au singulier (ex. Objet)', valeur: nom);
    if (singulier == null) return;
    var id = identifiant(nom);
    var n = 2;
    while (_appli.containsKey(id) || _roman.containsKey(id)) {
      id = '${identifiant(nom)}-$n';
      n++;
    }
    final m = Modele(titre: nom, titreSingulier: singulier, champs: [Champ(cle: 'nom', titre: 'Nom')]);
    final dossier = _portee == Portee.roman ? _dossierRoman! : _dossierAppli!;
    await ecrireModele(dossier, id, m.versJson());
    await _charger(selection: id);
  }

  Future<void> _supprimer() async {
    final id = _id;
    if (id == null) return;
    final retour = _portee == Portee.roman && _appli.containsKey(id);
    final question = retour
        ? "Ce roman utilisera de nouveau le modèle « ${_travail?.titre} » de l'application."
        : 'Le type « ${_travail?.titre} » disparaîtra de la liste. Les fiches déjà écrites restent dans leur dossier.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(retour ? "Revenir au modèle de l'application ?" : 'Supprimer ce type de fiche ?'),
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(retour ? 'Revenir' : 'Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await supprimerModele(_portee == Portee.roman ? _dossierRoman! : _dossierAppli!, id);
    await _charger(selection: retour ? id : null);
  }

  Future<void> _menuOnglet(Modele m, String onglet) async {
    final choix = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('Onglet « $onglet »'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'renommer'), child: const Text('Renommer…')),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, 'supprimer'),
            child: Text(m.onglets.length > 1
                ? 'Supprimer (ses champs passent dans un autre onglet)'
                : 'Supprimer (la fiche n\'aura plus d\'onglets)'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choix == 'renommer') {
      final nom = await demanderTexte(context, titre: "Renommer l'onglet", libelle: 'Nom', valeur: onglet);
      if (nom == null || nom == onglet) return;
      setState(() {
        m.renommerOnglet(onglet, nom);
        _modifie = true;
      });
    } else if (choix == 'supprimer') {
      setState(() {
        m.supprimerOnglet(onglet);
        _modifie = true;
      });
    }
  }

  void _message(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  // ---------------------------------------------------------------- interface

  Widget _liste(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        for (final id in _ids)
          ListTile(
            selected: id == _id,
            leading: Icon(id == idModeleScene ? Icons.movie_outlined : Icons.badge_outlined),
            title: Text((_json(id)?['title'] as String?) ?? id),
            subtitle: _portee == Portee.roman
                ? Text(_propreAuRoman(id) ? 'Propre à ce roman' : "De l'application", style: theme.textTheme.bodySmall)
                : null,
            onTap: () async {
              if (id != _id && await _confirmerAbandon()) _selectionner(id);
            },
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: OutlinedButton.icon(
            onPressed: _nouveauType,
            icon: const Icon(Icons.add),
            label: const Text('Nouveau type de fiche'),
          ),
        ),
      ],
    );
  }

  Widget _editeur(BuildContext context) {
    final theme = Theme.of(context);
    final m = _travail;
    final id = _id;
    if (m == null || id == null) return const Center(child: Text('Choisissez un type de fiche.'));
    final herite = _portee == Portee.roman && !_roman.containsKey(id);
    final autresTypes = {..._appli.keys, ..._roman.keys}.toList()..sort();
    return ListView(
      key: ValueKey('$_portee/$id'),
      padding: const EdgeInsets.all(16),
      children: [
        if (id == idModeleScene)
          Card(
            color: theme.colorScheme.tertiaryContainer,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text("Modèle particulier : il définit la fiche de chaque scène (bouton « Fiche de scène » au-dessus "
                  "du texte), pas un type de fiche. Ajoutez, renommez ou retirez ses champs comme pour une fiche ; "
                  "les valeurs sont rangées dans l'en-tête de chaque scène."),
            ),
          ),
        if (herite)
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text("Ce modèle vient de l'application. Si vous l'enregistrez ici, ce roman aura sa propre "
                  "version (fichier dans le dossier modeles/ du roman) et les changements ne toucheront pas les autres romans."),
            ),
          ),
        Row(children: [
          Expanded(
            child: TextFormField(
              initialValue: m.titre,
              decoration: const InputDecoration(labelText: 'Nom au pluriel', border: OutlineInputBorder()),
              onChanged: (t) {
                m.titre = t;
                _change();
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              initialValue: m.titreSingulier,
              decoration: const InputDecoration(labelText: 'Nom au singulier', border: OutlineInputBorder()),
              onChanged: (t) {
                m.titreSingulier = t;
                _change();
              },
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text('Fichier : $id.schema.json', style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        Text('Onglets', style: theme.textTheme.titleMedium),
        Text(
          m.onglets.isEmpty
              ? 'Sans onglet, tous les champs de la fiche se suivent. Ajoutez des onglets (Identité, Apparence, Histoire…) '
                  'pour ranger les champs : chacun choisit ensuite son onglet.'
              : "Les fiches s'affichent avec ces onglets, dans cet ordre. Un champ sans onglet va dans le premier.",
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final (i, o) in m.onglets.indexed)
            InputChip(
              label: Text('$o (${m.champsDe(o).length})'),
              avatar: i == 0 ? null : const Icon(Icons.chevron_left, size: 18),
              onPressed: i == 0
                  ? null
                  : () => setState(() {
                        m.onglets.insert(i - 1, m.onglets.removeAt(i));
                        _modifie = true;
                      }),
              tooltip: i == 0 ? null : 'Avancer cet onglet',
              deleteIcon: const Icon(Icons.more_vert, size: 18),
              deleteButtonTooltipMessage: 'Renommer ou supprimer',
              onDeleted: () => _menuOnglet(m, o),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Ajouter un onglet'),
            onPressed: () async {
              final nom = await demanderTexte(context,
                  titre: 'Nouvel onglet', libelle: 'Nom', valeur: m.onglets.isEmpty ? 'Identité' : '');
              if (nom == null || m.onglets.contains(nom)) return;
              setState(() {
                m.onglets.add(nom);
                _modifie = true;
              });
            },
          ),
        ]),
        const SizedBox(height: 16),
        Text('Champs', style: theme.textTheme.titleMedium),
        Text('Glissez la poignée ≡ pour changer l\'ordre.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (de, vers) {
            setState(() {
              m.champs.insert(vers, m.champs.removeAt(de));
              _modifie = true;
            });
          },
          children: [
            for (var i = 0; i < m.champs.length; i++)
              _LigneChamp(
                key: ObjectKey(m.champs[i]),
                index: i,
                champ: m.champs[i],
                typesFiches: autresTypes,
                onglets: m.onglets,
                titreType: (t) => (_json(t)?['title'] as String?) ?? t,
                onChange: _change,
                onSupprimer: () => setState(() {
                  m.champs.removeAt(i);
                  _modifie = true;
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() {
              m.champs.add(Champ(cle: m.nouvelleCle('nouveau-champ'), titre: 'Nouveau champ', nouveau: true));
              _modifie = true;
            }),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un champ'),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: _modifie || herite ? _enregistrer : null,
            icon: const Icon(Icons.save_outlined),
            label: Text(herite ? 'Enregistrer pour ce roman' : 'Enregistrer'),
          ),
          if (_modifie)
            TextButton(onPressed: () => _selectionner(id), child: const Text('Annuler les modifications')),
          if (!herite)
            TextButton.icon(
              onPressed: _supprimer,
              icon: const Icon(Icons.delete_outline),
              label: Text(_portee == Portee.roman && _appli.containsKey(id)
                  ? "Revenir au modèle de l'application"
                  : 'Supprimer ce type'),
            ),
        ]),
        const SizedBox(height: 12),
        Text(
          'Retirer un champ ne supprime pas ce qui a déjà été saisi dans les fiches : la valeur reste dans le fichier.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_charge) return const Center(child: CircularProgressIndicator());
    final large = MediaQuery.sizeOf(context).width >= 760;
    final choixPortee = widget.projet == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<Portee>(
              segments: [
                const ButtonSegment(value: Portee.application, label: Text('Application'), icon: Icon(Icons.apps)),
                ButtonSegment(
                  value: Portee.roman,
                  label: Text('Ce roman : ${widget.projet!.titre}', overflow: TextOverflow.ellipsis),
                  icon: const Icon(Icons.book_outlined),
                ),
              ],
              selected: {_portee},
              onSelectionChanged: (s) async {
                if (!await _confirmerAbandon()) return;
                setState(() => _portee = s.first);
                _selectionner(_ids.contains(_id) ? _id : _ids.firstOrNull);
              },
            ),
          );
    final explication = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(
        _portee == Portee.application
            ? 'Modèles communs à tous vos romans (dossier ${_dossierAppli ?? ''}).'
            : "Modèles utilisés par ce roman : ceux de l'application, sauf ceux que vous redéfinissez pour lui.",
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
    if (large) {
      return Column(children: [
        ?choixPortee,
        explication,
        const Divider(height: 1),
        Expanded(
          child: Row(children: [
            SizedBox(width: 260, child: _liste(context)),
            const VerticalDivider(width: 1),
            Expanded(child: _editeur(context)),
          ]),
        ),
      ]);
    }
    // Téléphone : liste puis éditeur, l'un sous l'autre.
    return Column(children: [
      ?choixPortee,
      explication,
      SizedBox(
        height: 56,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            for (final id in _ids)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text((_json(id)?['title'] as String?) ?? id),
                  selected: id == _id,
                  onSelected: (_) async {
                    if (id != _id && await _confirmerAbandon()) _selectionner(id);
                  },
                ),
              ),
            ActionChip(avatar: const Icon(Icons.add), label: const Text('Nouveau'), onPressed: _nouveauType),
          ],
        ),
      ),
      const Divider(height: 1),
      Expanded(child: _editeur(context)),
    ]);
  }
}

/// Un champ du modèle : nom, sorte, explication, et selon la sorte les choix ou le type de fiche lié.
class _LigneChamp extends StatefulWidget {
  const _LigneChamp({
    super.key,
    required this.index,
    required this.champ,
    required this.typesFiches,
    required this.titreType,
    required this.onChange,
    required this.onSupprimer,
    this.onglets = const [],
  });
  final int index;
  final Champ champ;
  final List<String> onglets;
  final List<String> typesFiches;
  final String Function(String id) titreType;
  final VoidCallback onChange;
  final VoidCallback onSupprimer;

  @override
  State<_LigneChamp> createState() => _LigneChampState();
}

class _LigneChampState extends State<_LigneChamp> {
  late final _titre = TextEditingController(text: widget.champ.titre);
  late final _description = TextEditingController(text: widget.champ.description);
  late final _choix = TextEditingController(text: widget.champ.choix.join('\n'));

  @override
  void dispose() {
    _titre.dispose();
    _description.dispose();
    _choix.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.champ;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ReorderableDragStartListener(
            index: widget.index,
            child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Wrap(spacing: 12, runSpacing: 8, children: [
                SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _titre,
                    decoration: const InputDecoration(labelText: 'Nom du champ', isDense: true, border: OutlineInputBorder()),
                    onChanged: (t) {
                      c.titre = t;
                      widget.onChange();
                    },
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: DropdownButtonFormField<SorteChamp>(
                    initialValue: c.sorte,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Type de champ', isDense: true, border: OutlineInputBorder()),
                    items: [for (final s in SorteChamp.values) DropdownMenuItem(value: s, child: Text(s.libelle))],
                    onChanged: (s) {
                      if (s == null) return;
                      setState(() => c.sorte = s);
                      if (s == SorteChamp.fiche) c.typeFicheLiee ??= widget.typesFiches.firstOrNull;
                      widget.onChange();
                    },
                  ),
                ),
                if (widget.onglets.isNotEmpty)
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('onglet-${widget.onglets.join('|')}'),
                      initialValue: widget.onglets.contains(c.onglet) ? c.onglet : widget.onglets.first,
                      isDense: true,
                      decoration: const InputDecoration(labelText: 'Onglet', isDense: true, border: OutlineInputBorder()),
                      items: [for (final o in widget.onglets) DropdownMenuItem(value: o, child: Text(o))],
                      onChanged: (o) {
                        c.onglet = o;
                        widget.onChange();
                      },
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              TextField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Explication (affichée sous le champ)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (t) {
                  c.description = t;
                  widget.onChange();
                },
              ),
              if (c.sorte == SorteChamp.choix) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _choix,
                  minLines: 2,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Choix possibles (un par ligne)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (t) {
                    c.choix = t.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
                    widget.onChange();
                  },
                ),
              ],
              if (c.sorte == SorteChamp.fiche) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: widget.typesFiches.contains(c.typeFicheLiee) ? c.typeFicheLiee : null,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Fiches proposées', isDense: true, border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Toutes les fiches')),
                    for (final t in widget.typesFiches) DropdownMenuItem(value: t, child: Text(widget.titreType(t))),
                  ],
                  onChanged: (t) {
                    c.typeFicheLiee = t;
                    widget.onChange();
                  },
                ),
              ],
            ]),
          ),
          IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Retirer ce champ', onPressed: widget.onSupprimer),
        ]),
      ),
    );
  }
}
