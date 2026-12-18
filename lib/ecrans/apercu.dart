// Aperçu du livre : le manuscrit mis en pages au format choisi (poche, roman, A5…),
// avec la police, la taille, l'interligne, l'alignement et l'alinéa des réglages
// « Format et typographie ». Les pages sont à l'échelle réelle (zoom 100 %).
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../markdown.dart';
import '../polices.dart';
import '../reglages.dart';
import '../recit.dart';
import '../src/rust/api/projet.dart';
import 'export.dart' show groupesQuiCommencent;

const _pxParCm = 96 / 2.54;
const _pxParPoint = 96 / 72;

/// Un paragraphe à imprimer : segments stylés et nature du bloc.
class _Bloc {
  _Bloc(this.segments, {this.align, this.niveauTitre = 0, this.separateur = false, this.titreChapitre = false, this.liste});

  /// Longueur de l'initiale agrandie (lettrine), 0 sans lettrine.
  int lettrine = 0;
  final List<(String, Map<String, dynamic>)> segments;
  final String? align;
  final int niveauTitre;
  final bool separateur;
  final bool titreChapitre;
  final String? liste;

  String get texte => segments.map((s) => s.$1).join();
}

/// Morceau d'un bloc posé sur une page : caractères [debut, fin[ du bloc.
class _Morceau {
  _Morceau(this.bloc, this.debut, this.fin, this.espaceAvant);
  final _Bloc bloc;
  final int debut;
  final int fin;
  final double espaceAvant;
}

class _Page {
  final morceaux = <_Morceau>[];
  double hauteur = 0;
}

