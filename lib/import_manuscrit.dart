// Import d'un ancien manuscrit (Word .docx, LibreOffice .odt, Markdown, texte) dans un
// nouveau roman : découpage automatique en chapitres (sur les titres, ou les lignes
// « Chapitre … ») et en scènes (sur les sous-titres et les séparateurs ⁂, ***, * * *),
// gras, italique, souligné et barré gardés.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'reglages.dart';
import 'src/rust/api/projet.dart';
import 'stockage.dart';

/// Un paragraphe du document importé : un titre (niveau 1, 2…), un séparateur de
/// scènes, ou du texte (en Markdown).
class Paragraphe {
  Paragraphe(this.texte, {this.titre = 0, this.separateur = false});
  final String texte;
  final int titre;
  final bool separateur;
}

class SceneImportee {
  SceneImportee(this.titre);
  String titre;
  final paragraphes = <String>[];
  String get corps => paragraphes.join('\n\n').trim();
}

class ChapitreImporte {
  ChapitreImporte(this.titre);
  String titre;
  final scenes = <SceneImportee>[];
}

class ManuscritImporte {
  ManuscritImporte(this.titre, this.chapitres);
  final String titre;
  final List<ChapitreImporte> chapitres;
  bool get avecScenes => chapitres.any((c) => c.scenes.length > 1);
  int get nombreScenes => chapitres.fold(0, (n, c) => n + c.scenes.length);
}

final _separateur = RegExp(r'^\s*(⁂|\*\s*\*\s*\*[\s*]*|#|~+|-{3,}|_{3,}|§|❦|\*)\s*$');
final _ligneChapitre = RegExp(r'^\s*(chapitre|chap\.|prologue|épilogue|epilogue|partie)\b.{0,70}$', caseSensitive: false);

String _echapper(String t) => t.replaceAllMapped(RegExp(r'([*_~=\\])'), (m) => '\\${m[1]}');

/// Entoure un morceau de texte de sa mise en forme Markdown (les espaces restent dehors).
String _forme(String t, {bool gras = false, bool italique = false, bool souligne = false, bool barre = false}) {
  if (t.trim().isEmpty) return t;
  final debut = RegExp(r'^\s*').firstMatch(t)![0]!;
  final fin = RegExp(r'\s*$').firstMatch(t)![0]!;
  var c = _echapper(t.trim());
  if (barre) c = '~~$c~~';
  if (souligne) c = '<u>$c</u>';
  if (italique) c = '*$c*';
  if (gras) c = '**$c**';
  return '$debut$c$fin';
}

// ------------------------------------------------------------------ Word (.docx)

bool _actif(XmlElement? rPr, String nom) {
  final e = rPr?.getElement('w:$nom');
  if (e == null) return false;
  final v = e.getAttribute('w:val') ?? e.getAttribute('val');
  return v == null || !(v == '0' || v == 'false' || v == 'none');
}

