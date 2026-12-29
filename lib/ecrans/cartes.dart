// Cartes du monde : une image (plan de ville, carte d'un pays imaginaire…) avec des
// repères liés aux fiches. Chaque carte est un fichier <roman>/cartes/<nom>.json :
// {"titre", "image": "medias/…", "reperes": [{"x", "y", "fiche", "note"}]},
// x et y étant des fractions (0 à 1) de la largeur et de la hauteur de l'image.
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../src/rust/api/projet.dart';
import 'chronologie.dart' show AnnuaireFiches;
import 'lier_fiches.dart' show choisirFiches;
import 'saisie.dart';

class Repere {
  Repere(this.x, this.y, this.fiche, [this.note = '']);
  double x, y;
  String fiche;
  String note;

  Map<String, dynamic> versJson() => {'x': x, 'y': y, 'fiche': fiche, if (note.isNotEmpty) 'note': note};
  static Repere depuisJson(Map j) =>
      Repere((j['x'] as num?)?.toDouble() ?? 0, (j['y'] as num?)?.toDouble() ?? 0, '${j['fiche'] ?? ''}', '${j['note'] ?? ''}');
}

class Carte {
  Carte(this.fichier, this.titre, this.image, this.reperes);
  final String fichier;
  String titre;
  String image;
  final List<Repere> reperes;

  Map<String, dynamic> versJson() => {'titre': titre, 'image': image, 'reperes': [for (final r in reperes) r.versJson()]};
}

String _sep(String racine, String rel) => '$racine${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';

Future<List<Carte>> lireCartes(String racine) async {
  final d = Directory(_sep(racine, 'cartes'));
  if (!await d.exists()) return [];
  final sortie = <Carte>[];
  await for (final e in d.list()) {
    if (e is! File || !e.path.endsWith('.json')) continue;
    try {
      final j = jsonDecode(await e.readAsString()) as Map;
      sortie.add(Carte(
        'cartes/${e.uri.pathSegments.last}',
        '${j['titre'] ?? ''}',
        '${j['image'] ?? ''}',
        [for (final r in (j['reperes'] as List? ?? const [])) if (r is Map) Repere.depuisJson(r)],
      ));
    } catch (_) {}
  }
  sortie.sort((a, b) => a.titre.toLowerCase().compareTo(b.titre.toLowerCase()));
  return sortie;
}

Future<void> ecrireCarte(String racine, Carte c) async {
  final f = File(_sep(racine, c.fichier));
  await f.parent.create(recursive: true);
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(c.versJson()), flush: true);
  await tmp.rename(f.path);
}

String _slug(String t) {
  final s = t
      .toLowerCase()
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return s.isEmpty ? 'carte' : s;
}

class EcranCartes extends StatefulWidget {
  const EcranCartes({super.key, required this.projet, required this.onOuvrirFiche});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirFiche;

  @override
  State<EcranCartes> createState() => _EcranCartesState();
}

class _EcranCartesState extends State<EcranCartes> {
  List<Carte>? _cartes;
  Carte? _ouverte;

