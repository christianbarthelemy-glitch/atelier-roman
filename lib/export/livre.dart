// Le livre entier, prêt à exporter : chapitres, puis blocs (paragraphes,
// intertitres, séparateurs, images), indépendamment du format de sortie.
import 'dart:io';
import 'dart:typed_data';

import '../markdown.dart';

/// Un morceau de texte et son style.
class Segment {
  const Segment(this.texte,
      {this.gras = false, this.italique = false, this.souligne = false, this.barre = false, this.surligne = false, this.note});
  final String texte;

  /// Appel de note : [texte] est vide, [note] est le texte de la note.
  final String? note;
  final bool gras;
  final bool italique;
  final bool souligne;
  final bool barre;
  final bool surligne;
}

enum NatureBloc { paragraphe, intertitre, citation, puce, numero, separateur, image }

/// Un bloc du livre.
class BlocLivre {
  BlocLivre(this.nature, {this.segments = const [], this.align, this.niveau = 0, this.image, this.legende = ''});
  final NatureBloc nature;
  final List<Segment> segments;

  /// null (alignement par défaut du livre), 'center', 'right' ou 'justify'.
  final String? align;

  /// Niveau d'intertitre (1 à 3).
  final int niveau;

  /// Image : chemin relatif au roman (medias/…).
  final String? image;
  final String legende;

  String get texte => segments.map((s) => s.texte).join();
}

class ChapitreLivre {
  ChapitreLivre(this.numero, this.titre, this.blocs, {this.parties = const []});
  final int numero;
  final String titre;
  final List<BlocLivre> blocs;

  /// Titres des regroupements (Tome I, Partie II…) qui commencent avec ce
  /// chapitre, du plus large au plus étroit.
  final List<String> parties;
}

class Livre {
  Livre({required this.titre, this.auteur = '', required this.chapitres, this.racine = ''});
  final String titre;
  final String auteur;
  final List<ChapitreLivre> chapitres;

  /// Dossier du roman, pour retrouver les images.
  final String racine;

  /// Contenu d'une image du roman, ou null si elle est introuvable.
  Uint8List? lireImage(String chemin) {
    if (racine.isEmpty) return null;
    final f = File('$racine/$chemin');
    return f.existsSync() ? f.readAsBytesSync() : null;
  }

  Iterable<BlocLivre> get tousLesBlocs => chapitres.expand((c) => c.blocs);
}

