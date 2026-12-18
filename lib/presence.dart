// Présence des personnages : combien de fois chacun est nommé dans chaque chapitre,
// ses absences prolongées, et la répartition des points de vue.
import 'ecrans/lier_fiches.dart' show clesDeNom, sansAccents;

/// Texte ramené à des mots minuscules sans accents, entourés d'espaces.
String normaliserPourPresence(String texte) =>
    ' ${sansAccents(texte).replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), ' ')} ';

int _compter(String t, String cle) {
  if (cle.isEmpty) return 0;
  final motif = ' $cle ';
  var n = 0;
  var i = t.indexOf(motif);
  while (i >= 0) {
    n++;
    i = t.indexOf(motif, i + motif.length - 1);
  }
  return n;
}

/// Nombre de mentions d'un nom dans un texte normalisé : le plus grand nombre
/// d'apparitions parmi son nom entier et chacun de ses mots (« Alice », « Morvan »).
int mentions(String nom, String texteNormalise) {
  var n = 0;
  for (final c in clesDeNom(nom)) {
    final cle = c.replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), ' ').trim();
    final k = _compter(texteNormalise, cle);
    if (k > n) n = k;
  }
  return n;
}

/// Plus longue absence d'un personnage (chapitres consécutifs sans mention), comptée
/// seulement après sa première apparition. Renvoie (premier chapitre absent, nombre),
/// indices à partir de 0, ou null s'il n'apparaît jamais.
(int, int)? plusLongueAbsence(List<int> parChapitre) {
  final premier = parChapitre.indexWhere((n) => n > 0);
  if (premier < 0) return null;
  var meilleur = (0, 0);
  var debut = -1;
  for (var i = premier; i <= parChapitre.length; i++) {
    final absent = i < parChapitre.length && parChapitre[i] == 0;
    if (absent && debut < 0) debut = i;
    if (!absent && debut >= 0) {
      if (i - debut > meilleur.$2) meilleur = (debut, i - debut);
      debut = -1;
    }
  }
  return meilleur;
}
