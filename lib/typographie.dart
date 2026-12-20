// Typographie fine du français : apostrophe typographique, guillemets de dialogue,
// espaces surnuméraires, espaces insécables. Chaque règle peut être corrigée
// automatiquement pendant la frappe et la dictée ; sauf les guillemets, elles peuvent
// aussi être vérifiées par Grammalecte (catégories « apos », « esp », « nbsp »).
import 'package:flutter_quill/quill_delta.dart' show Delta;

/// Règles de typographie fine : clé Grammalecte → (intitulé, explication).
const reglesTypographie = <String, (String, String)>{
  'apos': ('Apostrophe typographique', 'Remplace l\'apostrophe droite \' par l\'apostrophe courbe ’.'),
  'guill': (
    'Guillemets de dialogue',
    'Remplace les guillemets droits " par « et » : le premier ouvre, le suivant ferme, et ainsi de suite '
        '(les « » déjà présents dans la scène comptent).'
  ),
  'esp': ('Espaces en trop', 'Pas de double espace, ni d\'espace en début de paragraphe.'),
  'nbsp': (
    'Espaces insécables',
    'Espace insécable avant ; : ! ? » et après « (elle ne se sépare jamais du signe en fin de ligne).'
  ),
};

/// Règles que Grammalecte ne vérifie pas (correction automatique seulement).
const reglesSansGrammalecte = {'guill'};

/// Espace insécable (U+00A0), acceptée par Grammalecte et présente dans toutes les polices.
const insecable = '\u00a0';

const _espaces = ' \u00a0\u202f';

bool _lettreOuChiffre(String c) => RegExp(r'[\p{L}\p{N}’)\]…]', unicode: true).hasMatch(c);

/// Un guillemet est ouvert à la fin de [texte] : le dernier guillemet est « (ou un "
/// de rang impair, en comptant « et » comme des guillemets déjà placés).
bool guillemetOuvert(String texte) {
  var ouvert = false;
  for (var k = 0; k < texte.length; k++) {
    switch (texte[k]) {
      case '«':
        ouvert = true;
      case '»':
        ouvert = false;
      case '"':
        ouvert = !ouvert;
    }
  }
  return ouvert;
}

/// Remplace les guillemets droits de [t] : ouvrant si aucun guillemet n'est ouvert,
/// fermant sinon ([ouvert] : état au début du texte). Avec [insecables], l'espace
/// après « et avant » devient insécable (ajoutée s'il n'y en a pas).
String convertirGuillemets(String t, {bool ouvert = false, bool insecables = false}) {
  if (!t.contains('"')) return t;
  const blancs = ' \t\u00a0\u202f';
  final sortie = <String>[];
  var k = 0;
  while (k < t.length) {
    final c = t[k++];
    if (c != '"') {
      if (c == '«') ouvert = true;
      if (c == '»') ouvert = false;
      sortie.add(c);
      continue;
    }
    if (!ouvert) {
      sortie.add('«');
      if (insecables) {
        while (k < t.length && blancs.contains(t[k])) {
          k++;
        }
        if (k < t.length && t[k] != '\n') sortie.add(insecable);
      }
    } else {
      if (insecables) {
        // Espaces avant le guillemet fermant retirées, puis une insécable (sauf en début de ligne).
        while (sortie.isNotEmpty && blancs.contains(sortie.last)) {
          sortie.removeLast();
        }
        if (sortie.isNotEmpty && sortie.last != '\n') sortie.add(insecable);
      }
      sortie.add('»');
    }
    ouvert = !ouvert;
  }
  return sortie.join();
}

/// Correction à appliquer après la frappe du caractère [c] à la position [i] de [texte]
/// (texte qui contient déjà ce caractère). Renvoie (début, longueur, remplacement) ou null.
(int, int, String)? correctionFrappe(String texte, int i, String c, Map<String, bool> regles) {
  if (i < 0 || i >= texte.length || texte[i] != c) return null;
  final avant = i > 0 ? texte[i - 1] : '\n';
  if (regles['apos'] == true && c == "'") return (i, 1, '’');
  if (regles['guill'] == true && c == '"') {
    if (!guillemetOuvert(texte.substring(0, i))) return (i, 1, '«');
    // Guillemet fermant : précédé d'une insécable (« Bonjour. »), sauf en début de ligne.
    if (regles['nbsp'] != true || avant == '\n' || avant == insecable || avant == '\u202f') return (i, 1, '»');
    if (avant == ' ') return (i - 1, 2, '$insecable»');
    return (i, 1, '$insecable»');
  }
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
/// [guillemetOuvert] : un guillemet est déjà ouvert avant ce texte (règle « guill »).
String corrigerTexte(String t, Map<String, bool> regles, {bool guillemetOuvert = false}) {
  if (regles['apos'] == true) t = t.replaceAll("'", '’');
  if (regles['guill'] == true) {
    t = convertirGuillemets(t, ouvert: guillemetOuvert, insecables: regles['nbsp'] == true);
  }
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