List<Paragraphe> lireDocx(List<int> octets) {
  final zip = ZipDecoder().decodeBytes(octets);
  String? lire(String nom) {
    final f = zip.findFile(nom);
    return f == null ? null : utf8.decode(f.content, allowMalformed: true);
  }

  // Niveau de titre de chaque style (par son nom « heading 1 », « Titre 1 », « Title »).
  final niveaux = <String, int>{};
  final styles = lire('word/styles.xml');
  if (styles != null) {
    for (final s in XmlDocument.parse(styles).findAllElements('w:style')) {
      final id = s.getAttribute('w:styleId') ?? '';
      final nom = (s.getElement('w:name')?.getAttribute('w:val') ?? id).toLowerCase();
      final niveau = s.getElement('w:pPr')?.getElement('w:outlineLvl')?.getAttribute('w:val');
      final m = RegExp(r'(heading|titre|überschrift|titolo|título)\s*(\d)').firstMatch(nom);
      if (m != null) {
        niveaux[id] = int.parse(m[2]!);
      } else if (nom == 'title' || nom == 'titre') {
        niveaux[id] = 1;
      } else if (niveau != null) {
        niveaux[id] = (int.tryParse(niveau) ?? 8) + 1;
      }
    }
  }
  final doc = XmlDocument.parse(lire('word/document.xml') ?? '<w:document/>');
  final sortie = <Paragraphe>[];
  for (final p in doc.findAllElements('w:p')) {
    final style = p.getElement('w:pPr')?.getElement('w:pStyle')?.getAttribute('w:val') ?? '';
    final b = StringBuffer();
    for (final r in p.findAllElements('w:r')) {
      final rPr = r.getElement('w:rPr');
      final t = StringBuffer();
      for (final e in r.childElements) {
        switch (e.name.local) {
          case 't':
            t.write(e.innerText);
          case 'tab':
            t.write(' ');
          case 'br':
          case 'cr':
            t.write('\n');
        }
      }
      b.write(_forme(t.toString(),
          gras: _actif(rPr, 'b'), italique: _actif(rPr, 'i'), souligne: _actif(rPr, 'u'), barre: _actif(rPr, 'strike')));
    }
    final texte = b.toString().replaceAll('\n', '  \n');
    final niveau = niveaux[style] ?? 0;
    sortie.add(Paragraphe(niveau > 0 ? texte.replaceAll(RegExp(r'[*_~]|<\/?u>|\\'), '').trim() : texte, titre: niveau));
  }
  return sortie;
}

// ------------------------------------------------------------------ LibreOffice (.odt)

List<Paragraphe> lireOdt(List<int> octets) {
  final zip = ZipDecoder().decodeBytes(octets);
  final contenu = zip.findFile('content.xml');
  if (contenu == null) return [];
  final doc = XmlDocument.parse(utf8.decode(contenu.content, allowMalformed: true));
  // Styles automatiques : gras, italique, souligné, barré.
  final formes = <String, ({bool g, bool i, bool u, bool b})>{};
  for (final s in doc.findAllElements('style:style')) {
    final tp = s.getElement('style:text-properties');
    if (tp == null) continue;
    final souligne = tp.getAttribute('style:text-underline-style');
    final barre = tp.getAttribute('style:text-line-through-style');
    formes[s.getAttribute('style:name') ?? ''] = (
      g: tp.getAttribute('fo:font-weight') == 'bold',
      i: tp.getAttribute('fo:font-style') == 'italic',
      u: souligne != null && souligne != 'none',
      b: barre != null && barre != 'none',
    );
  }
  String texteDe(XmlNode n, ({bool g, bool i, bool u, bool b}) f) {
    final b = StringBuffer();
    for (final c in n.children) {
      if (c is XmlText) {
        b.write(_forme(c.value, gras: f.g, italique: f.i, souligne: f.u, barre: f.b));
      } else if (c is XmlElement) {
        switch (c.name.qualified) {
          case 'text:s':
            b.write(' ' * (int.tryParse(c.getAttribute('text:c') ?? '1') ?? 1));
          case 'text:tab':
            b.write(' ');
          case 'text:line-break':
            b.write('  \n');
          case 'text:note':
            break; // notes de bas de page : non reprises
          case 'text:span':
            final s = formes[c.getAttribute('text:style-name') ?? ''];
            b.write(texteDe(c, s == null ? f : (g: f.g || s.g, i: f.i || s.i, u: f.u || s.u, b: f.b || s.b)));
          default:
            b.write(texteDe(c, f));
        }
      }
    }
    return b.toString();
  }

  final sortie = <Paragraphe>[];
  final corps = doc.findAllElements('office:text').firstOrNull;
  if (corps == null) return [];
  for (final e in corps.descendants.whereType<XmlElement>()) {
    if (e.name.qualified == 'text:h') {
      final niveau = int.tryParse(e.getAttribute('text:outline-level') ?? '1') ?? 1;
      sortie.add(Paragraphe(e.innerText.trim(), titre: niveau));
    } else if (e.name.qualified == 'text:p' && e.ancestors.whereType<XmlElement>().every((a) => a.name.qualified != 'text:note')) {
      final s = formes[e.getAttribute('text:style-name') ?? ''];
      sortie.add(Paragraphe(texteDe(e, s ?? (g: false, i: false, u: false, b: false))));
    }
  }
  return sortie;
}

