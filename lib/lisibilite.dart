// Lisibilité d'un texte français : indice de Kandel et Moles (adaptation au français
// de la formule de Flesch), longueur moyenne des phrases, part des phrases longues.

/// Syllabes d'un mot, estimées : groupes de voyelles, sans le « e » muet final.
int syllabes(String mot) {
  final m = mot.toLowerCase();
  final groupes = RegExp(r'[aeiouyàâäéèêëîïôöûùüÿœæ]+').allMatches(m).length;
  if (groupes > 1 && RegExp(r'[^aeiouyàâäéèêëîïôöûùüÿœæ]es?$').hasMatch(m)) return groupes - 1;
  return groupes;
}

class Lisibilite {
  int phrases = 0;
  int mots = 0;
  int syllabesTotal = 0;

  /// Phrases de plus de 30 mots.
  int phrasesLongues = 0;

  void ajouter(Lisibilite autre) {
    phrases += autre.phrases;
    mots += autre.mots;
    syllabesTotal += autre.syllabesTotal;
    phrasesLongues += autre.phrasesLongues;
  }

  double get motsParPhrase => phrases == 0 ? 0 : mots / phrases;
  double get syllabesParMot => mots == 0 ? 0 : syllabesTotal / mots;

  /// Indice de Kandel et Moles : 207 − 1,015 × mots par phrase − 73,6 × syllabes par mot.
  /// Plus il est haut, plus le texte est facile (comme l'indice de Flesch).
  double get indice => mots == 0 ? 0 : 207 - 1.015 * motsParPhrase - 73.6 * syllabesParMot;

  /// Appréciation de l'indice, selon l'échelle de Flesch.
  String get appreciation {
    final i = indice;
    if (mots == 0) return '';
    if (i >= 90) return 'très facile';
    if (i >= 80) return 'facile';
    if (i >= 70) return 'assez facile';
    if (i >= 60) return 'standard';
    if (i >= 50) return 'assez difficile';
    if (i >= 30) return 'difficile';
    return 'très difficile';
  }
}

/// Mesure un texte brut (sans Markdown).
Lisibilite mesurerLisibilite(String texte) {
  final r = Lisibilite();
  for (final phrase in texte.split(RegExp(r'(?<=[.!?…])["»”)\s]+|\n+'))) {
    final mots = RegExp(r'[\p{L}\p{N}]+', unicode: true)
        .allMatches(phrase)
        .map((m) => m[0]!)
        // « l' », « d' », « qu' » : rattachés au mot suivant.
        .where((m) => RegExp(r'[aeiouyàâäéèêëîïôöûùüÿœæ0-9]', caseSensitive: false).hasMatch(m))
        .toList();
    if (mots.isEmpty) continue;
    r.phrases++;
    r.mots += mots.length;
    r.syllabesTotal += mots.fold<int>(0, (n, m) => n + (RegExp(r'^[0-9]+$').hasMatch(m) ? 2 : syllabes(m)));
    if (mots.length > 30) r.phrasesLongues++;
  }
  return r;
}
