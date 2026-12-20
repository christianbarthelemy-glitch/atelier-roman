// Caractères spéciaux : majuscules accentuées, ponctuation, symboles, grec, et
// « styles de lettres » (𝓐 𝔄 𝔸 𝐀 ᴀ Ⓐ…) tirés des alphabets mathématiques d'Unicode.
//
// Ces lettres stylées ne sont pas une police : ce sont d'autres caractères, qui
// s'affichent partout de la même façon (titres, effets ponctuels), mais que le
// correcteur, la recherche et les lecteurs d'écran ne lisent pas comme des lettres.

/// Une famille de caractères à insérer.
class FamilleCaracteres {
  const FamilleCaracteres(this.nom, this.caracteres);
  final String nom;
  final List<String> caracteres;
}

List<String> _liste(String s) => s.runes.map(String.fromCharCode).where((c) => c != ' ').toList();

/// Espaces qui ne se voient pas dans une grille : nom affiché.
const nomsEspaces = {
  '\u00A0': 'Espace insécable',
  '\u202F': 'Espace fine insécable',
};

final famillesCaracteres = <FamilleCaracteres>[
  FamilleCaracteres('Majuscules accentuées', _liste('À Â Ä Æ Ç É È Ê Ë Î Ï Ô Ö Œ Ù Û Ü Ÿ Á Í Ó Ú Ý Ã Ñ Õ Å Ø Ì Ò')),
  FamilleCaracteres('Minuscules', _liste('à â ä æ ç é è ê ë î ï ô ö œ ù û ü ÿ á í ó ú ý ã ñ õ å ø ì ò ß')),
  FamilleCaracteres('Ponctuation', [
    ..._liste('« » ‹ › “ ” ‘ ’ „ — – ‑ … · • ¡ ¿ § ¶ † ‡ ⁂ ※ ′ ″ ‰'),
    ...nomsEspaces.keys,
  ]),
  FamilleCaracteres('Symboles',
      _liste('© ® ™ ° € £ \$ ¥ ¢ × ÷ ± ≈ ≠ ≤ ≥ ∞ ½ ¼ ¾ ⅓ ¹ ² ³ ª º № ← → ↑ ↓ ↔ ⇒ ★ ☆ ♥ ♦ ♣ ♠ ✓ ✗ ☐ ☑ ♪ ♫ ☀ ☾ ✝ ✉ ☎ ⚔')),
  FamilleCaracteres('Grec', _liste('Α Β Γ Δ Ε Ζ Η Θ Ι Κ Λ Μ Ν Ξ Ο Π Ρ Σ Τ Υ Φ Χ Ψ Ω α β γ δ ε ζ η θ ι κ λ μ ν ξ ο π ρ σ ς τ υ φ χ ψ ω')),
];

/// Un style de lettres : l'alphabet Unicode qui le donne.
class StyleLettres {
  const StyleLettres(this.id, this.nom, {this.majuscule, this.minuscule, this.chiffre, this.exceptions = const {}, this.table});
  final String id;
  final String nom;

  /// Premier caractère de la série (A, a, 0), ou null si la série n'existe pas.
  final int? majuscule;
  final int? minuscule;
  final int? chiffre;

  /// Lettres placées ailleurs dans Unicode (ℬ, ℭ, ℍ…).
  final Map<String, int> exceptions;

  /// Correspondance complète (petites capitales), à la place des séries.
  final Map<String, String>? table;

  /// Le texte écrit dans ce style. Les lettres accentuées gardent leur accent
  /// (lettre stylée + accent « combinant ») ; le reste est inchangé.
  String appliquer(String texte) {
    final sortie = StringBuffer();
    for (final r in texte.runes) {
      final c = String.fromCharCode(r);
      final d = _decomposition[c];
      if (d != null) {
        sortie
          ..write(_lettre(d.$1))
          ..write(d.$2);
      } else {
        sortie.write(_lettre(c));
      }
    }
    return sortie.toString();
  }

  String _lettre(String c) {
    if (table != null) return table![c] ?? c;
    final e = exceptions[c];
    if (e != null) return String.fromCharCode(e);
    final u = c.codeUnitAt(0);
    if (c.length != 1) return c;
    if (u >= 0x41 && u <= 0x5A && majuscule != null) return String.fromCharCode(majuscule! + u - 0x41);
    if (u >= 0x61 && u <= 0x7A && minuscule != null) return String.fromCharCode(minuscule! + u - 0x61);
    if (u >= 0x30 && u <= 0x39 && chiffre != null) return String.fromCharCode(chiffre! + u - 0x30);
    return c;
  }
}

/// Lettre accentuée → (lettre de base, accent combinant).
final Map<String, (String, String)> _decomposition = () {
  const accents = {'grave': '\u0300', 'aigu': '\u0301', 'circ': '\u0302', 'trema': '\u0308', 'cedille': '\u0327', 'tilde': '\u0303'};
  final m = <String, (String, String)>{};
  void ajouter(String lettres, String base, String accent) {
    for (final l in _liste(lettres)) {
      m[l] = (l == l.toUpperCase() ? base.toUpperCase() : base, accents[accent]!);
    }
  }

  ajouter('àÀ', 'a', 'grave');
  ajouter('âÂ', 'a', 'circ');
  ajouter('äÄ', 'a', 'trema');
  ajouter('áÁ', 'a', 'aigu');
  ajouter('ãÃ', 'a', 'tilde');
  ajouter('çÇ', 'c', 'cedille');
  ajouter('éÉ', 'e', 'aigu');
  ajouter('èÈ', 'e', 'grave');
  ajouter('êÊ', 'e', 'circ');
  ajouter('ëË', 'e', 'trema');
  ajouter('îÎ', 'i', 'circ');
  ajouter('ïÏ', 'i', 'trema');
  ajouter('íÍ', 'i', 'aigu');
  ajouter('ìÌ', 'i', 'grave');
  ajouter('ôÔ', 'o', 'circ');
  ajouter('öÖ', 'o', 'trema');
  ajouter('óÓ', 'o', 'aigu');
  ajouter('òÒ', 'o', 'grave');
  ajouter('õÕ', 'o', 'tilde');
  ajouter('ùÙ', 'u', 'grave');
  ajouter('ûÛ', 'u', 'circ');
  ajouter('üÜ', 'u', 'trema');
  ajouter('úÚ', 'u', 'aigu');
  ajouter('ÿŸ', 'y', 'trema');
  ajouter('ñÑ', 'n', 'tilde');
  return m;
}();

