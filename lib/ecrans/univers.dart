// Vue « Univers » : toutes les fiches du roman (personnages, lieux…) en cartes,
// avec un filtre par type et une recherche. Ce qu'affichent les cartes se règle
// dans Réglages → Univers.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../modele.dart';
import '../reglages.dart';
import '../src/rust/api/idees.dart' show listerRelations;
import '../src/rust/api/projet.dart';
import '../stockage.dart';
import 'chronologie.dart' show AnnuaireFiches;
import 'editeur.dart' show imageDuProjet;
import 'fiche.dart' show simplifierTexte;

/// Ce qu'une carte montre d'une fiche.
class CarteFiche {
  CarteFiche({required this.chemin, required this.nom, required this.typeId, required this.type});
  final String chemin;
  final String nom;
  final String typeId;
  final String type;
  String? image;
  String? role;
  String? age;
  String? naissance;
  int relations = 0;
  int scenes = 0;
}

String? _texte(Object? v) => switch (v) {
      null => null,
      String s when s.trim().isEmpty => null,
      num n => n == n.roundToDouble() ? '${n.round()}' : '$n',
      _ => '$v'.trim(),
    };

/// Repère un champ par sa clé ou son titre (sans accents ni majuscules).
Champ? _champ(Modele m, List<String> noms) {
  for (final c in m.champs) {
    final cle = simplifierTexte(c.cle);
    final titre = simplifierTexte(c.titre);
    if (noms.any((n) => cle == n || titre == n || titre.startsWith('$n '))) return c;
  }
  return null;
}

/// Lit toutes les fiches du roman et compte leurs relations et leurs scènes.
Future<List<CarteFiche>> chargerCartes(ProjetInfo projet) async {
  final cartes = <String, CarteFiche>{};
  for (final t in projet.typesFiches) {
    final m = Modele.depuisJson(t.modeleJson);
    final image = m.champs.where((c) => c.estImage).firstOrNull;
    final role = _champ(m, ['role', 'fonction']);
    final age = _champ(m, ['age']);
    final naissance = _champ(m, ['naissance', 'date de naissance']);
    for (final f in t.fiches) {
      final carte = CarteFiche(chemin: f.chemin, nom: f.nom, typeId: t.id, type: m.titreSingulier);
      try {
        final doc = await lireDocument(racine: projet.racine, chemin: f.chemin);
        final meta = (jsonDecode(doc.metaJson) as Map?)?.cast<String, dynamic>() ?? {};
        carte.image = image == null ? null : _texte(meta[image.cle]);
        carte.role = role == null ? null : _texte(meta[role.cle]);
        carte.age = age == null ? null : _texte(meta[age.cle]);
        carte.naissance = naissance == null ? null : _texte(meta[naissance.cle]);
      } catch (_) {}
      cartes[f.chemin] = carte;
    }
  }
  try {
    for (final r in await listerRelations(dossier: projet.racine, modelesAppli: await dossierModelesAppli())) {
      cartes[r.de]?.relations++;
      cartes[r.vers]?.relations++;
    }
  } catch (_) {}
  for (final sc in projet.chapitres.expand((c) => c.scenes)) {
    try {
      final doc = await lireDocument(racine: projet.racine, chemin: sc.chemin);
      final meta = (jsonDecode(doc.metaJson) as Map?)?.cast<String, dynamic>() ?? {};
      final liees = <String>{
        ...((meta['fiches'] as List?) ?? const []).whereType<String>(),
        for (final m in RegExp(r'\{fiche=([^}]+)\}').allMatches(doc.corps)) m[1]!,
      };
      for (final c in liees) {
        cartes[c]?.scenes++;
      }
    } catch (_) {}
  }
  return cartes.values.toList();
}

class EcranUnivers extends StatefulWidget {
  const EcranUnivers({super.key, required this.projet, required this.onOuvrirFiche, required this.onNouvelleFiche, this.typeInitial});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirFiche;
  final void Function(TypeFicheInfo type) onNouvelleFiche;
  final String? typeInitial;

  @override
  State<EcranUnivers> createState() => _EcranUniversState();
}

