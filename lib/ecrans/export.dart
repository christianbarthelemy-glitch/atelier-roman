// Fenêtre « Exporter le livre » : PDF, Word, LibreOffice, ePub ou Markdown.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../export/formats.dart';
import '../export/livre.dart';
import '../polices.dart';
import 'reglages.dart' show AvertissementPolice;
import '../reglages.dart';
import '../recit.dart';
import '../src/rust/api/projet.dart';
import '../stockage.dart';

class FormatExport {
  const FormatExport(this.extension, this.nom, this.description, this.icone);
  final String extension;
  final String nom;
  final String description;
  final IconData icone;
}

const formatsExport = <String, FormatExport>{
  'pdf': FormatExport('pdf', 'PDF', 'Mis en pages au format du livre, prêt à imprimer ou à envoyer. Conforme PDF/A-2b, '
      'qualité standard (impression), polices incorporées, images en pleine résolution.', Icons.picture_as_pdf_outlined),
  'docx': FormatExport('docx', 'Word (DOCX)', 'Pour Microsoft Word, Google Docs, ou un éditeur qui demande un .docx.', Icons.description_outlined),
  'odt': FormatExport('odt', 'LibreOffice (ODT)', 'Le format libre de LibreOffice Writer.', Icons.article_outlined),
  'epub': FormatExport('epub', 'ePub', 'Livre numérique pour liseuse (Kobo, Calibre, Apple Livres…).', Icons.menu_book_outlined),
  'md': FormatExport('md', 'Markdown', 'Texte brut avec mise en forme légère, les images dans un dossier à côté.', Icons.code),
};

/// Titres des regroupements (Tome, Partie, Livre…) qui commencent avec un
/// chapitre rangé dans `groupe`, du plus large au plus étroit. `vus` retient
/// les regroupements déjà ouverts.
List<String> groupesQuiCommencent(ProjetInfo projet, String? groupe, Set<String> vus) {
  final chaine = <LivreInfo>[];
  var g = groupe;
  while (g != null) {
    final l = projet.livres.where((l) => l.chemin == g).firstOrNull;
    if (l == null) break;
    chaine.insert(0, l);
    g = l.parent;
  }
  return [for (final l in chaine) if (vus.add(l.chemin)) l.titre];
}

/// Rassemble le livre entier à partir des fichiers du roman.
Future<Livre> chargerLivre(ProjetInfo projet, {String auteur = ''}) async {
  final chapitres = <ChapitreLivre>[];
  final vus = <String>{};
  for (final chap in projet.chapitres) {
    final scenes = <String>[];
    for (final sc in chap.scenes) {
      try {
        scenes.add((await lireDocument(racine: projet.racine, chemin: sc.chemin)).corps);
      } catch (_) {}
    }
    chapitres.add(chapitreDepuisScenes(projet.numeroDe(chap), chap.titre, scenes, parties: groupesQuiCommencent(projet, chap.livre, vus)));
  }
  return Livre(titre: projet.titre, auteur: auteur, chapitres: chapitres, racine: projet.racine);
}

MiseEnPage miseEnPageDesReglages() {
  final r = Reglages.instance;
  final f = formatsLivre[r.formatCible] ?? formatsLivre.values.first;
  return MiseEnPage(
    largeurCm: f.largeur,
    hauteurCm: f.hauteur,
    margeCm: r.margeEffective,
    taillePt: r.tailleApercu,
    interligne: r.interligneApercu,
    alignement: r.alignementImprime,
    alineaCm: r.alinea,
    police: switch (r.policeLivre) { 'serif' => 'Liberation Serif', 'sans-serif' => 'Liberation Sans', 'monospace' => 'Liberation Mono', _ => r.policeLivre },
    bellePage: r.exportBellePage,
    sommaire: r.exportSommaire,
    notes: r.exportNotes,
    cesure: r.cesure,
    lettrine: r.lettrine,
    titres: r.titresChapitre,
  );
}

