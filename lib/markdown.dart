// Conversion entre le Markdown des fichiers de scène et le « Delta » de
// l'éditeur flutter_quill.
//
// Sous-ensemble pris en charge, volontairement simple et stable :
//   paragraphes, **gras**, *italique*, ***gras italique***, <u>souligné</u>,
//   ~~barré~~, ==surligné==, intertitres (#, ##, ###), citations (> ...),
//   listes (- puce, 1. numéro), séparateur de scène (---),
//   alignement en fin de paragraphe : {align=center}, {align=right}, {align=justify}
//   image liée à une fiche : ![légende](medias/x.png){fiche=fiches/personnages/alice.md}
//   image seule (importée d'un document) : ![légende](medias/x.png){fiche=}
//   ligne vide voulue (paragraphe vide) : &nbsp; seul sur sa ligne
//   note (bas de page ou fin de chapitre, choisi à l'export) : ^[texte de la note]
import 'dart:convert';

/// Type d'embed de l'éditeur pour une image liée à une fiche.
const String typeImageFiche = 'imageFiche';

/// Type d'embed (dans la ligne) de l'éditeur pour une note : la donnée est le texte de la note.
const String typeNote = 'note';

/// Note au format Markdown (syntaxe des notes « en ligne » de Pandoc).
String noteVersMarkdown(String texte) =>
    '^[${texte.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim().replaceAllMapped(RegExp(r'([\\\[\]])'), (m) => '\\${m[1]}')}]';

/// Type d'embed de l'éditeur pour un séparateur de scène (⁂).
const String typeSeparateur = 'separateur';

final RegExp _motifImageFiche = RegExp(
  r'^!\[([^\]\n]*)\]\(([^)\s]+)\)\{fiche=([^}\s]*)\}\s*$',
);
final RegExp _motifTitre = RegExp(r'^(#{1,3})\s+(.*)$');
final RegExp _motifSeparateur = RegExp(r'^\s*(?:-{3,}|\*{3,}|\* \* \*|⁂)\s*$');
final RegExp _motifAlignement = RegExp(r'\s*\{align=(center|right|justify)\}$');
/// Paragraphe vide voulu par l'auteur (ligne sautée) : en Markdown, les lignes vides
/// ne font que séparer les paragraphes, il faut donc une marque.
const String ligneVide = '&nbsp;';

final RegExp _motifPuce = RegExp(r'^[-+] (.*)$');
final RegExp _motifNumero = RegExp(r'^\d+\. (.*)$');

/// Couleur du surligneur dans l'éditeur.
const String couleurSurligneur = '#fff59d';

/// Données d'une image liée à une fiche.
class ImageFiche {
  ImageFiche({required this.src, required this.alt, required this.fiche});
  final String src;
  final String alt;
  final String fiche;

  String versJson() => jsonEncode({'src': src, 'alt': alt, 'fiche': fiche});

  static ImageFiche depuisJson(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    return ImageFiche(
      src: (m['src'] ?? '') as String,
      alt: (m['alt'] ?? '') as String,
      fiche: (m['fiche'] ?? '') as String,
    );
  }

  String versMarkdown() =>
      '![${alt.replaceAll(RegExp(r'[\]\n]'), ' ')}]($src){fiche=$fiche}';
}

// ------------------------------------------------------------ Markdown → Delta