class _EcranUniversState extends State<EcranUnivers> {
  List<CarteFiche>? _cartes;
  late String? _type = widget.typeInitial;
  final _recherche = TextEditingController();

  @override
  void initState() {
    super.initState();
    Reglages.instance.addListener(_rafraichir);
    chargerCartes(widget.projet).then((c) {
      if (mounted) setState(() => _cartes = c);
    });
  }

  @override
  void dispose() {
    Reglages.instance.removeListener(_rafraichir);
    _recherche.dispose();
    super.dispose();
  }

  void _rafraichir() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final q = simplifierTexte(_recherche.text.trim());
    final cartes = (_cartes ?? const <CarteFiche>[])
        .where((c) => _type == null || c.typeId == _type)
        .where((c) => q.isEmpty || simplifierTexte(c.nom).contains(q) || simplifierTexte(c.role ?? '').contains(q))
        .toList()
      ..sort((a, b) => simplifierTexte(a.nom).compareTo(simplifierTexte(b.nom)));
    final typeChoisi = widget.projet.typesFiches.where((t) => t.id == _type).firstOrNull;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Univers', style: theme.textTheme.headlineSmall),
          SegmentedButton<String?>(
            segments: [
              const ButtonSegment(value: null, label: Text('Tout')),
              for (final t in widget.projet.typesFiches)
                ButtonSegment(value: t.id, label: Text(Modele.depuisJson(t.modeleJson).titre), icon: Icon(AnnuaireFiches.icone(t.id))),
            ],
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _recherche,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Rechercher'),
            ),
          ),
          if (typeChoisi != null)
            FilledButton.tonalIcon(
              onPressed: () => widget.onNouvelleFiche(typeChoisi),
              icon: const Icon(Icons.add),
              label: Text('Nouvelle fiche : ${Modele.depuisJson(typeChoisi.modeleJson).titreSingulier.toLowerCase()}'),
            ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: _cartes == null
            ? const Center(child: CircularProgressIndicator())
            : cartes.isEmpty
                ? const Center(child: Text('Aucune fiche.'))
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: r.tailleCartes,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: r.carteImage ? 0.72 : 1.5,
                    ),
                    itemCount: cartes.length,
                    itemBuilder: (context, i) => _Carte(
                      carte: cartes[i],
                      racine: widget.projet.racine,
                      onTap: () => widget.onOuvrirFiche(cartes[i].chemin),
                    ),
                  ),
      ),
    ]);
  }
}

class _Carte extends StatelessWidget {
  const _Carte({required this.carte, required this.racine, required this.onTap});
  final CarteFiche carte;
  final String racine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final c = carte;
    final ageOuNaissance = r.carteNaissance ? (c.naissance == null ? null : 'Né(e) : ${c.naissance}') : (c.age == null ? null : '${c.age} ans');
    final compteurs = [
      if (r.carteRelations && c.relations > 0) '${c.relations} relation${c.relations > 1 ? 's' : ''}',
      if (r.carteScenes && c.scenes > 0) '${c.scenes} scène${c.scenes > 1 ? 's' : ''}',
    ];
    return Card.outlined(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (r.carteImage)
            Expanded(
              child: c.image == null
                  ? Container(
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: Icon(AnnuaireFiches.icone(c.typeId), size: 48, color: theme.colorScheme.outline),
                    )
                  : FutureBuilder(
                      future: imageDuProjet(racine, c.image!),
                      builder: (context, s) => s.hasData
                          ? Image.memory(s.data!, fit: BoxFit.cover)
                          : Container(color: theme.colorScheme.surfaceContainerHighest),
                    ),
            ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (r.carteNom) Text(c.nom, style: theme.textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (r.carteType)
                Row(children: [
                  Icon(AnnuaireFiches.icone(c.typeId), size: 14, color: theme.colorScheme.outline),
                  const SizedBox(width: 4),
                  Text(c.type, style: theme.textTheme.bodySmall),
                ]),
              if (r.carteRole && c.role != null) Text(c.role!, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (r.carteAge && ageOuNaissance != null) Text(ageOuNaissance, style: theme.textTheme.bodySmall),
              if (compteurs.isNotEmpty)
                Text(compteurs.join(' · '), style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary)),
            ]),
          ),
        ]),
      ),
    );
  }
}
