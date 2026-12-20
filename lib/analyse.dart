// Analyse du manuscrit : volume des chapitres et scènes, et estimation de la
// répartition entre dialogues, action, narration et description.
//
// L'estimation est volontairement simple et instantanée (aucune IA) :
//  - dialogues : paragraphes qui commencent par un tiret (—, – ou -) et passages
//    entre guillemets « … » ;
//  - hors dialogues, chaque phrase est classée selon sa longueur :
//    moins de 10 mots = action (rythme rapide), 10 à 18 mots = narration,
//    plus de 18 mots = description (phrases amples).
// Les seuils sont réglables ci-dessous.

const int seuilAction = 10;
const int seuilDescription = 18;

enum Categorie {
  dialogues('Dialogues'),
  action('Action'),
  narration('Narration'),
  description('Description');

  const Categorie(this.libelle);
  final String libelle;
}

/// Nombre de mots et de signes (espaces comprises) par catégorie.
class Repartition {
  final Map<Categorie, int> mots = {for (final c in Categorie.values) c: 0};
  final Map<Categorie, int> signes = {for (final c in Categorie.values) c: 0};

  int get totalMots => mots.values.fold(0, (a, b) => a + b);
  int get totalSignes => signes.values.fold(0, (a, b) => a + b);

  int total({required bool enSignes}) => enSignes ? totalSignes : totalMots;
  int de(Categorie c, {required bool enSignes}) => (enSignes ? signes : mots)[c]!;

  void ajouter(Repartition autre) {
    for (final c in Categorie.values) {
      mots[c] = mots[c]! + autre.mots[c]!;
      signes[c] = signes[c]! + autre.signes[c]!;
    }
  }

  void _compter(Categorie c, String texte) {
    final t = texte.trim();
    if (t.isEmpty) return;
    mots[c] = mots[c]! + _nombreMots(t);
    signes[c] = signes[c]! + t.length;
  }
}

final _lettre = RegExp(r'[\p{L}\p{N}]', unicode: true);
int _nombreMots(String t) => t.split(RegExp(r'\s+')).where(_lettre.hasMatch).length;

final _image = RegExp(r'^!\[[^\]\n]*\]\([^)\s]+\)\{fiche=[^}\s]*\}\s*$');

/// Retire les marques Markdown pour ne garder que le texte lu.
String texteBrut(String ligne) => ligne
    .replaceFirst(RegExp(r'^\s*&nbsp;\s*$'), '')
    .replaceAll(RegExp(r'\^\[(?:\\.|[^\]\\])*\]'), '')
    .replaceFirst(RegExp(r'\s*\{align=\w+\}$'), '')
    .replaceFirst(RegExp(r'^(#{1,3}|>|[-+]|\d+\.)\s+'), '')
    .replaceAll(RegExp(r'</?u>|\*\*|~~|=='), '')
    .replaceAll(RegExp(r'(?<!\\)[*_]'), '')
    .replaceAll(RegExp(r'\\(.)'), r'$1');

/// Analyse le Markdown d'une scène.
Repartition analyserTexte(String markdown) {
  final r = Repartition();
  for (final brute in markdown.split('\n')) {
    final ligne = brute.trim();
    if (ligne.isEmpty || _image.hasMatch(ligne) || RegExp(r'^(-{3,}|\*{3,}|⁂)$').hasMatch(ligne)) continue;
    // Un paragraphe qui commence par un tiret (—, – ou « - », que l'éditeur range
    // en liste à puces) est une réplique.
    if (RegExp(r'^[—–]|^- ').hasMatch(ligne)) {
      r._compter(Categorie.dialogues, texteBrut(ligne.replaceFirst(RegExp(r'^[—–-]\s*'), '')));
      continue;
    }
    var texte = texteBrut(ligne);
    // Passages entre guillemets : dialogues.
    texte = texte.replaceAllMapped(RegExp(r'«([^»]*)»'), (m) {
      r._compter(Categorie.dialogues, m[1]!);
      return ' ';
    });
    // Le reste, phrase par phrase.
    for (final phrase in texte.split(RegExp(r'(?<=[.!?…])\s+'))) {
      final n = _nombreMots(phrase);
      if (n == 0) continue;
      final c = n < seuilAction
          ? Categorie.action
          : (n <= seuilDescription ? Categorie.narration : Categorie.description);
      r._compter(c, phrase);
    }
  }
  return r;
}
