// Arbre généalogique construit à partir des relations entre fiches : « parent de »,
// « père de », « mère de », « enfant de »… pour la filiation, « conjoint de »… pour
// les couples. Calcule la génération et la place de chaque personne.

String _norme(String s) => s.trim().toLowerCase().replaceAll('’', "'");

/// Natures dont la fiche de départ est le parent.
const naturesParent = {'parent de', 'père de', 'pere de', 'mère de', 'mere de'};

/// Natures dont la fiche de départ est l'enfant.
const naturesEnfant = {'enfant de', 'fils de', 'fille de'};

/// Natures qui forment un couple.
const naturesCouple = {'conjoint de', 'époux de', 'epoux de', 'épouse de', 'epouse de', 'mari de', 'femme de', 'marié à', 'mariée à', 'compagnon de', 'compagne de'};

class Famille {
  /// Enfant → ses parents.
  final parents = <String, Set<String>>{};
  final couples = <(String, String)>{};

  /// Personnes présentes dans l'arbre.
  Set<String> get personnes => {
        ...parents.keys,
        ...parents.values.expand((p) => p),
        ...couples.expand((c) => [c.$1, c.$2]),
      };

  void ajouter(String de, String vers, String nature) {
    final n = _norme(nature);
    if (de == vers) return;
    if (naturesParent.contains(n)) {
      parents.putIfAbsent(vers, () => {}).add(de);
    } else if (naturesEnfant.contains(n)) {
      parents.putIfAbsent(de, () => {}).add(vers);
    } else if (naturesCouple.contains(n)) {
      final c = de.compareTo(vers) < 0 ? (de, vers) : (vers, de);
      couples.add(c);
    }
  }

  Set<String> conjoints(String p) => {
        for (final c in couples)
          if (c.$1 == p) c.$2 else if (c.$2 == p) c.$1,
      };

  /// Génération de chaque personne (0 = la plus ancienne). Un enfant est une génération
  /// sous le plus jeune de ses parents ; un couple est sur une même génération.
  Map<String, int> generations() {
    final g = {for (final p in personnes) p: 0};
    for (var tour = 0; tour < 50; tour++) {
      var change = false;
      for (final MapEntry(key: enfant, value: ps) in parents.entries) {
        for (final p in ps) {
          if (g[enfant]! < g[p]! + 1) {
            g[enfant] = g[p]! + 1;
            change = true;
          }
        }
      }
      for (final (a, b) in couples) {
        final m = g[a]! > g[b]! ? g[a]! : g[b]!;
        if (g[a] != m || g[b] != m) {
          g[a] = m;
          g[b] = m;
          change = true;
        }
      }
      if (!change) break;
    }
    return g;
  }

  /// Ordre de gauche à droite dans chaque génération : les conjoints côte à côte, les
  /// enfants sous leurs parents (moyenne des places des parents), puis par [nom].
  List<List<String>> rangees(String Function(String) nom) {
    final g = generations();
    final maxG = g.values.fold<int>(0, (m, v) => v > m ? v : m);
    final rangs = <List<String>>[];
    final place = <String, double>{};
    for (var n = 0; n <= maxG; n++) {
      final ici = g.entries.where((e) => e.value == n).map((e) => e.key).toList();
      double cle(String p) {
        final ps = parents[p] ?? const <String>{};
        final connus = ps.where(place.containsKey).toList();
        if (connus.isNotEmpty) return connus.map((x) => place[x]!).reduce((a, b) => a + b) / connus.length;
        // Sans parent connu : à côté de son conjoint, s'il en a un placé par ses parents.
        for (final c in conjoints(p)) {
          final pc = parents[c] ?? const <String>{};
          final k = pc.where(place.containsKey).toList();
          if (k.isNotEmpty) return k.map((x) => place[x]!).reduce((a, b) => a + b) / k.length + 0.01;
        }
        return 1e9;
      }

      ici.sort((a, b) {
        final r = cle(a).compareTo(cle(b));
        return r != 0 ? r : nom(a).toLowerCase().compareTo(nom(b).toLowerCase());
      });
      // Les conjoints sont regroupés : chacun rejoint le premier de son couple déjà rangé.
      final rangee = <String>[];
      for (final p in ici) {
        if (rangee.contains(p)) continue;
        rangee.add(p);
        for (final c in conjoints(p)) {
          if (ici.contains(c) && !rangee.contains(c)) rangee.add(c);
        }
      }
      for (final (i, p) in rangee.indexed) {
        place[p] = i.toDouble();
      }
      rangs.add(rangee);
    }
    return rangs;
  }
}