// ------------------------------------------------------------------ Markdown et texte

List<Paragraphe> lireTexte(String texte, {required bool markdown}) {
  final sortie = <Paragraphe>[];
  final lignes = texte.replaceAll('\r\n', '\n').split('\n');
  final courant = <String>[];
  void fermer() {
    if (courant.isNotEmpty) sortie.add(Paragraphe(courant.join(markdown ? '\n' : ' ').trim()));
    courant.clear();
  }

  for (final l in lignes) {
    final titre = markdown ? RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(l) : null;
    if (titre != null) {
      fermer();
      sortie.add(Paragraphe(titre[2]!.trim(), titre: titre[1]!.length));
    } else if (l.trim().isEmpty) {
      fermer();
    } else if (!markdown) {
      // Texte brut : une ligne = un paragraphe.
      fermer();
      courant.add(_echapper(l.trim()));
      fermer();
    } else {
      courant.add(l);
    }
  }
  fermer();
  return sortie;
}

// ------------------------------------------------------------------ découpage

/// Découpe les paragraphes en chapitres et scènes.
/// « Chapitre 3 – La tempête » → « La tempête » : Graphiarium numérote lui-même les chapitres.
/// Un titre fait du seul numéro (« Chapitre 3 ») est gardé tel quel.
String sansNumeroDeChapitre(String titre) {
  final m = RegExp(r'^\s*(chapitre|chap\.)\s+([0-9]+|[IVXLCDM]+|[\p{L}-]+)\s*[–—:.\-]\s*(.+)$', caseSensitive: false, unicode: true)
      .firstMatch(titre);
  return m == null ? titre : m.group(3)!.trim();
}

