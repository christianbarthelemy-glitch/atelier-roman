// Typographie fine du français : apostrophe typographique, espaces surnuméraires,
// espaces insécables. Chaque règle peut être vérifiée par Grammalecte (catégories
// « apos », « esp », « nbsp ») et corrigée automatiquement pendant la frappe et la dictée.

/// Règles de typographie fine : clé Grammalecte → (intitulé, explication).
const reglesTypographie = <String, (String, String)>{
  'apos': ('Apostrophe typographique', 'Remplace l\'apostrophe droite \' par l\'apostrophe courbe ’.'),
  'esp': ('Espaces en trop', 'Pas de double espace, ni d\'espace en début de paragraphe.'),
  'nbsp': (
    'Espaces insécables',
    'Espace insécable avant ; : ! ? » et après « (elle ne se sépare jamais du signe en fin de ligne).'
  ),
};

/// Espace insécable (U+00A0), acceptée par Grammalecte et présente dans toutes les polices.
const insecable = '\u00a0';

const _espaces = ' \u00a0\u202f';

bool _lettreOuChiffre(String c) => RegExp(r'[\p{L}\p{N}’)\]…]', unicode: true).hasMatch(c);

/// Correction à appliquer après la frappe du caractère [c] à la position [i] de [texte]
/// (texte qui contient déjà ce caractère). Renvoie (début, longueur, remplacement) ou null.
(int, int, String)? correctionFrappe(String texte, int i, String c, Map<String, bool> regles) {
  if (i < 0 || i >= texte.length || texte[i] != c) return null;
  final avant = i > 0 ? texte[i - 1] : '\n';
  if (regles['apos'] == true && c == "'") return (i, 1, '’');
  if (c == ' ') {
    if (regles['nbsp'] == true && avant == '«') return (i, 1, insecable);
    if (regles['esp'] == true && (avant == '\n' || _espaces.contains(avant))) return (i, 1, '');
  }
  if (regles['nbsp'] == true && ';:!?»'.contains(c)) {
    // « mot ? » : l'espace ordinaire devient insécable.
    if (avant == ' ') return (i - 1, 1, insecable);
    // « mot? » : l'espace est ajoutée (pas pour « : », à cause des heures et des adresses).
    if (c != ':' && _lettreOuChiffre(avant)) return (i, 0, insecable);
  }
  if (regles['nbsp'] == true && c != '«' && avant == '«' && c != '\n' && !_espaces.contains(c)) {
    return (i, 0, insecable);
  }
  return null;
}

/// Corrige un texte entier (dictée, texte collé…) selon les règles activées.
String corrigerTexte(String t, Map<String, bool> regles) {
  if (regles['apos'] == true) t = t.replaceAll("'", '’');
  if (regles['esp'] == true) t = t.replaceAll(RegExp(' {2,}'), ' ');
  if (regles['nbsp'] == true) {
    t = t
        .replaceAllMapped(RegExp(r' ([;:!?»])'), (m) => '$insecable${m[1]}')
        .replaceAllMapped(RegExp(r'([\p{L}\p{N}’)\]…])([;!?»])', unicode: true), (m) => '${m[1]}$insecable${m[2]}')
        .replaceAll('« ', '«$insecable')
        .replaceAllMapped(RegExp(r'«(?=[^\s\u00a0\u202f])'), (_) => '«$insecable');
  }
  return t;
}
