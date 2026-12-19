// Dates souples : une date précise (12 mars 1908, 1908-03-12, 12/03/1908) ou
// approximative (vers 1908, printemps 1912, fin 1914, années 1920), écrite
// librement dans une fiche. Graphiarium en tire, quand il le peut, une date
// pour ranger la chronologie (même lecture que le cœur Rust, cle_date) et
// l'affiche « comprise » sous le champ. Un texte non compris (« avant la
// guerre ») est gardé tel quel et ne sert pas aux calculs.

const _moisNoms = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

const _mois = <String, int>{
  'janvier': 1, 'janv': 1, 'fevrier': 2, 'fevr': 2, 'fev': 2, 'mars': 3, 'avril': 4, 'avr': 4, 'mai': 5, 'juin': 6,
  'juillet': 7, 'juil': 7, 'aout': 8, 'septembre': 9, 'sept': 9, 'octobre': 10, 'oct': 10, 'novembre': 11, 'nov': 11,
  'decembre': 12, 'dec': 12,
};

/// Saisons et moments de l'année : mois retenu pour ranger.
const _moments = <String, (int, String)>{
  'printemps': (4, 'printemps'),
  'ete': (7, 'été'),
  'automne': (10, 'automne'),
  'hiver': (1, 'hiver'),
  'debut': (2, 'début'),
  'milieu': (6, 'milieu'),
  'fin': (11, 'fin'),
};

const _approximations = {'vers', 'environ', 'env', 'circa', 'ca', 'approx', 'avant', 'apres', 'annees', 'autour', 'peut', 'etre'};

String _sansAccents(String t) => t
    .toLowerCase()
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[ûùü]'), 'u')
    .replaceAll(RegExp('[âà]'), 'a')
    .replaceAll('ô', 'o')
    .replaceAll(RegExp('[îï]'), 'i');

class DateSouple {
  const DateSouple({required this.texte, this.annee, this.mois, this.jour, this.approximative = false, this.moment});

  /// Ce que l'auteur a écrit.
  final String texte;
  final int? annee;
  final int? mois;
  final int? jour;

  /// « vers », « environ », saison, « années 1920 »… : la date n'est pas exacte.
  final bool approximative;

  /// Saison ou moment de l'année écrit (printemps, fin…), à la place du mois.
  final String? moment;

  /// La date sert aux calculs (chronologie).
  bool get comprise => annee != null;

  /// Lit une date libre.
  factory DateSouple.lire(String texte) {
    final t = texte.trim();
    if (t.isEmpty) return DateSouple(texte: texte);
    // Date du calendrier (enregistrée par les versions précédentes : 1908-03-12 ou 1908-03-12T00:00:00).
    final iso = RegExp(r'^(-?\d{1,4})-(\d{1,2})(?:-(\d{1,2}))?(?:[T ].*)?$').firstMatch(t);
    if (iso != null) {
      return DateSouple(texte: texte, annee: int.parse(iso[1]!), mois: int.parse(iso[2]!), jour: iso[3] == null ? null : int.parse(iso[3]!));
    }
    final jma = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](-?\d{3,4})$').firstMatch(t);
    if (jma != null) {
      return DateSouple(texte: texte, annee: int.parse(jma[3]!), mois: int.parse(jma[2]!), jour: int.parse(jma[1]!));
    }
    final simple = _sansAccents(t);
    final mots = simple.split(RegExp(r'[^a-z0-9-]+')).where((m) => m.isNotEmpty).toList();
    final nombres = [for (final m in RegExp(r'-?\d+').allMatches(simple)) int.parse(m[0]!)];
    final negatif = t.startsWith('-');
    final iAnnee = nombres.indexWhere((n) => n.abs() > 31);
    if (iAnnee < 0) {
      return DateSouple(texte: texte);
    }
    var annee = nombres[iAnnee];
    if (negatif && annee > 0) annee = -annee;
    int? mois;
    String? moment;
    for (final m in mots) {
      if (_mois.containsKey(m)) {
        mois = _mois[m];
        break;
      }
    }
    if (mois == null) {
      for (final m in mots) {
        final x = _moments[m];
        if (x != null) {
          mois = x.$1;
          moment = x.$2;
          break;
        }
      }
    }
    int? jour;
    if (mois != null && moment == null) {
      for (var i = 0; i < nombres.length; i++) {
        if (i != iAnnee && nombres[i] >= 1 && nombres[i] <= 31) {
          jour = nombres[i];
          break;
        }
      }
    }
    final approx = moment != null || mots.any(_moments.containsKey) || mots.any(_approximations.contains) || t.contains('~') || t.contains('≈') || t.contains('?');
    return DateSouple(texte: texte, annee: annee, mois: mois, jour: jour, approximative: approx, moment: moment);
  }

  /// Date d'un sélecteur de date, écrite pour un lecteur (« 12 mars 1908 »).
  static String ecrire(DateTime d) => '${d.day == 1 ? '1er' : d.day} ${_moisNoms[d.month - 1]} ${d.year}';

  /// Date proposée au sélecteur de date.
  DateTime? get pourCalendrier => annee == null || annee! < 1 ? null : DateTime(annee!, mois ?? 1, jour ?? 1);

  /// Ce que Graphiarium a compris (« ≈ printemps 1912 », « 12 mars 1908 »).
  String get comprehension {
    if (annee == null) return '';
    final an = annee! < 0 ? '${-annee!} av. J.-C.' : '$annee';
    final m = mois == null ? '' : (moment ?? _moisNoms[mois! - 1]);
    final j = jour == null ? '' : (jour == 1 ? '1er ' : '$jour ');
    final date = [if (m.isNotEmpty) '$j$m', an].join(' ');
    return approximative ? '≈ $date' : date;
  }

  /// Âge (en années) à une date donnée, s'il se calcule.
  int? ageA(DateTime d) {
    if (annee == null) return null;
    var age = d.year - annee!;
    if (mois != null && (d.month < mois! || (d.month == mois! && jour != null && d.day < jour!))) age--;
    return age;
  }
}