Map<String, String> _petitesCapitales() {
  const minuscules = 'abcdefghijklmnopqrstuvwxyz';
  const capitales = 'ᴀʙᴄᴅᴇꜰɢʜɪᴊᴋʟᴍɴᴏᴘꞯʀꜱᴛᴜᴠᴡxʏᴢ';
  final m = <String, String>{};
  final cs = _liste(capitales);
  for (var i = 0; i < minuscules.length; i++) {
    m[minuscules[i]] = cs[i];
  }
  return m;
}

Map<String, String> _cerclees() => {
      for (var i = 0; i < 26; i++) String.fromCharCode(0x41 + i): String.fromCharCode(0x24B6 + i),
      for (var i = 0; i < 26; i++) String.fromCharCode(0x61 + i): String.fromCharCode(0x24D0 + i),
      '0': '\u24EA',
      for (var i = 1; i <= 9; i++) '$i': String.fromCharCode(0x2460 + i - 1),
    };

final stylesLettres = <StyleLettres>[
  const StyleLettres('gras', 'Gras', majuscule: 0x1D400, minuscule: 0x1D41A, chiffre: 0x1D7CE),
  const StyleLettres('italique', 'Italique', majuscule: 0x1D434, minuscule: 0x1D44E, exceptions: {'h': 0x210E}),
  const StyleLettres('gras-italique', 'Gras italique', majuscule: 0x1D468, minuscule: 0x1D482),
  const StyleLettres('cursive', 'Cursive', majuscule: 0x1D49C, minuscule: 0x1D4B6, exceptions: {
    'B': 0x212C, 'E': 0x2130, 'F': 0x2131, 'H': 0x210B, 'I': 0x2110, 'L': 0x2112, 'M': 0x2133, 'R': 0x211B,
    'e': 0x212F, 'g': 0x210A, 'o': 0x2134,
  }),
  const StyleLettres('cursive-grasse', 'Cursive grasse', majuscule: 0x1D4D0, minuscule: 0x1D4EA),
  const StyleLettres('gothique', 'Gothique', majuscule: 0x1D504, minuscule: 0x1D51E, exceptions: {
    'C': 0x212D, 'H': 0x210C, 'I': 0x2111, 'R': 0x211C, 'Z': 0x2128,
  }),
  const StyleLettres('gothique-grasse', 'Gothique grasse', majuscule: 0x1D56C, minuscule: 0x1D586),
  const StyleLettres('ajouree', 'Ajourée (double trait)', majuscule: 0x1D538, minuscule: 0x1D552, chiffre: 0x1D7D8, exceptions: {
    'C': 0x2102, 'H': 0x210D, 'N': 0x2115, 'P': 0x2119, 'Q': 0x211A, 'R': 0x211D, 'Z': 0x2124,
  }),
  const StyleLettres('sans', 'Sans empattement', majuscule: 0x1D5A0, minuscule: 0x1D5BA, chiffre: 0x1D7E2),
  const StyleLettres('sans-gras', 'Sans empattement gras', majuscule: 0x1D5D4, minuscule: 0x1D5EE, chiffre: 0x1D7EC),
  const StyleLettres('sans-italique', 'Sans empattement italique', majuscule: 0x1D608, minuscule: 0x1D622),
  const StyleLettres('machine', 'Machine à écrire', majuscule: 0x1D670, minuscule: 0x1D68A, chiffre: 0x1D7F6),
  StyleLettres('petites-capitales', 'Petites capitales', table: _petitesCapitales()),
  StyleLettres('cerclees', 'Cerclées', table: _cerclees()),
  const StyleLettres('pleine-chasse', 'Pleine chasse', majuscule: 0xFF21, minuscule: 0xFF41, chiffre: 0xFF10),
];

/// Changements de casse d'un texte (les accents sont gardés : « école » → « ÉCOLE »).
String enMajuscules(String t) => t.toUpperCase();
String enMinuscules(String t) => t.toLowerCase();

/// Première lettre de chaque phrase en majuscule (« ÉTÉ. eN ville » → « Été. En ville »).
String enPhrase(String t) {
  final b = StringBuffer();
  var debut = true;
  for (final r in t.runes) {
    final c = String.fromCharCode(r);
    if (RegExp(r'\p{L}', unicode: true).hasMatch(c)) {
      b.write(debut ? c.toUpperCase() : c.toLowerCase());
      debut = false;
    } else {
      b.write(c);
      if (RegExp(r'[.!?…\n]').hasMatch(c)) debut = true;
    }
  }
  return b.toString();
}

/// Première lettre de chaque mot en majuscule (« île de france » → « Île De France »).
String enTitre(String t) => t.toLowerCase().replaceAllMapped(
      RegExp(r"(^|[\s\-'’«“(])(\p{L})", unicode: true),
      (m) => '${m[1]}${m[2]!.toUpperCase()}',
    );