/// Polices pour le PDF : sous Linux, celle des réglages si elle est installée
/// en TrueType ; sinon PT Serif, livrée avec l'application.
Future<PolicesPdf> chargerPolicesPdf(String police) async {
  await PolicesInstallees.instance.charger();
  // Police choisie sur un autre appareil et absente ici : fc-match en proposerait une
  // quelconque ; on prend la police de secours, toujours la même.
  if (PolicesInstallees.instance.installee(police) == false) return policesPdfIntegrees();
  if (Platform.isLinux) {
    try {
      // fc-match propose toujours une police : on vérifie qu'elle a bien le style demandé
      // (une police sans italique installé renverrait la version droite).
      Future<ByteData?> trouver(String motif, {bool italique = false, bool gras = false}) async {
        final r = await Process.run('fc-match', ['-f', '%{file}', motif]);
        final fichier = '${r.stdout}'.trim();
        if (r.exitCode != 0 || !fichier.toLowerCase().endsWith('.ttf')) return null;
        // Style réel du fichier (fc-match annonce le style demandé, même simulé).
        final q = await Process.run('fc-query', ['-f', '%{slant}|%{weight}\n', fichier]);
        final parties = '${q.stdout}'.trim().split('\n').first.split('|');
        if (parties.length < 2) return null;
        final pente = int.tryParse(parties[0].split(' ').first) ?? 0;
        final poids = int.tryParse(parties[1].split(' ').first) ?? 80;
        if (italique != (pente > 0) || gras != (poids >= 180)) return null;
        return ByteData.sublistView(await File(fichier).readAsBytes());
      }

      final p = police;
      final normal = await trouver(p);
      final italique = await trouver('$p:italic', italique: true);
      final gras = await trouver('$p:bold', gras: true);
      final grasItalique = await trouver('$p:bold:italic', italique: true, gras: true);
      if (normal != null && italique != null && gras != null && grasItalique != null) {
        return PolicesPdf(normal: normal, italique: italique, gras: gras, grasItalique: grasItalique, secours: await policesDeSecours());
      }
    } catch (_) {}
  }
  return policesPdfIntegrees();
}

Future<PolicesPdf> policesPdfIntegrees() async => PolicesPdf(
      normal: await rootBundle.load('assets/polices/PT_Serif-Web-Regular.ttf'),
      italique: await rootBundle.load('assets/polices/PT_Serif-Web-Italic.ttf'),
      gras: await rootBundle.load('assets/polices/PT_Serif-Web-Bold.ttf'),
      grasItalique: await rootBundle.load('assets/polices/PT_Serif-Web-BoldItalic.ttf'),
      secours: await policesDeSecours(),
    );

/// Polices pour les caractères que la police du livre n'a pas : lettres « stylées »
/// (𝓐 𝔄 𝔸 𝐀…) et symboles (★ ✓ ♥ →…), Noto (licence SIL OFL).
Future<List<ByteData>> policesDeSecours() async => [
      await rootBundle.load('assets/polices/secours/NotoSansMath-Regular.ttf'),
      await rootBundle.load('assets/polices/secours/NotoSansSymbols2-Regular.ttf'),
    ];

/// Fabrique le fichier (dans un fil séparé : un long roman ne bloque pas l'écran).
Future<Uint8List> fabriquerExport(String format, Livre livre, MiseEnPage mp, PolicesPdf? polices) async {
  switch (format) {
    case 'pdf':
      try {
        return await Isolate.run(() => exporterPdf(livre, mp, polices!));
      } catch (_) {
        // Police du système illisible par le générateur PDF : on reprend avec la police intégrée.
        final integrees = await policesPdfIntegrees();
        return Isolate.run(() => exporterPdf(livre, mp, integrees));
      }
    case 'docx' || 'odt':
      // Numéros de page du sommaire : calculés avec la mise en pages du PDF (Word les recalcule
      // à l'ouverture ; LibreOffice avec « Mettre à jour l'index »).
      List<int>? pages;
      if (mp.sommaire != 'aucun' && polices != null) {
        try {
          pages = await Isolate.run(() => pagesDuSommaire(livre, mp, polices));
        } catch (_) {}
      }
      return format == 'docx'
          ? Isolate.run(() => exporterDocx(livre, mp, pagesSommaire: pages))
          : Isolate.run(() => exporterOdt(livre, mp, pagesSommaire: pages));
    case 'epub':
      return Isolate.run(() => exporterEpub(livre, mp));
    default:
      return Uint8List.fromList(utf8.encode(exporterMarkdown(livre, mp: mp)));
  }
}

class DialogueExport extends StatefulWidget {
  const DialogueExport({super.key, required this.projet, required this.onReglages});
  final ProjetInfo projet;

  /// Ouvre Réglages → Écriture (mise en pages du livre).
  final VoidCallback onReglages;

