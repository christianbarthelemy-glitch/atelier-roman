// Écran « Importer un manuscrit » (depuis l'écran de démarrage) : un document DOCX,
// ODT ou Markdown devient un nouveau roman. L'auteur choisit la structure, le
// découpage automatique ou non, le nettoyage typographique ou non, et corrige le plan
// trouvé avant de valider.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../import_manuscrit.dart';
import '../reglages.dart';
import '../stockage.dart' show nomDeDossier;
import '../src/rust/api/projet.dart';
import 'plan_import.dart';

/// Structure proposée par défaut : celle des structures enregistrées qui colle le mieux
/// au plan trouvé (scènes ou non, nombre de regroupements).
Niveaux structureConseillee(ManuscritImporte m, List<Niveaux> structures) {
  int score(Niveaux s) {
    var n = 0;
    if (sansScenes(s) != m.avecScenes) n += 4;
    n -= (regroupements(s).length - m.niveauxGroupes).abs() * 2;
    return n;
  }

  final liste = structures.isEmpty ? structuresParDefaut : structures;
  // À score égal, la première de la liste (celle de l'auteur) l'emporte.
  var meilleure = liste.first;
  for (final s in liste.skip(1)) {
    if (score(s) > score(meilleure)) meilleure = s;
  }
  return meilleure;
}

/// Ouvre l'écran d'import ; renvoie le roman créé (null : abandon).
Future<ProjetInfo?> ouvrirImportManuscrit(BuildContext context, DocumentLu doc, String dossierRomans) =>
    Navigator.of(context).push<ProjetInfo>(
      MaterialPageRoute(builder: (_) => EcranImportManuscrit(doc: doc, dossierRomans: dossierRomans)),
    );

class EcranImportManuscrit extends StatefulWidget {
  const EcranImportManuscrit({super.key, required this.doc, required this.dossierRomans});
  final DocumentLu doc;
  final String dossierRomans;

  @override
  State<EcranImportManuscrit> createState() => _EcranImportManuscritState();
}

class _EcranImportManuscritState extends State<EcranImportManuscrit> {
  late ManuscritImporte _m = widget.doc.decoupe();
  late final _titre = TextEditingController(text: _m.titre);
  late final List<Niveaux> _structures = _listeStructures();
  late Niveaux _structure = structureConseillee(_m, _structures);
  bool _decouper = true;
  bool _nettoyer = true;
  bool _corrige = false;
  bool _enCours = false;
  String? _erreur;

  List<Niveaux> _listeStructures() {
    final l = <Niveaux>[];
    for (final s in [...Reglages.instance.structures, ...structuresParDefaut]) {
      if (!l.any((x) => memesNiveaux(x, s))) l.add(s);
    }
    return l;
  }

  @override
  void dispose() {
    _titre.dispose();
    super.dispose();
  }

  Future<void> _changerDecoupage(bool v) async {
    if (_corrige) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(v ? 'Découper automatiquement' : 'Ne pas découper'),
          content: const Text('Les corrections faites dans le plan seront perdues.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Continuer')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() {
      _decouper = v;
      _corrige = false;
      _m = v ? widget.doc.decoupe() : widget.doc.entier();
      if (v) _structure = structureConseillee(_m, _structures);
    });
  }

  Future<void> _importer() async {
    final titre = _titre.text.trim().isEmpty ? _m.titre : _titre.text.trim();
    final racine = '${widget.dossierRomans}${Platform.pathSeparator}${nomDeDossier(titre)}';
    if (await Directory(racine).exists()) {
      setState(() => _erreur = 'Un roman porte déjà ce nom (dossier « ${nomDeDossier(titre)} ») : changez le titre.');
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final p = await creerRomanImporte(racine, _m, titre: titre, structure: _structure, nettoyer: _nettoyer);
      if (mounted) Navigator.of(context).pop(p);
    } catch (e) {
      if (mounted) {
        setState(() {
          _enCours = false;
          _erreur = 'Import impossible : $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = <Widget>[
      TextField(
        controller: _titre,
        decoration: const InputDecoration(labelText: 'Titre du roman', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<int>(
        initialValue: _structures.indexWhere((s) => memesNiveaux(s, _structure)).clamp(0, _structures.length - 1),
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Structure du roman', border: OutlineInputBorder()),
        items: [
          for (final (i, s) in _structures.indexed) DropdownMenuItem(value: i, child: Text(nomStructure(s))),
        ],
        onChanged: (i) => setState(() => _structure = _structures[i ?? 0]),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _decouper,
        onChanged: _enCours ? null : _changerDecoupage,
        title: const Text('Découper automatiquement'),
        subtitle: const Text('Chapitres et scènes d\'après les styles de titre, les lignes « Chapitre… », '
            'les séparateurs (***, ⁂) et les sauts de page. Sinon, tout le texte va dans un seul chapitre.'),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _nettoyer,
        onChanged: _enCours ? null : (v) => setState(() => _nettoyer = v),
        title: const Text('Nettoyer la typographie'),
        subtitle: const Text('Corrections automatiques cochées dans Réglages → Écriture : apostrophes courbes, guillemets de dialogue « », '
            'espaces en trop, espaces insécables avant ; : ! ? et dans les guillemets.'),
      ),
      const SizedBox(height: 8),
      Text(resumeImport(_m, _structure), style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      Text(
        'Touchez un élément pour le renommer ; son menu permet de le réunir au précédent, de couper ailleurs, '
        'de changer son niveau ou de le classer hors récit (prologue, dédicace…). '
        'Les commentaires du document deviennent des commentaires de révision, les notes de bas de page des notes.',
        style: theme.textTheme.bodySmall,
      ),
      if (_erreur != null) ...[
        const SizedBox(height: 8),
        Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
      ],
    ];
    final plan = lignesPlanImport(
      context,
      manuscrit: _m,
      structure: _structure,
      onChange: () => setState(() => _corrige = true),
    );
    final large = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: Text('Importer « ${widget.doc.titre} »'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _enCours ? null : _importer,
              icon: _enCours
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: Text(_enCours ? 'Import en cours…' : 'Importer'),
            ),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: _enCours,
        child: large
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 380, child: ListView(padding: const EdgeInsets.all(16), children: options)),
                const VerticalDivider(width: 1),
                Expanded(child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: plan)),
              ])
            : ListView(padding: const EdgeInsets.all(16), children: [...options, const Divider(height: 24), ...plan]),
      ),
    );
  }
}