/// Convertit le Markdown d'une scène en opérations Delta (format JSON de Quill).
List<Map<String, dynamic>> markdownVersDelta(String markdown) {
  final ops = <Map<String, dynamic>>[];
  final lignes = markdown.replaceAll('\r\n', '\n').split('\n');
  final paragraphe = <String>[];
  String? alignParagraphe;

  void viderParagraphe() {
    if (paragraphe.isEmpty) return;
    _ajouterEnLigne(ops, paragraphe.join(' '));
    ops.add({
      'insert': '\n',
      'attributes': ?(alignParagraphe == null ? null : {'align': alignParagraphe}),
    });
    paragraphe.clear();
    alignParagraphe = null;
  }

  for (final brute in lignes) {
    var ligne = brute.trimRight();
    if (ligne.trim().isEmpty) {
      viderParagraphe();
      continue;
    }
    if (ligne.trim() == ligneVide) {
      viderParagraphe();
      ops.add({'insert': '\n'});
      continue;
    }
    String? align;
    final a = _motifAlignement.firstMatch(ligne);
    if (a != null && !_motifImageFiche.hasMatch(ligne.trim())) {
      align = a[1];
      ligne = ligne.substring(0, a.start);
    }
    Map<String, dynamic> attributsBloc(Map<String, dynamic> base) => {...base, 'align': ?align};
    final image = _motifImageFiche.firstMatch(ligne.trim());
    if (image != null) {
      viderParagraphe();
      final donnees = ImageFiche(
        alt: image[1]!,
        src: image[2]!,
        fiche: image[3]!,
      );
      ops.add({
        'insert': {typeImageFiche: donnees.versJson()},
      });
      ops.add({'insert': '\n'});
      continue;
    }
    if (_motifSeparateur.hasMatch(ligne)) {
      viderParagraphe();
      ops.add({
        'insert': {typeSeparateur: '⁂'},
      });
      ops.add({'insert': '\n'});
      continue;
    }
    final titre = _motifTitre.firstMatch(ligne);
    if (titre != null) {
      viderParagraphe();
      _ajouterEnLigne(ops, titre[2]!);
      ops.add({
        'insert': '\n',
        'attributes': attributsBloc({'header': titre[1]!.length}),
      });
      continue;
    }
    if (ligne.startsWith('>')) {
      viderParagraphe();
      _ajouterEnLigne(ops, ligne.replaceFirst(RegExp(r'^>\s?'), ''));
      ops.add({
        'insert': '\n',
        'attributes': attributsBloc({'blockquote': true}),
      });
      continue;
    }
    final puce = _motifPuce.firstMatch(ligne.trim());
    final numero = _motifNumero.firstMatch(ligne.trim());
    if (puce != null || numero != null) {
      viderParagraphe();
      _ajouterEnLigne(ops, (puce ?? numero)![1]!);
      ops.add({
        'insert': '\n',
        'attributes': attributsBloc({'list': puce != null ? 'bullet' : 'ordered'}),
      });
      continue;
    }
    paragraphe.add(ligne.trim());
    if (align != null) alignParagraphe = align;
  }
  viderParagraphe();
  if (ops.isEmpty) ops.add({'insert': '\n'});
  return _fusionner(ops);
}

/// Découpe une ligne en segments stylés (gras, italique, souligné, barré, surligné).
void _ajouterEnLigne(List<Map<String, dynamic>> ops, String texte) {
  var gras = false;
  var italique = false;
  var souligne = false;
  var barre = false;
  var surligne = false;
  final tampon = StringBuffer();

  void emettre() {
    if (tampon.isEmpty) return;
    final attributs = <String, dynamic>{
      if (gras) 'bold': true,
      if (italique) 'italic': true,
      if (souligne) 'underline': true,
      if (barre) 'strike': true,
      if (surligne) 'background': couleurSurligneur,
    };
    ops.add({
      'insert': tampon.toString(),
      if (attributs.isNotEmpty) 'attributes': attributs,
    });
    tampon.clear();
  }

  var i = 0;
  while (i < texte.length) {
    final c = texte[i];
    if (texte.startsWith('^[', i)) {
      // Note : jusqu'au crochet fermant (les crochets du texte de la note sont protégés par \).
      final note = StringBuffer();
      var j = i + 2;
      var fermee = false;
      var profondeur = 0; // crochets non protégés, appariés
      while (j < texte.length) {
        if (texte[j] == '\\' && j + 1 < texte.length) {
          note.write(texte[j + 1]);
          j += 2;
          continue;
        }
        if (texte[j] == '[') profondeur++;
        if (texte[j] == ']' && profondeur-- == 0) {
          fermee = true;
          break;
        }
        note.write(texte[j]);
        j++;
      }
      if (fermee) {
        emettre();
        ops.add({
          'insert': {typeNote: note.toString()},
        });
        i = j + 1;
        continue;
      }
    }
    if (c == '\\' && i + 1 < texte.length && r'\*_#>[]-~=<.+&^⁂'.contains(texte[i + 1])) {
      tampon.write(texte[i + 1]);
      i += 2;
      continue;
    }
    if (texte.startsWith('<u>', i) || texte.startsWith('</u>', i)) {
      emettre();
      souligne = texte[i + 1] != '/';
      i += souligne ? 3 : 4;
      continue;
    }
    if (texte.startsWith('~~', i)) {
      emettre();
      barre = !barre;
      i += 2;
      continue;
    }
    if (texte.startsWith('==', i)) {
      emettre();
      surligne = !surligne;
      i += 2;
      continue;
    }
    if (c == '*' || c == '_') {
      var n = 1;
      while (i + n < texte.length && texte[i + n] == c && n < 3) {
        n++;
      }
      // « l'_ » au milieu d'un mot n'est pas de l'italique (ex. nom_de_fichier).
      final dansMot =
          c == '_' &&
          i > 0 &&
          i + n < texte.length &&
          RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(texte[i - 1]) &&
          RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(texte[i + n]);
      if (!dansMot) {
        emettre();
        if (n >= 2) gras = !gras;
        if (n == 1 || n == 3) italique = !italique;
        i += n;
        continue;
      }
    }
    tampon.write(c);
    i++;
  }
  emettre();
}