  /// Mode « placer un repère » : le prochain appui sur la carte pose un repère.
  bool _placer = false;
  final _transformation = TransformationController();

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _transformation.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final c = await lireCartes(widget.projet.racine);
    if (!mounted) return;
    setState(() {
      _cartes = c;
      _ouverte = c.where((x) => x.fichier == _ouverte?.fichier).firstOrNull ?? c.firstOrNull;
    });
  }

  Future<void> _nouvelle() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Images', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'], uniformTypeIdentifiers: ['public.image']),
    ]);
    if (f == null || !mounted) return;
    final titre = await demanderTexte(context,
        titre: 'Nouvelle carte', libelle: 'Nom de la carte', valeur: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''));
    if (titre == null || titre.trim().isEmpty) return;
    final image = await importerMedia(racine: widget.projet.racine, source: f.path);
    var nom = _slug(titre);
    var n = 1;
    while (await File(_sep(widget.projet.racine, 'cartes/$nom.json')).exists()) {
      nom = '${_slug(titre)}-${++n}';
    }
    final c = Carte('cartes/$nom.json', titre.trim(), image, []);
    await ecrireCarte(widget.projet.racine, c);
    _ouverte = c;
    await _charger();
  }

  Future<void> _poser(Offset fraction) async {
    final carte = _ouverte;
    if (carte == null) return;
    setState(() => _placer = false);
    final choix = await choisirFiches(context,
        annuaire: AnnuaireFiches(widget.projet), racine: widget.projet.racine, liees: const []);
    if (choix == null || choix.isEmpty) return;
    carte.reperes.add(Repere(fraction.dx, fraction.dy, choix.first));
    await ecrireCarte(widget.projet.racine, carte);
    setState(() {});
  }

  Future<void> _menuRepere(Repere r, AnnuaireFiches annuaire) async {
    final carte = _ouverte!;
    final choix = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(annuaire.nom(r.fiche)),
        children: [
          if (r.note.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 12), child: Text(r.note)),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'ouvrir'), child: const Text('Ouvrir la fiche')),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'note'), child: const Text('Note du repère…')),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'retirer'), child: const Text('Retirer ce repère')),
        ],
      ),
    );
    if (!mounted) return;
    switch (choix) {
      case 'ouvrir':
        widget.onOuvrirFiche(r.fiche);
      case 'note':
        final t = await demanderTexte(context, titre: 'Note du repère', libelle: 'Note', valeur: r.note, vide: true);
        if (t == null) return;
        r.note = t.trim();
        await ecrireCarte(widget.projet.racine, carte);
        setState(() {});
      case 'retirer':
        carte.reperes.remove(r);
        await ecrireCarte(widget.projet.racine, carte);
        setState(() {});
    }
  }

  Future<void> _renommer() async {
    final c = _ouverte!;
    final t = await demanderTexte(context, titre: 'Renommer la carte', libelle: 'Nom', valeur: c.titre);
    if (t == null || t.trim().isEmpty) return;
    c.titre = t.trim();
    await ecrireCarte(widget.projet.racine, c);
    await _charger();
  }

  Future<void> _supprimer() async {
    final c = _ouverte!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Supprimer « ${c.titre} » ?'),
        content: const Text("Les repères sont supprimés ; l'image reste dans les médias du roman."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await File(_sep(widget.projet.racine, c.fichier)).delete();
    _ouverte = null;
    await _charger();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cartes = _cartes;
    if (cartes == null) return const Center(child: CircularProgressIndicator());
    final ouverte = _ouverte;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Cartes', style: theme.textTheme.headlineSmall),
          if (cartes.length > 1)
            DropdownButton<String>(
              value: ouverte?.fichier,
              items: [for (final c in cartes) DropdownMenuItem(value: c.fichier, child: Text(c.titre))],
              onChanged: (v) => setState(() {
                _ouverte = cartes.firstWhere((c) => c.fichier == v);
                _transformation.value = Matrix4.identity();
              }),
            ),
          if (ouverte != null) ...[
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _placer = !_placer),
              icon: Icon(_placer ? Icons.close : Icons.add_location_alt_outlined),
              label: Text(_placer ? 'Annuler' : 'Ajouter un repère'),
            ),
            PopupMenuButton<String>(
              tooltip: 'Cette carte',
              onSelected: (v) => v == 'renommer' ? _renommer() : _supprimer(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'renommer', child: Text('Renommer…')),
                PopupMenuItem(value: 'supprimer', child: Text('Supprimer la carte')),
              ],
            ),
          ],
          OutlinedButton.icon(onPressed: _nouvelle, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Nouvelle carte…')),
        ]),
      ),
      if (_placer)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text("Touchez l'endroit de la carte où placer le repère.", style: TextStyle(color: theme.colorScheme.primary)),
        ),
      const Divider(height: 1),
      Expanded(
        child: ouverte == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    "Aucune carte pour l'instant.\n\n« Nouvelle carte… » : choisissez une image (plan, carte dessinée ou "
                    "scannée), puis placez des repères liés à vos fiches de lieux, de personnages…",
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _vueCarte(context, ouverte),
      ),
    ]);
  }

  Widget _vueCarte(BuildContext context, Carte carte) {
    final theme = Theme.of(context);
    final annuaire = AnnuaireFiches(widget.projet);
    final fichier = File(_sep(widget.projet.racine, carte.image));
    return LayoutBuilder(builder: (context, contraintes) {
      return InteractiveViewer(
        transformationController: _transformation,
        minScale: 0.5,
        maxScale: 6,
        child: Center(
          child: FutureBuilder<Size>(
            future: _tailleImage(fichier),
            builder: (context, snap) {
              if (snap.hasError) return Text("Image introuvable : ${carte.image}");
              if (!snap.hasData) return const CircularProgressIndicator();
              // L'image tient dans la zone, proportions gardées.
              final t = snap.data!;
              final echelle = [contraintes.maxWidth / t.width, contraintes.maxHeight / t.height].reduce((a, b) => a < b ? a : b);
              final w = t.width * echelle, h = t.height * echelle;
              return SizedBox(
                width: w,
                height: h,
                child: GestureDetector(
                  onTapUp: _placer ? (d) => _poser(Offset(d.localPosition.dx / w, d.localPosition.dy / h)) : null,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(child: Image.file(fichier, fit: BoxFit.fill)),
                    for (final r in carte.reperes)
                      Positioned(
                        left: r.x * w - 60,
                        top: r.y * h - 30,
                        width: 120,
                        child: GestureDetector(
                          onTap: () => _menuRepere(r, annuaire),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.location_on, color: theme.colorScheme.error, size: 30,
                                shadows: const [Shadow(blurRadius: 3, color: Colors.black54)]),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface.withValues(alpha: .85),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(annuaire.nom(r.fiche),
                                  style: theme.textTheme.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ),
              );
            },
          ),
        ),
      );
    });
  }

  final _tailles = <String, Future<Size>>{};

  Future<Size> _tailleImage(File f) => _tailles.putIfAbsent(f.path, () async {
        final octets = await f.readAsBytes();
        final image = await decodeImageFromList(octets);
        final s = Size(image.width.toDouble(), image.height.toDouble());
        image.dispose();
        return s;
      });
}