/// Transforme une scène (Markdown) en blocs à imprimer.
List<_Bloc> _blocsDeScene(String markdown) {
  final blocs = <_Bloc>[];
  var courant = <(String, Map<String, dynamic>)>[];
  var finEmbed = false; // le « \n » qui suit une image ou un séparateur
  for (final op in markdownVersDelta(markdown)) {
    final insert = op['insert'];
    final attrs = (op['attributes'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    if (insert is Map) {
      if (insert.containsKey(typeNote)) continue; // les notes ne sont pas reprises dans l'aperçu
      if (insert.containsKey(typeSeparateur)) blocs.add(_Bloc([('⁂', const {})], separateur: true));
      finEmbed = true;
      continue; // les images ne sont pas reprises dans l'aperçu
    }
    final morceaux = '$insert'.split('\n');
    for (var i = 0; i < morceaux.length; i++) {
      if (morceaux[i].isNotEmpty) courant.add((morceaux[i], attrs));
      if (i < morceaux.length - 1) {
        // Fin de paragraphe : les attributs du bloc sont portés par ce « \n ».
        if (finEmbed) {
          finEmbed = false;
        } else if (courant.isEmpty && attrs['header'] == null && attrs['list'] == null) {
          blocs.add(_Bloc([('\u00a0', const {})])); // ligne laissée vide exprès
        } else if (courant.any((s) => s.$1.trim().isNotEmpty)) {
          blocs.add(_Bloc(
            courant,
            align: attrs['align'] as String?,
            niveauTitre: (attrs['header'] as int?) ?? 0,
            liste: attrs['list'] as String?,
          ));
        }
        courant = [];
      }
    }
  }
  bool vide(_Bloc b) => b.texte == '\u00a0';
  while (blocs.isNotEmpty && vide(blocs.first)) {
    blocs.removeAt(0);
  }
  while (blocs.isNotEmpty && vide(blocs.last)) {
    blocs.removeLast();
  }
  return blocs;
}

class EcranApercu extends StatefulWidget {
  const EcranApercu({super.key, required this.projet, this.sceneDepart});
  final ProjetInfo projet;

  /// Scène à montrer en premier.
  final String? sceneDepart;

  static Future<void> ouvrir(BuildContext context, ProjetInfo projet, {String? sceneDepart}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => EcranApercu(projet: projet, sceneDepart: sceneDepart)));

  @override
  State<EcranApercu> createState() => _EcranApercuState();
}

class _EcranApercuState extends State<EcranApercu> {
  /// Blocs du livre, et premier bloc de chaque scène.
  List<_Bloc>? _blocs;
  final Map<String, _Bloc> _debutsScenes = {};
  List<_Page>? _pages;
  String _cleMiseEnPage = '';
  double _zoom = 1;
  final _defilement = ScrollController();
  bool _placeAuDepart = false;

  @override
  void initState() {
    super.initState();
    Reglages.instance.addListener(_reglages);
    _charger();
  }

  @override
  void dispose() {
    Reglages.instance.removeListener(_reglages);
    _defilement.dispose();
    super.dispose();
  }

  /// Réglages qui changent le contenu des pages (titres des chapitres, lettrine) : on relit le livre.
  String _cleContenu = '';
  String get _contenuVoulu => '${Reglages.instance.titresChapitre}|${Reglages.instance.lettrine}';

  void _reglages() {
    if (_contenuVoulu != _cleContenu && _blocs != null) {
      _charger();
    } else {
      setState(() {});
    }
  }

  Future<void> _charger() async {
    final r = Reglages.instance;
    _cleContenu = _contenuVoulu;
    final blocs = <_Bloc>[];
    final vus = <String>{};
    for (final chap in widget.projet.chapitres) {
      for (final titre in groupesQuiCommencent(widget.projet, chap.livre, vus)) {
        blocs.add(_Bloc([(titre.toUpperCase(), const {})], titreChapitre: true));
      }
      final numero = 'Chapitre ${widget.projet.numeroDe(chap)}';
      final titre = chap.titre.trim().isEmpty ? null : chap.titre;
      final lignes = chap.horsRecit ? [chap.titre] : switch (r.titresChapitre) {
        'titre' => [titre ?? numero],
        'numero' => [numero],
        _ => [numero, ?titre],
      };
      blocs.add(_Bloc([(lignes.join('\n'), const {})], titreChapitre: true));
      var lettrineAPoser = r.lettrine;
      for (final (j, sc) in chap.scenes.indexed) {
        try {
          final doc = await lireDocument(racine: widget.projet.racine, chemin: sc.chemin);
          final blocsScene = _blocsDeScene(doc.corps);
          if (j > 0 && blocsScene.isNotEmpty && !blocsScene.first.separateur) {
            blocs.add(_Bloc([('⁂', const {})], separateur: true));
          }
          if (blocsScene.isNotEmpty) _debutsScenes[sc.chemin] = blocsScene.first;
          if (lettrineAPoser) {
            for (final b in blocsScene) {
              if (b.texte.replaceAll('\u00a0', '').trim().isEmpty) continue;
              lettrineAPoser = false;
              final m = RegExp(r'^[«“"‘—–\s\u00a0]*[\p{L}\p{N}]', unicode: true).firstMatch(b.segments.first.$1);
              if (m != null && b.niveauTitre == 0 && !b.separateur && b.liste == null && b.align == null) b.lettrine = m.end;
              break;
            }
          }
          blocs.addAll(blocsScene);
        } catch (_) {}
      }
    }
    if (mounted) {
      setState(() {
        _blocs = blocs;
        _pages = null;
      });
    }
  }

  FormatLivre get _format => formatsLivre[Reglages.instance.formatCible] ?? formatsLivre.values.first;

  TextStyle _styleBase() {
    final r = Reglages.instance;
    return TextStyle(
      fontFamily: PolicesInstallees.instance.pourAfficher(r.policeLivre),
      fontSize: r.tailleApercu * _pxParPoint,
      height: r.interligneApercu,
      color: const Color(0xFF1E1B18),
    );
  }

  TextStyle _styleBloc(_Bloc b) {
    final base = _styleBase();
    final t = base.fontSize!;
    if (b.titreChapitre) return base.copyWith(fontSize: t * 1.6, fontWeight: FontWeight.w600, height: 1.3);
    if (b.niveauTitre > 0) {
      return base.copyWith(fontSize: t * [1.4, 1.25, 1.1][(b.niveauTitre - 1).clamp(0, 2)], fontWeight: FontWeight.w600, height: 1.3);
    }
    return base;
  }

  TextAlign _alignement(_Bloc b) {
    if (b.titreChapitre || b.separateur) return TextAlign.center;
    final r = Reglages.instance;
    switch (b.align) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      case 'justify':
        return r.alignementImprime == 'gauche' ? TextAlign.left : TextAlign.justify;
    }
    return r.alignementImprime == 'justifie' && b.niveauTitre == 0 ? TextAlign.justify : TextAlign.left;
  }

  bool _avecAlinea(_Bloc b, int debut) =>
      debut == 0 && b.lettrine == 0 && Reglages.instance.alinea > 0 && !b.titreChapitre && !b.separateur && b.niveauTitre == 0 && b.liste == null && b.align == null;

  /// Texte d'un morceau, avec les styles en ligne (gras, italique, souligné, barré).
  InlineSpan _span(_Bloc b, int debut, int fin) {
    final base = _styleBloc(b);
    final enfants = <InlineSpan>[];
    if (_avecAlinea(b, debut)) enfants.add(WidgetSpan(child: SizedBox(width: Reglages.instance.alinea * _pxParCm)));
    if (b.liste != null && debut == 0) enfants.add(TextSpan(text: b.liste == 'bullet' ? '•  ' : '–  '));
    var pos = 0;
    for (final (texte, a) in b.segments) {
      final s = pos, e = pos + texte.length;
      pos = e;
      var de = s < debut ? debut : s;
      final a2 = e > fin ? fin : e;
      if (de >= a2) continue;
      if (b.lettrine > 0 && s == 0 && de == 0) {
        // Lettrine : initiale agrandie sur la première ligne.
        enfants.add(TextSpan(text: texte.substring(0, b.lettrine), style: TextStyle(fontSize: base.fontSize! * 2.6)));
        de = b.lettrine;
      }
      enfants.add(TextSpan(
        text: texte.substring(de - s, a2 - s),
        style: TextStyle(
          fontWeight: a['bold'] == true ? FontWeight.bold : null,
          fontStyle: a['italic'] == true ? FontStyle.italic : null,
          decoration: TextDecoration.combine([
            if (a['underline'] == true) TextDecoration.underline,
            if (a['strike'] == true) TextDecoration.lineThrough,
          ]),
        ),
      ));
    }
    return TextSpan(style: base, children: enfants);
  }

  TextPainter _mesurer(_Bloc b, int debut, double largeur) {
    final tp = TextPainter(
      text: _span(b, debut, b.texte.length),
      textAlign: _alignement(b),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    );
    if (_avecAlinea(b, debut)) {
      tp.setPlaceholderDimensions([
        PlaceholderDimensions(size: Size(Reglages.instance.alinea * _pxParCm, 1), alignment: PlaceholderAlignment.bottom),
      ]);
    }
    tp.layout(maxWidth: largeur);
    return tp;
  }

  /// Répartit les blocs dans des pages de la taille du format choisi.
  List<_Page> _mettreEnPages(List<_Bloc> blocs, double largeur, double hauteur) {
    final r = Reglages.instance;
    final ligne = r.tailleApercu * _pxParPoint * r.interligneApercu;
    final pages = <_Page>[_Page()];
    for (final b in blocs) {
      var page = pages.last;
      if (b.titreChapitre) {
        if (page.morceaux.isNotEmpty) pages.add(page = _Page());
        page.morceaux.add(_Morceau(b, 0, b.texte.length, hauteur * 0.2));
        final tp = _mesurer(b, 0, largeur);
        page.hauteur = hauteur * 0.2 + tp.height;
        tp.dispose();
        continue;
      }
      // Espace avant : séparateurs et titres aérés ; paragraphes sans alinéa espacés d'une demi-ligne.
      var avant = b.separateur || b.niveauTitre > 0
          ? ligne
          : (r.alinea > 0 ? 0.0 : ligne * 0.5);
      if (page.morceaux.isEmpty) avant = 0;
      if (page.morceaux.isNotEmpty && page.morceaux.last.bloc.titreChapitre) avant = ligne * 2;
      var debut = 0;
      final longueur = b.texte.length;
      while (debut < longueur) {
        final tp = _mesurer(b, debut, largeur);
        final decalage = _avecAlinea(b, debut) ? 1 : 0; // le retrait compte pour un caractère
        if (page.hauteur + avant + tp.height <= hauteur) {
          page.morceaux.add(_Morceau(b, debut, longueur, avant));
          page.hauteur += avant + tp.height;
          tp.dispose();
          break;
        }
        // Le bloc déborde : on garde les lignes qui tiennent, le reste passe à la page suivante.
        final lignes = tp.computeLineMetrics();
        final place = hauteur - page.hauteur - avant;
        var n = 0;
        var h = 0.0;
        while (n < lignes.length && h + lignes[n].height <= place) {
          h += lignes[n].height;
          n++;
        }
        if (n == 0 || b.separateur || b.niveauTitre > 0) {
          tp.dispose();
          if (page.morceaux.isEmpty) {
            // Bloc plus haut qu'une page entière (cas extrême) : on le pose tel quel.
            page.morceaux.add(_Morceau(b, debut, longueur, 0));
            page.hauteur = hauteur;
            break;
          }
          pages.add(page = _Page());
          avant = 0;
          continue;
        }
        final coupure = tp.getPositionForOffset(Offset(0, h + lignes[n].height / 2)).offset - decalage + debut;
        tp.dispose();
        if (coupure <= debut) {
          pages.add(page = _Page());
          avant = 0;
          continue;
        }
        page.morceaux.add(_Morceau(b, debut, coupure, avant));
        page.hauteur = hauteur;
        pages.add(page = _Page());
        avant = 0;
        debut = coupure;
      }
    }
    return pages;
  }

  Widget _rendrePage(_Page p, int numero, double largeur, double hauteur, double marge) {
    return Container(
      width: largeur + 2 * marge,
      height: hauteur + 2 * marge,
      color: Colors.white,
      padding: EdgeInsets.all(marge),
      child: Stack(clipBehavior: Clip.none, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final m in p.morceaux)
            Padding(
              padding: EdgeInsets.only(top: m.espaceAvant),
              child: Text.rich(
                _span(m.bloc, m.debut, m.fin),
                textAlign: m.fin < m.bloc.texte.length && _alignement(m.bloc) == TextAlign.justify
                    ? TextAlign.justify
                    : _alignement(m.bloc),
                textScaler: TextScaler.noScaling,
              ),
            ),
        ]),
        Positioned(
          left: 0,
          right: 0,
          bottom: -marge * 0.6,
          child: Text('$numero',
              textAlign: TextAlign.center,
              textScaler: TextScaler.noScaling,
              style: _styleBase().copyWith(fontSize: _styleBase().fontSize! * 0.8, height: 1)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final f = _format;
    final marge = r.margeEffective * _pxParCm;
    final largeur = f.largeur * _pxParCm - 2 * marge;
    final hauteur = f.hauteur * _pxParCm - 2 * marge;
    final blocs = _blocs;
    if (blocs != null) {
      final cle = [r.formatCible, r.policeLivre, r.margeLivre, r.tailleApercu, r.interligneApercu, r.alignementImprime, r.alinea].join('|');
      if (cle != _cleMiseEnPage || _pages == null) {
        _pages = _mettreEnPages(blocs, largeur, hauteur);
        _cleMiseEnPage = cle;
      }
    }
    final pages = _pages;
    final hPage = (hauteur + 2 * marge) * _zoom;
    final ecart = 24.0;

    // Au premier affichage, on se place sur la page de la scène en cours.
    if (pages != null && !_placeAuDepart && widget.sceneDepart != null) {
      _placeAuDepart = true;
      final premier = _debutsScenes[widget.sceneDepart];
      final i = premier == null ? -1 : pages.indexWhere((p) => p.morceaux.any((m) => identical(m.bloc, premier)));
      if (i > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_defilement.hasClients) _defilement.jumpTo(i * (hPage + ecart));
        });
      }
    }

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(pages == null
                ? 'Aperçu du livre'
                : 'Aperçu : ${pages.length} page${pages.length > 1 ? 's' : ''} · ${f.nom}'),
            actions: [
              IconButton(
                tooltip: 'Réduire',
                icon: const Icon(Icons.zoom_out),
                onPressed: _zoom <= 0.4 ? null : () => setState(() => _zoom = (_zoom - 0.1).clamp(0.4, 2)),
              ),
              Center(child: Text('${(_zoom * 100).round()} %')),
              IconButton(
                tooltip: 'Agrandir',
                icon: const Icon(Icons.zoom_in),
                onPressed: _zoom >= 2 ? null : () => setState(() => _zoom = (_zoom + 0.1).clamp(0.4, 2)),
              ),
              PopupMenuButton<String>(
                tooltip: 'Format du livre',
                icon: const Icon(Icons.aspect_ratio),
                initialValue: r.formatCible,
                itemBuilder: (_) => [for (final e in formatsLivre.entries) PopupMenuItem(value: e.key, child: Text(e.value.nom))],
                onSelected: (v) => r.modifier((r) => r.formatCible = v),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Container(
            color: theme.colorScheme.surfaceContainerHigh,
            child: pages == null
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _defilement,
                    padding: EdgeInsets.symmetric(vertical: ecart / 2),
                    itemExtent: hPage + ecart,
                    itemCount: pages.length,
                    itemBuilder: (context, i) => Center(
                      child: Container(
                        decoration: BoxDecoration(
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        width: (largeur + 2 * marge) * _zoom,
                        height: hPage,
                        child: FittedBox(child: _rendrePage(pages[i], i + 1, largeur, hauteur, marge)),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