  static Future<void> ouvrir(BuildContext context, ProjetInfo projet, {required VoidCallback onReglages}) =>
      showDialog(context: context, builder: (_) => DialogueExport(projet: projet, onReglages: onReglages));

  @override
  State<DialogueExport> createState() => _DialogueExportState();
}

class _DialogueExportState extends State<DialogueExport> {
  Widget _choix(String titre, String valeur, Map<String, String> options, ValueChanged<String> changer) => SizedBox(
        width: 230,
        child: DropdownButtonFormField<String>(
          initialValue: valeur,
          isDense: true,
          decoration: InputDecoration(labelText: titre, border: const OutlineInputBorder(), isDense: true),
          items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: _enCours ? null : (v) => v == null ? null : changer(v),
        ),
      );

  late String _format = formatsExport.containsKey(Reglages.instance.formatExport) ? Reglages.instance.formatExport : 'pdf';
  late final _auteur = TextEditingController(text: Reglages.instance.auteur);
  late final _contact = TextEditingController(text: Reglages.instance.contactAuteur);
  late bool _editeur = Reglages.instance.exportEditeur;
  late bool _bellePage = Reglages.instance.exportBellePage;
  late String _sommaire = Reglages.instance.exportSommaire;
  late String _notes = Reglages.instance.exportNotes;
  bool _enCours = false;
  String? _erreur;
  String? _resultat;

  @override
  void dispose() {
    _auteur.dispose();
    _contact.dispose();
    super.dispose();
  }

  bool get _mobile => Platform.isAndroid || Platform.isIOS;

  bool get _paginable => _format == 'pdf' || _format == 'docx' || _format == 'odt';