/// Regroupe les segments de texte voisins de même style.
List<Map<String, dynamic>> _fusionner(List<Map<String, dynamic>> ops) {
  final sortie = <Map<String, dynamic>>[];
  for (final op in ops) {
    if (sortie.isNotEmpty) {
      final dernier = sortie.last;
      if (dernier['insert'] is String &&
          op['insert'] is String &&
          !(dernier['insert'] as String).endsWith('\n') &&
          (op['insert'] as String) != '\n' &&
          _memesAttributs(dernier['attributes'], op['attributes'])) {
        dernier['insert'] =
            (dernier['insert'] as String) + (op['insert'] as String);
        continue;
      }
    }
    sortie.add(Map<String, dynamic>.from(op));
  }
  return sortie;
}

bool _memesAttributs(dynamic a, dynamic b) =>
    jsonEncode(a ?? const {}) == jsonEncode(b ?? const {});

// ------------------------------------------------------------ Delta → Markdown

/// Convertit les opérations Delta de l'éditeur en Markdown.
String deltaVersMarkdown(List<dynamic> ops) {
  final blocs = <String>[];
  final ligne = StringBuffer();
  String? embedEnCours;

  for (final op in ops) {
    final insert = (op as Map)['insert'];
    final attributs = (op['attributes'] as Map?) ?? const {};
    if (insert is Map) {
      final type = insert.keys.first as String;
      final donnees = insert.values.first;
      if (type == typeNote) {
        // Note : dans la ligne, avec la mise en forme du texte qui l'entoure.
        ligne.write(noteVersMarkdown('$donnees'));
        continue;
      }
      if (type == typeImageFiche) {
        embedEnCours = ImageFiche.depuisJson(donnees as String).versMarkdown();
      } else if (type == typeSeparateur) {
        embedEnCours = '---';
      }
      continue;
    }
    final texte = insert as String;
    final morceaux = texte.split('\n');
    for (var k = 0; k < morceaux.length; k++) {
      if (morceaux[k].isNotEmpty) {
        ligne.write(_enLigneVersMarkdown(morceaux[k], attributs));
      }
      if (k < morceaux.length - 1) {
        // Fin de ligne : les attributs de bloc sont portés par le « \n ».
        final contenu = ligne.toString().trim();
        final finEmbed = embedEnCours != null;
        if (embedEnCours != null) {
          blocs.add(embedEnCours);
          embedEnCours = null;
        }
        if (contenu.isNotEmpty) {
          final niveau = attributs['header'];
          final liste = attributs['list'];
          final align = attributs['align'];
          final suffixe = align is String && align != 'left' ? ' {align=$align}' : '';
          if (niveau is int) {
            blocs.add('${'#' * niveau} $contenu$suffixe');
          } else if (attributs['blockquote'] == true) {
            blocs.add('> $contenu$suffixe');
          } else if (liste == 'bullet') {
            blocs.add('- $contenu$suffixe');
          } else if (liste == 'ordered') {
            final precedent = blocs.isEmpty ? null : _motifNumero.firstMatch(blocs.last);
            final n = precedent == null ? 1 : int.parse(blocs.last.split('.').first) + 1;
            blocs.add('$n. $contenu$suffixe');
          } else if (contenu == '⁂' || contenu == r'\⁂') {
            // Un « ⁂ » tapé seul sur sa ligne est un séparateur de scène.
            blocs.add('⁂');
          } else {
            blocs.add('${_protegerDebut(contenu)}$suffixe');
          }
        } else if (!finEmbed && attributs['header'] == null && attributs['list'] == null) {
          // Ligne laissée vide exprès (après un exergue, avant une chute…).
          blocs.add(ligneVide);
        }
        ligne.clear();
      }
    }
  }
  if (embedEnCours != null) blocs.add(embedEnCours);
  final reste = ligne.toString().trim();
  if (reste.isNotEmpty) blocs.add(_protegerDebut(reste));
  // Les lignes vides au début et à la fin du texte ne servent à rien.
  while (blocs.isNotEmpty && blocs.first == ligneVide) {
    blocs.removeAt(0);
  }
  while (blocs.isNotEmpty && blocs.last == ligneVide) {
    blocs.removeLast();
  }

  // Les citations consécutives restent groupées.
  final sortie = StringBuffer();
  for (var i = 0; i < blocs.length; i++) {
    if (i > 0) {
      final groupe = _genreGroupe(blocs[i]);
      final suivi = groupe != null && groupe == _genreGroupe(blocs[i - 1]);
      sortie.write(suivi ? '\n' : '\n\n');
    }
    sortie.write(blocs[i]);
  }
  return blocs.isEmpty ? '' : '$sortie\n';
}

/// Les citations et les éléments d'une même liste restent groupés (une seule fin de ligne).
String? _genreGroupe(String bloc) {
  if (bloc.startsWith('> ')) return 'citation';
  if (bloc.startsWith('- ')) return 'puce';
  if (_motifNumero.hasMatch(bloc)) return 'numero';
  return null;
}

String _enLigneVersMarkdown(String texte, Map attributs) {
  var t = texte
      .replaceAllMapped(RegExp(r'([\\*_])'), (m) => '\\${m[1]}')
      .replaceAll('~~', r'\~\~')
      .replaceAll('==', r'\=\=')
      .replaceAllMapped(RegExp(r'<(/?u>)'), (m) => '\\<${m[1]}')
      .replaceAll('^[', r'\^[');
  final gras = attributs['bold'] == true;
  final italique = attributs['italic'] == true;
  final souligne = attributs['underline'] == true;
  final barre = attributs['strike'] == true;
  final surligne = attributs['background'] != null;
  if (!gras && !italique && !souligne && !barre && !surligne) return t;
  // Les espaces restent hors des marques (« **mot** » et non « **mot ** »).
  final debut = RegExp(r'^\s*').stringMatch(t)!;
  final fin = RegExp(r'\s*$').stringMatch(t)!;
  t = t.trim();
  if (t.isEmpty) return texte;
  if (gras || italique) {
    final marque = gras && italique ? '***' : (gras ? '**' : '*');
    t = '$marque$t$marque';
  }
  if (barre) t = '~~$t~~';
  if (surligne) t = '==$t==';
  if (souligne) t = '<u>$t</u>';
  return '$debut$t$fin';
}

String _protegerDebut(String ligne) {
  if (ligne.startsWith('#') || ligne.startsWith('>')) return '\\$ligne';
  if (ligne == ligneVide) return '\\$ligne';
  if (_motifSeparateur.hasMatch(ligne)) return '\\$ligne';
  if (_motifPuce.hasMatch(ligne)) return '\\$ligne';
  final numero = RegExp(r'^(\d+)\. ').firstMatch(ligne);
  if (numero != null) return '${numero[1]}\\${ligne.substring(numero[1]!.length)}';
  return ligne;
}

/// Nombre de mots, comme un traitement de texte (« l'arrivée » = 1 mot).
/// Les marques (puces, numéros, alignement, balises) ne comptent pas.
int compterMots(String markdown) => markdown
    .split('\n')
    .where((l) => !_motifImageFiche.hasMatch(l.trim()))
    .map((l) => l
        .trim()
        .replaceFirst(_motifAlignement, '')
        .replaceFirst(RegExp(r'^(?:[-+]|\d+\.) '), '')
        .replaceAll(RegExp(r'</?u>'), ''))
    .join('\n')
    .split(RegExp(r'\s+'))
    .where((m) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(m))
    .length;