ManuscritImporte decouper(List<Paragraphe> paragraphes, String titreParDefaut) {
  var ps = paragraphes.where((p) => p.texte.trim().isNotEmpty).toList();
  // Séparateurs écrits comme du texte (⁂, ***, * * *).
  ps = [
    for (final p in ps)
      p.titre == 0 && _separateur.hasMatch(p.texte.replaceAll(r'\', '')) ? Paragraphe('', separateur: true) : p,
  ];
  var titreRoman = titreParDefaut;
  // Niveau des chapitres : le plus haut niveau de titre présent au moins deux fois.
  final compte = <int, int>{};
  for (final p in ps.where((p) => p.titre > 0)) {
    compte[p.titre] = (compte[p.titre] ?? 0) + 1;
  }
  final niveaux = compte.keys.toList()..sort();
  int? niveauChapitre = niveaux.where((n) => compte[n]! >= 2).firstOrNull;
  if (niveauChapitre != null) {
    // Un titre unique au-dessus des chapitres : le titre du livre.
    final dessus = ps.where((p) => p.titre > 0 && p.titre < niveauChapitre!).toList();
    if (dessus.length == 1) titreRoman = dessus.first.texte;
  } else {
    // Pas de styles de titre : les lignes courtes « Chapitre … », « Prologue »…
    final lignes = ps.where((p) => p.titre == 0 && _ligneChapitre.hasMatch(p.texte.replaceAll(RegExp(r'[*_\\]'), ''))).length;
    if (lignes >= 1) {
      ps = [
        for (final p in ps)
          p.titre == 0 && _ligneChapitre.hasMatch(p.texte.replaceAll(RegExp(r'[*_\\]'), ''))
              ? Paragraphe(p.texte.replaceAll(RegExp(r'[*_\\]'), '').trim(), titre: 1)
              : p,
      ];
      niveauChapitre = 1;
    }
  }
  final chapitres = <ChapitreImporte>[];
  ChapitreImporte chapitre() {
    if (chapitres.isEmpty) chapitres.add(ChapitreImporte(niveauChapitre == null ? titreRoman : 'Début'));
    return chapitres.last;
  }

  SceneImportee scene({bool nouvelle = false, String? titre}) {
    final c = chapitre();
    if (nouvelle || c.scenes.isEmpty) {
      // Une scène encore vide reçoit simplement le titre.
      if (c.scenes.isNotEmpty && c.scenes.last.paragraphes.isEmpty) {
        if (titre != null) c.scenes.last.titre = titre;
        return c.scenes.last;
      }
      c.scenes.add(SceneImportee(titre ?? 'Scène ${c.scenes.length + 1}'));
    }
    return c.scenes.last;
  }

  for (final p in ps) {
    if (niveauChapitre != null && p.titre > 0 && p.titre <= niveauChapitre) {
      if (p.titre < niveauChapitre) continue; // titre du livre ou d'une partie
      chapitres.add(ChapitreImporte(sansNumeroDeChapitre(p.texte)));
    } else if (p.titre > 0) {
      scene(nouvelle: true, titre: p.texte);
    } else if (p.separateur) {
      scene(nouvelle: true);
    } else {
      scene().paragraphes.add(p.texte);
    }
  }
  // Un chapitre sans texte garde une scène vide.
  for (final c in chapitres) {
    c.scenes.removeWhere((s) => s.paragraphes.isEmpty && c.scenes.length > 1);
    if (c.scenes.isEmpty) c.scenes.add(SceneImportee('Scène 1'));
    // Une seule scène : elle prend le titre du chapitre.
    if (c.scenes.length == 1 && RegExp(r'^Scène \d+$').hasMatch(c.scenes.first.titre)) c.scenes.first.titre = c.titre;
  }
  chapitres.removeWhere((c) => c.titre == 'Début' && c.scenes.every((s) => s.paragraphes.isEmpty));
  return ManuscritImporte(titreRoman, chapitres);
}

/// Lit un fichier de manuscrit selon son extension.
Future<ManuscritImporte> lireManuscrit(String chemin) async {
  final f = File(chemin);
  final nom = f.uri.pathSegments.last;
  final titre = nom.replaceAll(RegExp(r'\.[^.]+$'), '');
  final ext = nom.split('.').last.toLowerCase();
  final paragraphes = switch (ext) {
    'docx' => lireDocx(await f.readAsBytes()),
    'odt' => lireOdt(await f.readAsBytes()),
    'md' || 'markdown' => lireTexte(await f.readAsString(), markdown: true),
    _ => lireTexte(await f.readAsString(), markdown: false),
  };
  return decouper(paragraphes, titre);
}

/// Crée un nouveau roman dans [racine] avec le manuscrit importé.
Future<ProjetInfo> creerRomanImporte(String racine, ManuscritImporte m, {required String titre}) async {
  final modeles = await dossierModelesAppli();
  await creerProjet(dossier: racine, titre: titre, modelesAppli: modeles);
  await copierModelesDansRoman(modeles, racine);
  final niveaux = structureDe(const [], scenes: m.avecScenes);
  await definirNiveaux(racine: racine, propres: niveaux, avant: const [], apres: const []);
  var p = await ouvrirRoman(racine);
  // Le roman neuf a un premier chapitre et une première scène : ils reçoivent le début.
  final premier = p.chapitres.first;
  for (final (i, c) in m.chapitres.indexed) {
    final chemin = i == 0
        ? await renommerElement(racine: racine, element: premier.chemin, titre: c.titre)
        : await creerChapitreDans(racine: racine, parent: '', titre: c.titre);
    p = await ouvrirRoman(racine);
    final existantes = p.chapitres.firstWhere((x) => x.chemin == chemin).scenes;
    for (final (j, s) in c.scenes.indexed) {
      String scene;
      if (j == 0 && existantes.isNotEmpty) {
        scene = await renommerElement(racine: racine, element: existantes.first.chemin, titre: s.titre);
      } else {
        scene = await creerScene(racine: racine, chapitre: chemin, titre: s.titre);
      }
      final doc = await lireDocument(racine: racine, chemin: scene);
      await ecrireDocument(racine: racine, chemin: scene, metaJson: doc.metaJson, corps: s.corps);
    }
  }
  return ouvrirRoman(racine);
}