  Future<void> _exporter() async {
    final f = formatsExport[_format]!;
    final nom = '${nomDeFichier(widget.projet.titre)}.${f.extension}';
    setState(() {
      _enCours = true;
      _erreur = null;
      _resultat = null;
    });
    try {
      await Reglages.instance.modifier((r) {
        r.auteur = _auteur.text.trim();
        r.contactAuteur = _contact.text.trim();
        r.exportEditeur = _editeur;
        r.formatExport = _format;
        r.exportBellePage = _bellePage;
        r.exportSommaire = _sommaire;
        r.exportNotes = _notes;
      });
      String chemin;
      if (_mobile) {
        // Pas de fenêtre « Enregistrer sous » : le fichier va dans le dossier exports du roman
        // (synchronisé avec le cloud s'il est configuré).
        final dossier = Directory('${widget.projet.racine}/exports');
        await dossier.create(recursive: true);
        chemin = '${dossier.path}/$nom';
      } else {
        final ou = await getSaveLocation(
          suggestedName: nom,
          acceptedTypeGroups: [XTypeGroup(label: f.nom, extensions: [f.extension])],
        );
        if (ou == null) {
          setState(() => _enCours = false);
          return;
        }
        chemin = ou.path.toLowerCase().endsWith('.${f.extension}') ? ou.path : '${ou.path}.${f.extension}';
      }
      final livre = await chargerLivre(widget.projet, auteur: _auteur.text.trim());
      final editeur = _editeur && _paginable;
      final mp = editeur ? miseEnPageDesReglages().pourEditeur(gardeEditeur(livre, _contact.text)) : miseEnPageDesReglages();
      final polices = _format == 'pdf' || (mp.sommaire != 'aucun' && (_format == 'docx' || _format == 'odt'))
          ? await chargerPolicesPdf(editeur ? 'Liberation Serif' : Reglages.instance.policeLivre)
          : null;
      final octets = await fabriquerExport(_format, livre, mp, polices);
      await File(chemin).writeAsBytes(octets, flush: true);
      if (_format == 'md') {
        // Les images à côté du fichier Markdown.
        final images = imagesDuLivre(livre);
        if (images.isNotEmpty) {
          final dossier = Directory('${File(chemin).parent.path}/images');
          await dossier.create(recursive: true);
          for (final img in images) {
            final source = File('${widget.projet.racine}/$img');
            if (await source.exists()) await source.copy('${dossier.path}/${img.split('/').last}');
          }
        }
      }
      if (mounted) setState(() => _resultat = chemin);
    } catch (e) {
      if (mounted) setState(() => _erreur = "L'export a échoué : $e");
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final format = formatsLivre[r.formatCible] ?? formatsLivre.values.first;
    return AlertDialog(
      title: const Text('Exporter le livre'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tout le manuscrit, chapitre par chapitre, en un seul fichier.', style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            RadioGroup<String>(
              groupValue: _format,
              onChanged: (v) {
                if (v != null && !_enCours) setState(() => _format = v);
              },
              child: Column(children: [
                for (final e in formatsExport.entries)
                  RadioListTile<String>(
                    value: e.key,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(e.value.icone),
                    title: Text(e.value.nom),
                    subtitle: Text(e.value.description),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _auteur,
              enabled: !_enCours,
              decoration: const InputDecoration(
                labelText: "Nom d'auteur (page de titre)",
                border: OutlineInputBorder(),
              ),
            ),
            if (_paginable)
              CheckboxListTile(
                value: _editeur,
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Manuscrit pour éditeur'),
                subtitle: const Text('A4, Times 12, double interligne, aligné à gauche, pages numérotées ; '
                    'page de garde avec vos coordonnées et le nombre de signes et de feuillets. '
                    'Remplace la mise en pages du livre pour cet export.'),
                onChanged: _enCours ? null : (v) => setState(() => _editeur = v ?? false),
              ),
            if (_paginable && _editeur)
              TextField(
                controller: _contact,
                enabled: !_enCours,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Coordonnées (adresse, téléphone, e-mail)',
                  border: OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: 12),
            if (!(_paginable && _editeur))
            Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _choix('Sommaire', _sommaire, const {'aucun': 'Aucun', 'debut': 'Au début', 'fin': 'À la fin'},
                  (v) => setState(() => _sommaire = v)),
              _choix('Notes', _notes, const {'bas': 'En bas de page', 'chapitre': 'En fin de chapitre', 'livre': 'En fin de livre'},
                  (v) => setState(() => _notes = v)),
            ]),
            if (_format != 'epub' && _format != 'md' && !_editeur)
              CheckboxListTile(
                value: _bellePage,
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Chapitres sur une belle page'),
                subtitle: const Text('Chaque chapitre commence sur une page de droite (impaire) ; une page blanche est ajoutée si besoin.'),
                onChanged: _enCours ? null : (v) => setState(() => _bellePage = v ?? false),
              ),
            if (_sommaire != 'aucun' && !_editeur && (_format == 'docx' || _format == 'odt'))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _format == 'docx'
                      ? 'Sommaire : à l\'ouverture, Word propose de mettre à jour les champs ; acceptez pour des numéros de page exacts.'
                      : 'Sommaire : numéros de page calculés comme pour le PDF ; dans LibreOffice, clic droit sur le sommaire → '
                          '« Mettre à jour l\'index » pour les recalculer exactement.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: Text(
                  'Typographie d\'impression de ce roman : ${format.nom}, ${policesProposees[r.policeLivre] ?? r.policeLivre}, '
                  '${r.tailleApercu.toStringAsFixed(1).replaceAll('.', ',')} pt, '
                  '${alignementsImprime[r.alignementImprime] ?? ''}, ${alineas[r.alinea] ?? ''}'
                  '${r.lettrine ? ', lettrine' : ''}.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: _enCours
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        widget.onReglages();
                      },
                child: const Text('Modifier'),
              ),
            ]),
            AvertissementPolice(police: r.policeLivre),
            if (_enCours) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text('Fabrication du fichier…', style: theme.textTheme.bodySmall),
            ],
            if (_erreur != null) ...[
              const SizedBox(height: 12),
              Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (_resultat != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.check_circle_outline, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('Livre exporté')),
                  ]),
                  const SizedBox(height: 4),
                  SelectableText(cheminLisible(_resultat!), style: theme.textTheme.bodySmall),
                  if (!_mobile)
                    Wrap(spacing: 8, children: [
                      TextButton.icon(
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Ouvrir'),
                        onPressed: () => launchUrl(Uri.file(_resultat!)),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('Ouvrir le dossier'),
                        onPressed: () => launchUrl(Uri.directory(File(_resultat!).parent.path)),
                      ),
                    ]),
                ]),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _enCours ? null : () => Navigator.of(context).pop(), child: Text(_resultat == null ? 'Annuler' : 'Fermer')),
        FilledButton.icon(
          onPressed: _enCours ? null : _exporter,
          icon: const Icon(Icons.ios_share),
          label: Text(_mobile ? 'Exporter dans le dossier du roman' : 'Exporter…'),
        ),
      ],
    );
  }
}
