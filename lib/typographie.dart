// Typographie fine du français : apostrophe typographique, espaces surnuméraires,
// espaces insécables. Chaque règle peut être vérifiée par Grammalecte (catégories
// « apos », « esp », « nbsp ») et corrigée automatiquement pendant la frappe et la dictée.
import 'package:flutter_quill/quill_delta.dart' show Delta;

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

/// Corrections à appliquer après l'insertion de [insere] à la position [i] de [texte]
/// (texte qui le contient déjà), triées par position. Une lettre seule : toutes les
/// règles ([correctionFrappe]). Un mot envoyé d'un bloc par le clavier (sans saut de
/// ligne, 60 caractères au plus) : ses apostrophes droites. Dans les deux cas,
/// l'apostrophe droite juste avant l'insertion est corrigée (clavier qui l'avait
/// laissée en attente avec le mot en cours).
List<(int, int, String)> correctionsFrappe(String texte, int i, String insere, Map<String, bool> regles) {
  if (insere.isEmpty || i < 0 || i + insere.length > texte.length || texte.substring(i, i + insere.length) != insere) {
    return const [];
  }
  final l = <(int, int, String)>[];
  final apos = regles['apos'] == true;
  if (apos && i > 0 && texte[i - 1] == "'") l.add((i - 1, 1, '’'));
  if (insere.length == 1) {
    final c = correctionFrappe(texte, i, insere, regles);
    if (c != null) l.add(c);
  } else if (apos && insere.length <= 60 && !insere.contains('\n')) {
    for (var k = 0; k < insere.length; k++) {
      if (insere[k] == "'") l.add((i + k, 1, '’'));
    }
  }
  l.sort((a, b) => a.$1.compareTo(b.$1));
  return l;
}

/// Position et texte inséré d'une modification de l'éditeur (une seule insertion
/// de texte, éventuellement avec des suppressions), sinon null.
(int, String)? insertionDe(Delta modification) {
  var position = 0;
  String? insere;
  for (final op in modification.toList()) {
    if (op.isInsert) {
      if (insere != null || op.data is! String) return null;
      insere = op.data as String;
    } else if (op.isRetain && insere == null) {
      position += op.length ?? 0;
    }
  }
  return insere == null ? null : (position, insere);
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

/// Nettoie un texte importé (fichier ou presse-papiers) selon les règles activées :
/// en plus de [corrigerTexte], les espaces et tabulations en début et en fin de ligne
/// sont retirées (règle « esp »). Avec [lignesParagraphes] (texte brut, presse-papiers),
/// chaque ligne devient un paragraphe : sinon le Markdown les fondrait en un seul.
String corrigerImport(String t, Map<String, bool> regles, {bool lignesParagraphes = false}) {
  t = t.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (lignesParagraphes) {
    t = t.split(RegExp(r'\n(?:[ \t\u00a0\u202f]*\n)*')).join('\n\n');
  }
  if (regles['esp'] == true) {
    t = t
        .split('\n')
        .map((l) => l.replaceAll('\t', ' ').replaceAll(RegExp('^[ \u00a0\u202f]+|[ \u00a0\u202f]+\$'), ''))
        .join('\n');
  }
  return corrigerTexte(t, regles);
}

/// Nombre de caractères différents entre [avant] et [apres] (approximation du nombre
/// de corrections, pour l'annoncer à l'utilisateur).
int nombreCorrections(String avant, String apres) {
  var n = 0, i = 0, j = 0;
  while (i < avant.length && j < apres.length) {
    if (avant[i] == apres[j]) {
      i++;
      j++;
      continue;
    }
    n++;
    // Caractère remplacé, ajouté ou retiré : on se recale sur le suivant identique.
    if (i + 1 < avant.length && j + 1 < apres.length && avant[i + 1] == apres[j + 1]) {
      i++;
      j++;
    } else if (j + 1 < apres.length && avant[i] == apres[j + 1]) {
      j++;
    } else {
      i++;
    }
  }
  return n + (avant.length - i) + (apres.length - j);
}