/// Transforme le Markdown d'une scène en blocs.
List<BlocLivre> blocsDeScene(String markdown) {
  final blocs = <BlocLivre>[];
  var courant = <Segment>[];
  var finEmbed = false; // le « \n » qui suit une image ou un séparateur
  for (final op in markdownVersDelta(markdown)) {
    final insert = op['insert'];
    final attrs = (op['attributes'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    if (insert is Map) {
      if (insert.containsKey(typeNote)) {
        courant.add(Segment('', note: '${insert[typeNote]}'));
        continue;
      }
      if (insert.containsKey(typeSeparateur)) blocs.add(BlocLivre(NatureBloc.separateur));
      if (insert.containsKey(typeImageFiche)) {
        final img = ImageFiche.depuisJson(insert[typeImageFiche] as String);
        blocs.add(BlocLivre(NatureBloc.image, image: img.src, legende: img.alt));
      }
      finEmbed = true;
      continue;
    }
    final morceaux = '$insert'.split('\n');
    for (var i = 0; i < morceaux.length; i++) {
      if (morceaux[i].isNotEmpty) {
        courant.add(Segment(
          morceaux[i],
          gras: attrs['bold'] == true,
          italique: attrs['italic'] == true,
          souligne: attrs['underline'] == true,
          barre: attrs['strike'] == true,
          surligne: attrs['background'] != null,
        ));
      }
      if (i < morceaux.length - 1) {
        // Fin de paragraphe : les attributs du bloc sont portés par ce « \n ».
        final header = (attrs['header'] as int?) ?? 0;
        if (finEmbed) {
          finEmbed = false;
        } else if (courant.isEmpty && header == 0 && attrs['list'] == null) {
          // Ligne laissée vide exprès : un paragraphe d'une espace insécable.
          blocs.add(BlocLivre(NatureBloc.paragraphe, segments: const [Segment('\u00a0')]));
        } else if (courant.any((s) => s.texte.trim().isNotEmpty || s.note != null)) {
          final liste = attrs['list'] as String?;
          blocs.add(BlocLivre(
            header > 0
                ? NatureBloc.intertitre
                : attrs['blockquote'] == true
                    ? NatureBloc.citation
                    : liste == 'bullet'
                        ? NatureBloc.puce
                        : liste == 'ordered'
                            ? NatureBloc.numero
                            : NatureBloc.paragraphe,
            segments: courant,
            align: attrs['align'] as String?,
            niveau: header,
          ));
        }
        courant = [];
      }
    }
  }
  // Une ligne vide au début ou à la fin d'une scène ne sert à rien.
  bool vide(BlocLivre b) => b.nature == NatureBloc.paragraphe && b.texte == '\u00a0';
  while (blocs.isNotEmpty && vide(blocs.first)) {
    blocs.removeAt(0);
  }
  while (blocs.isNotEmpty && vide(blocs.last)) {
    blocs.removeLast();
  }
  return blocs;
}

/// Assemble un chapitre à partir du Markdown de ses scènes : un séparateur
/// (⁂) est placé entre deux scènes, sauf si la scène suivante en commence un.
ChapitreLivre chapitreDepuisScenes(int numero, String titre, List<String> scenes, {List<String> parties = const []}) {
  final blocs = <BlocLivre>[];
  for (final md in scenes) {
    final b = blocsDeScene(md);
    if (b.isEmpty) continue;
    if (blocs.isNotEmpty && b.first.nature != NatureBloc.separateur && blocs.last.nature != NatureBloc.separateur) {
      blocs.add(BlocLivre(NatureBloc.separateur));
    }
    blocs.addAll(b);
  }
  return ChapitreLivre(numero, titre, blocs, parties: parties);
}

/// Largeur et hauteur d'une image PNG, JPEG ou GIF (null si inconnue).
(int, int)? tailleImage(Uint8List o) {
  if (o.length > 24 && o[0] == 0x89 && o[1] == 0x50) {
    final d = ByteData.sublistView(o);
    return (d.getUint32(16), d.getUint32(20));
  }
  if (o.length > 10 && o[0] == 0x47 && o[1] == 0x49) {
    return (o[6] | o[7] << 8, o[8] | o[9] << 8);
  }
  if (o.length > 4 && o[0] == 0xFF && o[1] == 0xD8) {
    var i = 2;
    while (i + 9 < o.length) {
      if (o[i] != 0xFF) {
        i++;
        continue;
      }
      final m = o[i + 1];
      final long = o[i + 2] << 8 | o[i + 3];
      if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
        return (o[i + 7] << 8 | o[i + 8], o[i + 5] << 8 | o[i + 6]);
      }
      i += 2 + long;
    }
  }
  return null;
}

/// Type MIME d'une image d'après son nom.
String typeImage(String chemin) {
  final ext = chemin.split('.').last.toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    _ => 'image/png',
  };
}

/// Nombre de signes (espaces comprises) du texte du livre, titres de chapitre compris.
int signesDuLivre(Livre livre) {
  var n = 0;
  for (final c in livre.chapitres) {
    n += c.titre.length;
    for (final b in c.blocs) {
      if (b.nature == NatureBloc.image || b.nature == NatureBloc.separateur) continue;
      n += b.texte.replaceAll(RegExp(r'\s+'), ' ').trim().length;
    }
  }
  return n;
}

/// Lignes de la page de garde d'un manuscrit pour éditeur : coordonnées, signes, feuillets de 1 500 signes.
List<String> gardeEditeur(Livre livre, String contact) {
  final signes = signesDuLivre(livre);
  final feuillets = (signes / 1500).ceil();
  String nombre(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');
  return [
    for (final l in contact.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
    '',
    '${nombre(signes)} signes, espaces comprises',
    'soit environ ${nombre(feuillets)} feuillets de 1\u00a0500 signes',
  ];
}
