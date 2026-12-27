// Écran des réglages : apparence, écriture, sauvegarde, modèles de fiches.
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'liste_centree.dart';


import '../dictee_whisper.dart';
import 'choix_dossier.dart';
import 'dictionnaire_perso.dart';
import 'donnees_appli.dart';
import 'structures.dart';
import 'commentaires.dart' show EditeurCouleursCommentaires;
import 'statuts.dart';
import '../scenes.dart' show Statuts, NiveauStatuts;
import '../orthographe.dart';
import '../lecture.dart';
import '../polices.dart';
import '../reglages.dart';
import '../stockage.dart' show ouvrirRoman;
import '../src/rust/api/grammaire.dart' show definirTypographie;
import '../src/rust/api/projet.dart';
import '../synchro.dart';
import '../typographie.dart';
import 'modeles.dart';
import 'reglages_ia.dart';
import 'types_relations.dart';
import 'icone_ia.dart';

const _fonds = <int?>[null, 0xFFF3EDE4, 0xFFE9E3D8, 0xFFDDE6DA, 0xFFDCE3EC, 0xFFEDE0E6, 0xFF2B2724, 0xFF1E2228];
const _pages = <int?>[null, 0xFFFFFFFF, 0xFFFFFDF7, 0xFFFAF3E3, 0xFFF1F4F0, 0xFFF4F1EA, 0xFF2A2A2A, 0xFF1F1B16];

enum OngletReglages { roman, apparence, ecriture, impression, univers, assistant, sauvegarde, modeles, relations }

class EcranReglages extends StatelessWidget {
  const EcranReglages({super.key, this.projet, this.onglet = OngletReglages.apparence, this.onStructure});

  /// Roman ouvert (pour ses modèles de fiches propres), ou null depuis l'accueil.
  final ProjetInfo? projet;
  final OngletReglages onglet;

  /// Change la structure du roman ouvert (`null` : suivre les réglages de l'application).
  final Future<void> Function(Niveaux? propres)? onStructure;

  static Future<void> ouvrir(BuildContext context,
          {ProjetInfo? projet, OngletReglages onglet = OngletReglages.apparence, Future<void> Function(Niveaux?)? onStructure}) =>
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => EcranReglages(projet: projet, onglet: onglet, onStructure: onStructure)));

  @override
  Widget build(BuildContext context) {
    final p = projet;
    // Depuis un roman, un premier onglet montre ce qui est propre à ce roman ;
    // les autres onglets sont communs à toute l'application.
    final decalage = p == null ? 1 : 0;
    return DefaultTabController(
      length: OngletReglages.values.length - decalage,
      initialIndex: (onglet.index - decalage).clamp(0, OngletReglages.values.length - 1 - decalage),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Réglages'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              if (p != null) const Tab(icon: Icon(Icons.menu_book_outlined), text: 'Ce roman'),
              const Tab(icon: Icon(Icons.palette_outlined), text: 'Apparence'),
              const Tab(icon: Icon(Icons.text_fields), text: 'Écriture'),
              const Tab(icon: Icon(Icons.print_outlined), text: 'Impression'),
              const Tab(icon: Icon(Icons.public), text: 'Univers'),
              const Tab(icon: IconeIa(), text: 'Assistant IA'),
              const Tab(icon: Icon(Icons.save_outlined), text: 'Sauvegarde'),
              const Tab(icon: Icon(Icons.badge_outlined), text: 'Modèles de fiches'),
              const Tab(icon: Icon(Icons.hub_outlined), text: 'Types de relations'),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: Reglages.instance,
          // Pas de « const » ici : un widget const n'est jamais reconstruit,
          // et les interrupteurs ne suivraient pas les réglages modifiés.
          // ignore: prefer_const_constructors
          builder: (context, _) => TabBarView(children: [
            if (p != null) _CeRoman(projet: p, onStructure: onStructure),
            // ignore: prefer_const_constructors
            _Apparence(),
            // ignore: prefer_const_constructors
            _Ecriture(),
            _Impression(projet: projet),
            _Univers(projet: projet),
            const ReglagesIa(),
            // ignore: prefer_const_constructors
            _Sauvegarde(),
            EditeurModeles(projet: projet),
            EditeurTypesRelations(projet: projet),
          ]),
        ),
      ),
    );
  }
}

/// Case à cocher compacte des règles de typographie fine.
Widget _caseTypo(String titre, bool valeur, ValueChanged<bool>? changer) => Row(mainAxisSize: MainAxisSize.min, children: [
      Checkbox(value: valeur, onChanged: changer == null ? null : (v) => changer(v ?? false)),
      Text(titre),
    ]);

Widget _section(BuildContext context, String titre, List<Widget> contenu, {String? aide}) {
  final theme = Theme.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titre, style: theme.textTheme.titleMedium),
      if (aide != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(aide, style: theme.textTheme.bodySmall)),
      const SizedBox(height: 10),
      ...contenu,
    ]),
  );
}

Widget _page(List<Widget> enfants) => ListeCentree(largeurMax: 720, padding: const EdgeInsets.all(20), children: enfants);

class _Nuancier extends StatelessWidget {
  const _Nuancier({required this.couleurs, required this.valeur, required this.onChoix});
  final List<int?> couleurs;
  final int? valeur;
  final ValueChanged<int?> onChoix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final c in couleurs)
        Tooltip(
          message: c == null ? 'Couleur du thème' : '#${c.toRadixString(16).substring(2).toUpperCase()}',
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => onChoix(c),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c == null ? theme.colorScheme.surfaceContainerHighest : Color(c),
                border: Border.all(
                  color: valeur == c ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                  width: valeur == c ? 3 : 1,
                ),
              ),
              child: c == null ? const Icon(Icons.auto_awesome, size: 18) : null,
            ),
          ),
        ),
    ]);
  }
}

class _Apparence extends StatefulWidget {
  const _Apparence();

  @override
  State<_Apparence> createState() => _ApparenceState();
}

class _ApparenceState extends State<_Apparence> {
  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    final page = r.couleurPage == null ? theme.colorScheme.surface : Color(r.couleurPage!);
    final encre = page.computeLuminance() > 0.5 ? const Color(0xFF2B2520) : const Color(0xFFEDE6DD);
    return _page([
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(
          "Le confort de lecture à l'écran. La présentation du livre imprimé (police, corps, marges, lettrine…) "
          "se règle à part, dans l'onglet « Impression » : l'une ne change jamais l'autre.",
          style: theme.textTheme.bodySmall,
        ),
      ),
      _section(context, 'Police à l\'écran', [
        _ChoixPolice(valeur: r.policeTexte, onChanged: (v) => r.modifier((r) => r.policeTexte = v)),
      ]),
      _section(context, 'Taille du texte à l\'écran', aide: "Mode concentration : plein écran, sans panneaux (bouton « plein écran » de l'éditeur).", [
        _Curseur('Éditeur', r.tailleTexte, 12, 32, 20, (v) => r.modifier((r) => r.tailleTexte = v)),
        _Curseur('Mode concentration', r.tailleConcentration, 12, 36, 24, (v) => r.modifier((r) => r.tailleConcentration = v)),
      ]),
      _section(context, 'Interligne à l\'écran', [
        _Curseur('Éditeur', r.interligne, 1, 2.4, 14, (v) => r.modifier((r) => r.interligne = (v * 10).round() / 10), decimales: 1),
        _Curseur('Mode concentration', r.interligneConcentration, 1, 2.4, 14,
            (v) => r.modifier((r) => r.interligneConcentration = (v * 10).round() / 10), decimales: 1),
      ]),
      _section(context, 'Largeur de la colonne de texte', [
        _Choix<double>('Largeur maximale de la page d\'écriture', largeursColonne.containsKey(r.largeurColonne) ? r.largeurColonne : 1000, largeursColonne,
            (v) => r.modifier((r) => r.largeurColonne = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Défilement « machine à écrire »'),
          subtitle: const Text("La ligne que vous écrivez reste au milieu de l'écran : le texte monte au lieu que le curseur descende."),
          value: r.machineAEcrire,
          onChanged: (v) => r.modifier((r) => r.machineAEcrire = v),
        ),
      ], aide: 'Une colonne plus étroite se lit plus facilement sur un grand écran.'),
      _section(context, 'Aperçu à l\'écran', [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: page,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Text(
            "Le mistral s'était levé pendant la nuit et n'avait pas faibli depuis. Il descendait du mont Faron "
            'par rafales longues, tordait les câbles électriques au-dessus de la rue.',
            style: TextStyle(fontFamily: r.policeTexte, fontSize: r.tailleTexte, height: r.interligne, color: encre),
          ),
        ),
      ]),
      _section(context, 'Thème', [
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Système'), icon: Icon(Icons.brightness_auto)),
            ButtonSegment(value: ThemeMode.light, label: Text('Clair'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: ThemeMode.dark, label: Text('Sombre'), icon: Icon(Icons.dark_mode_outlined)),
          ],
          selected: {r.theme},
          onSelectionChanged: (s) => r.modifier((r) => r.theme = s.first),
        ),
      ], aide: '« Système » suit le réglage clair/sombre de votre ordinateur ou téléphone.'),
      _section(context, 'Interface', [
        DropdownButtonFormField<String>(
          initialValue: interfacesProposees.containsKey(r.interface) ? r.interface : 'auto',
          isExpanded: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            for (final e in interfacesProposees.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => r.modifier((r) => r.interface = v ?? 'auto'),
        ),
      ], aide: "La compacte, pensée pour le téléphone : une barre d'icônes en haut (manuscrit et fiches, écriture, "
          "aperçu, réglages, menu), la mise en forme sur une ligne, et en bas le nombre de mots, un gros bouton de "
          "dictée et une idée à noter. Elle s'applique en rouvrant le roman."),
      _section(context, 'Couleur du fond', [
        _Nuancier(couleurs: _fonds, valeur: r.couleurFond, onChoix: (c) => r.modifier((r) => r.couleurFond = c)),
      ], aide: "Autour de la page d'écriture."),
      _section(context, 'Couleur de la page', [
        _Nuancier(couleurs: _pages, valeur: r.couleurPage, onChoix: (c) => r.modifier((r) => r.couleurPage = c)),
      ], aide: "La couleur du texte s'adapte (foncé sur page claire, clair sur page sombre)."),
      _section(context, "Taille de l'interface", [
        Row(children: [
          const Text('A', style: TextStyle(fontSize: 13)),
          Expanded(
            child: Slider(
              value: r.tailleInterface,
              min: 0.85,
              max: 1.4,
              divisions: 11,
              label: '${(r.tailleInterface * 100).round()} %',
              onChanged: (v) => r.modifier((r) => r.tailleInterface = v),
            ),
          ),
          const Text('A', style: TextStyle(fontSize: 22)),
        ]),
      ], aide: 'Menus, boutons et listes.'),
    ]);
  }
}

class _Ecriture extends StatefulWidget {
  const _Ecriture();

  @override
  State<_Ecriture> createState() => _EcritureState();
}

class _EcritureState extends State<_Ecriture> {
  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    return _page([
      _section(context, 'Structure des nouveaux romans',
          aide: "Les niveaux du manuscrit : Chapitre > Scène, Chapitre seul, ou avec des regroupements au-dessus (Livre, Tome > Partie…). "
              "Celle par défaut est copiée dans chaque nouveau roman. La structure d'un roman déjà commencé se voit "
              "et se change dans l'onglet « Ce roman » des réglages ouverts depuis ce roman "
              "(ou menu ⋮ à droite de « Manuscrit », dans le panneau de gauche).", [
        const SectionStructures(),
      ]),
      _section(context, 'Statuts des scènes',
          aide: "L'avancement de chaque scène (pastille de couleur au-dessus du texte, dans le panneau du manuscrit, "
              "le plan et les objectifs). Ces statuts valent pour tous vos romans et sont synchronisés avec eux ; "
              "un roman peut avoir les siens (onglet « Ce roman » des réglages ouverts depuis ce roman).", [
        const EditeurStatuts(niveau: NiveauStatuts.application),
      ]),
      _section(context, 'Couleurs des commentaires',
          aide: "Le surlignage des passages commentés (bouton « Commenter » de la barre). Chaque couleur peut "
              "avoir un sens (À revoir, Idée…). Cette palette vaut pour tous vos romans et est synchronisée avec eux.", [
        const EditeurCouleursCommentaires(),
      ]),
      _section(context, 'Correcteur orthographique', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Souligner les mots inconnus'),
          subtitle: const Text('Clic droit sur un mot souligné : propositions de remplacement, ou « Ajouter au dictionnaire ». '
              'Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement.'),
          value: r.correcteur,
          onChanged: (v) => r.modifier((r) => r.correcteur = v),
        ),
        const SizedBox(height: 8),
        const _DictionnairePerso(),
      ]),
      _section(context, 'Correcteur de grammaire (Grammalecte)', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Souligner les fautes de grammaire'),
          subtitle: const Text('Accords, conjugaisons, participes passés, homophones (a/à, ces/ses…), ponctuation. '
              'Soulignées en bleu ; clic droit pour l\'explication et les corrections. Fonctionne sans Internet.'),
          value: r.grammaire,
          onChanged: (v) => r.modifier((r) => r.grammaire = v),
        ),
      ]),
      _section(context, 'Typographie fine',
          aide: 'Pour chaque règle : la signaler par Grammalecte (soulignement bleu, si le correcteur de grammaire '
              'est actif) et la corriger d\'elle-même pendant la frappe et la dictée (Ctrl+Z annule une correction). '
              'Les corrections cochées servent aussi à « Importer avec corrections » et « Coller avec corrections » '
              '(menu + du manuscrit), et à « Nettoyer la typographie » quand vous importez un manuscrit.',
          [
            for (final MapEntry(key: regle, value: (titre, explication)) in reglesTypographie.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: Theme.of(context).textTheme.titleSmall),
                  Text(explication, style: Theme.of(context).textTheme.bodySmall),
                  Wrap(spacing: 16, children: [
                    if (r.typoVerifier[regle] case final verifiee?)
                      _caseTypo('Signaler (Grammalecte)', verifiee, r.grammaire ? (v) {
                        r.modifier((r) => r.typoVerifier[regle] = v);
                        definirTypographie(active: r.typographieVerifiee);
                      } : null),
                    _caseTypo('Corriger automatiquement', r.typoCorriger[regle]!,
                        (v) => r.modifier((r) => r.typoCorriger[regle] = v)),
                  ]),
                ]),
              ),
          ]),
      // ignore: prefer_const_constructors
      _SectionDictee(), // reconstruit à chaque changement de réglage
      // ignore: prefer_const_constructors
      _SectionLecture(),
    ]);
  }
}

/// Typographie du livre imprimé : aperçu du livre et exports (PDF, Word, LibreOffice, ePub).
class _Impression extends StatefulWidget {
  const _Impression({this.projet});

  /// Roman ouvert (ses réglages d'impression propres), ou null depuis l'accueil.
  final ProjetInfo? projet;

  @override
  State<_Impression> createState() => _ImpressionState();
}

class _ImpressionState extends State<_Impression> {
  /// Réglages de l'application (nouveaux romans) plutôt que ceux du roman ouvert.
  late bool _app = widget.projet == null;

  @override
  Widget build(BuildContext context) {
    final r0 = Reglages.instance;
    final app = _app || r0.impressionRoman == null;
    final r = app ? r0.impressionApp : r0.impression;
    void changer(void Function(Impression i) f) => app ? r0.modifierImpressionApp(f) : r0.modifier((x) => f(x.impression));
    final theme = Theme.of(context);
    final format = formatsLivre[r.formatCible] ?? formatsLivre.values.first;
    final marges = {...margesLivre, 0.0: 'Celles du format (${format.marge.toString().replaceAll('.', ',')} cm)'};
    return _page([
      if (widget.projet != null && r0.impressionRoman != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.menu_book_outlined),
                label: Text('Ce roman : ${widget.projet!.titre}', overflow: TextOverflow.ellipsis),
              ),
              const ButtonSegment(value: true, icon: Icon(Icons.apps), label: Text('Application')),
            ],
            selected: {_app},
            onSelectionChanged: (v) => setState(() => _app = v.first),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(
          "La présentation du livre : utilisée par l'aperçu du livre et par les exports (PDF, Word, LibreOffice, ePub). "
          "Elle ne change rien à l'écran d'écriture (onglet « Apparence »), et le texte reste le même. "
          "${app ? "Réglages de l'application : ils servent de départ aux nouveaux romans (et aux romans plus anciens à leur première ouverture)." : "Réglages de ce roman : rangés dans son dossier, ils le suivent sur tous vos appareils synchronisés."}",
          style: theme.textTheme.bodySmall,
        ),
      ),
      if (!app)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: const Text("Reprendre les réglages de l'application"),
              onPressed: r0.reprendreImpressionApp,
            ),
          ),
        ),
      _section(context, 'Police du livre', [
        _ChoixPolice(valeur: r.policeLivre, onChanged: (v) => changer((r) => r.policeLivre = v)),
        AvertissementPolice(police: r.policeLivre),
      ], aide: "PDF : la police doit être installée sur l'ordinateur (sinon PT Serif, livrée avec Graphiarium). "
          'Word, LibreOffice et ePub : son nom est indiqué, le lecteur la remplace s\'il ne l\'a pas.'),
      _section(context, 'Corps et interligne', [
        _Curseur('Corps (points)', r.tailleApercu, 7, 16, 18, (v) => changer((r) => r.tailleApercu = v), decimales: 1),
        _Curseur('Interligne', r.interligneApercu, 1, 2, 20,
            (v) => changer((r) => r.interligneApercu = (v * 20).round() / 20), decimales: 2),
      ]),
      _section(context, 'Page', [
        _Choix<String>('Format du livre', r.formatCible, {for (final e in formatsLivre.entries) e.key: e.value.nom},
            (v) => changer((r) => r.formatCible = v)),
        const SizedBox(height: 12),
        _Choix<double>('Marges', marges.containsKey(r.margeLivre) ? r.margeLivre : 0, marges,
            (v) => changer((r) => r.margeLivre = v)),
      ]),
      _section(context, 'Paragraphes', [
        _Choix<String>('Alignement', r.alignementImprime, alignementsImprime, (v) => changer((r) => r.alignementImprime = v)),
        const SizedBox(height: 12),
        _Choix<double>('Alinéa de première ligne', r.alinea, alineas, (v) => changer((r) => r.alinea = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Césure'),
          subtitle: const Text('Coupe les mots en fin de ligne (avec un tiret) pour un texte justifié plus régulier. '
              'Word, LibreOffice et ePub ; le PDF ne coupe pas les mots.'),
          value: r.cesure,
          onChanged: (v) => changer((r) => r.cesure = v),
        ),
      ]),
      _section(context, 'Chapitres', [
        _Choix<String>('Titre des chapitres', r.titresChapitre, titresDeChapitre, (v) => changer((r) => r.titresChapitre = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lettrine'),
          subtitle: const Text('Grande initiale au début de chaque chapitre : sur trois lignes en Word, LibreOffice et ePub ; '
              'agrandie sur la première ligne dans le PDF et l\'aperçu.'),
          value: r.lettrine,
          onChanged: (v) => changer((r) => r.lettrine = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Chapitres sur une belle page'),
          subtitle: const Text('Chaque chapitre commence sur une page de droite (impaire) : PDF, Word, LibreOffice.'),
          value: r.exportBellePage,
          onChanged: (v) => changer((r) => r.exportBellePage = v),
        ),
      ]),
      _section(context, 'Exemple', [
        _ExempleImpression(r: r),
      ]),
    ]);
  }
}

/// Un début de chapitre avec la typographie d'impression (sans césure).
class _ExempleImpression extends StatelessWidget {
  const _ExempleImpression({required this.r});
  final Impression r;

  @override
  Widget build(BuildContext context) {
    const encre = Color(0xFF1E1B18);
    const t = 15.0;
    final police = PolicesInstallees.instance.pourAfficher(r.policeLivre);
    final texte = TextStyle(fontFamily: police, fontSize: t, height: r.interligneApercu, color: encre);
    final (numero, titre) = switch (r.titresChapitre) {
      'titre' => (null, 'Le mistral'),
      'numero' => ('Chapitre 1', null),
      _ => ('Chapitre 1', 'Le mistral'),
    };
    const debut = 'Le mistral s\'était levé pendant la nuit et n\'avait pas faibli depuis. Il descendait du mont Faron '
        'par rafales longues, tordait les câbles électriques au-dessus de la rue et faisait claquer les volets.';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF8),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(children: [
        if (numero != null) Text(numero, style: texte.copyWith(fontSize: t * 1.1)),
        if (titre != null) Text(titre, style: texte.copyWith(fontSize: t * 1.6, fontWeight: FontWeight.bold)),
        SizedBox(height: t * 1.5),
        Text.rich(
          TextSpan(style: texte, children: [
            if (!r.lettrine && r.alinea > 0) WidgetSpan(child: SizedBox(width: r.alinea * 20)),
            if (r.lettrine) TextSpan(text: debut[0], style: TextStyle(fontSize: t * 2.6)),
            TextSpan(text: r.lettrine ? debut.substring(1) : debut),
          ]),
          textAlign: r.alignementImprime == 'gauche' ? TextAlign.left : TextAlign.justify,
        ),
      ]),
    );
  }
}

/// Choix d'une police : celles proposées, ou le nom d'une police installée.
class _ChoixPolice extends StatefulWidget {
  const _ChoixPolice({required this.valeur, required this.onChanged});
  final String valeur;
  final ValueChanged<String> onChanged;

  @override
  State<_ChoixPolice> createState() => _ChoixPoliceState();
}

class _ChoixPoliceState extends State<_ChoixPolice> {
  bool _autreChoisi = false;
  late final _autre = TextEditingController(text: policesProposees.containsKey(widget.valeur) ? '' : widget.valeur);

  @override
  void dispose() {
    _autre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connue = policesProposees.containsKey(widget.valeur) && !_autreChoisi;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<String>(
        initialValue: connue ? widget.valeur : '',
        decoration: const InputDecoration(border: OutlineInputBorder()),
        items: [
          for (final e in policesProposees.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value, style: TextStyle(fontFamily: e.key))),
          const DropdownMenuItem(value: '', child: Text('Autre police installée…')),
        ],
        onChanged: (v) {
          if (v == null) return;
          if (v.isEmpty) {
            setState(() => _autreChoisi = true);
            if (_autre.text.trim().isNotEmpty) widget.onChanged(_autre.text.trim());
            return;
          }
          setState(() => _autreChoisi = false);
          widget.onChanged(v);
        },
      ),
      if (!connue) ...[
        const SizedBox(height: 10),
        TextField(
          controller: _autre,
          decoration: const InputDecoration(
            labelText: 'Nom exact de la police (ex. Cantarell)',
            helperText: 'Sous Ubuntu, la commande fc-list : family | sort -u liste les polices installées.',
            border: OutlineInputBorder(),
          ),
          onChanged: (t) {
            if (t.trim().isNotEmpty) widget.onChanged(t.trim());
          },
        ),
      ],
    ]);
  }
}

class _Sauvegarde extends StatefulWidget {
  const _Sauvegarde();

  @override
  State<_Sauvegarde> createState() => _SauvegardeState();
}

class _SauvegardeState extends State<_Sauvegarde> {
  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final mobile = Platform.isAndroid || Platform.isIOS;
    return _page([
      _section(
        context,
        'Dossier des romans',
        [const ChoixDossierRomans()],
        aide: mobile
            ? "Où sont rangés vos romans sur cet appareil."
            : "Là où l'accueil cherche vos romans et crée les nouveaux. Choisissez par exemple un dossier synchronisé "
                '(Nextcloud, Google Drive…). Les romans déjà créés ne sont pas déplacés.',
      ),
      const SectionNextcloud(),
      _section(context, 'Moments de synchronisation', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Synchroniser aussi en revenant à l\'accueil'),
          subtitle: Text(r.synchroAuto
              ? 'La synchronisation se fait au lancement, en revenant à la liste des romans (et après les actions '
                  'sur un roman), en quittant, et avec le bouton Synchroniser.'
              : 'La synchronisation se fait seulement au lancement, en quittant (après la question « Enregistrer '
                  'avant de quitter ? ») et avec le bouton Synchroniser.'),
          value: r.synchroAuto,
          onChanged: (v) => r.modifier((r) => r.synchroAuto = v),
        ),
      ]),
      _section(context, 'Sauvegarde automatique', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enregistrer automatiquement'),
          subtitle: Text(r.sauvegardeAuto
              ? 'Votre texte est enregistré sans que vous ayez à y penser.'
              : 'Enregistrez avec Ctrl+S ou le bouton « Enregistrer ». Le texte est aussi enregistré quand vous changez de scène.'),
          value: r.sauvegardeAuto,
          onChanged: (v) => r.modifier((r) => r.sauvegardeAuto = v),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: intervallesSauvegarde.containsKey(r.intervalleSauvegarde) ? r.intervalleSauvegarde : 0,
          decoration: const InputDecoration(labelText: 'Fréquence', border: OutlineInputBorder()),
          items: [for (final e in intervallesSauvegarde.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: r.sauvegardeAuto ? (v) => r.modifier((r) => r.intervalleSauvegarde = v ?? 0) : null,
        ),
      ]),
      _section(context, "Données de l'application",
          aide: "Ce que l'application range hors de vos romans. À supprimer par exemple avant de la désinstaller.",
          [const DonneesAppli()]),
    ]);
  }
}

/// Dictionnaire personnel : nombre de mots et bouton qui ouvre la liste.
class _DictionnairePerso extends StatefulWidget {
  const _DictionnairePerso();

  @override
  State<_DictionnairePerso> createState() => _DictionnairePersoState();
}

class _DictionnairePersoState extends State<_DictionnairePerso> {
  List<String>? _mots;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final m = await Orthographe.instance.lireMotsPerso();
    if (mounted) setState(() => _mots = m);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mots = _mots;
    if (mots == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Dictionnaire personnel (${mots.length} mot${mots.length > 1 ? 's' : ''})', style: theme.textTheme.labelLarge),
      const SizedBox(height: 2),
      Text('Les mots que vous avez ajoutés au correcteur, partagés par tous vos appareils.', style: theme.textTheme.bodySmall),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        icon: const Icon(Icons.menu_book_outlined),
        label: const Text('Ouvrir la liste'),
        onPressed: () async {
          if (await DialogueDictionnairePerso.ouvrir(context)) _lire();
        },
      ),
    ]);
  }
}

/// Compte Nextcloud ou WebDAV pour la synchronisation.
class SectionNextcloud extends StatefulWidget {
  const SectionNextcloud({super.key});

  @override
  State<SectionNextcloud> createState() => _SectionNextcloudState();
}

class _SectionNextcloudState extends State<SectionNextcloud> {
  final s = Synchro.instance;
  late final _adresse = TextEditingController(text: s.compte.adresse);
  late final _utilisateur = TextEditingController(text: s.compte.utilisateur);
  late final _motDePasse = TextEditingController(text: s.compte.motDePasse);
  late final _dossier = TextEditingController(text: s.compte.dossier);
  late bool _active = s.active;
  late String _genre = s.compte.genre;
  bool _voir = false;
  bool _test = false;
  String? _resultat;
  bool _ok = false;

  @override
  void dispose() {
    for (final c in [_adresse, _utilisateur, _motDePasse, _dossier]) {
      c.dispose();
    }
    super.dispose();
  }

  CompteNextcloud get _compte => CompteNextcloud(
        genre: _genre,
        adresse: _adresse.text.trim(),
        utilisateur: _utilisateur.text.trim(),
        motDePasse: _motDePasse.text,
        dossier: _dossier.text.trim().isEmpty ? 'Graphiarium' : _dossier.text.trim(),
      );

  Future<void> _enregistrer() async {
    s.compte = _compte;
    s.active = _active;
    await s.enregistrer();
  }

  Future<void> _tester() async {
    setState(() {
      _test = true;
      _resultat = null;
    });
    try {
      final n = await s.tester(_compte);
      _ok = true;
      _resultat = n == 0
          ? 'Connexion réussie. Le dossier « ${_compte.dossier} » est prêt (vide pour l\'instant).'
          : 'Connexion réussie. Le dossier « ${_compte.dossier} » contient déjà $n fichier${n > 1 ? 's' : ''}.';
      await _enregistrer();
    } catch (e) {
      _ok = false;
      _resultat = '$e';
    }
    if (mounted) setState(() => _test = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    InputDecoration deco(String l, {String? aide}) =>
        InputDecoration(labelText: l, helperText: aide, helperMaxLines: 3, border: const OutlineInputBorder());
    final nc = _genre != 'webdav';
    return _section(
      context,
      'Synchronisation avec un cloud',
      [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Synchroniser mes romans avec un cloud'),
          subtitle: const Text("À l'ouverture du logiciel, en quittant un roman, en quittant le logiciel, et avec le bouton « Synchroniser »."),
          value: _active,
          onChanged: (v) {
            setState(() => _active = v);
            _enregistrer();
          },
        ),
        if (_active) ...[
          FutureBuilder(
            future: s.appareil(),
            builder: (context, a) {
              if (!a.hasData) return const SizedBox.shrink();
              final d = s.derniereModification;
              final quand = d == null
                  ? ''
                  : ', le ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} à '
                      '${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';
              return Text(
                'Cet appareil : ${a.data!.nom} (n° ${a.data!.id.substring(0, 8)}).'
                '${s.dernierAppareil == null ? '' : ' Dernière modification du cloud : ${s.dernierAppareil}$quand.'}',
                style: theme.textTheme.bodySmall,
              );
            },
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'nextcloud', label: Text('Nextcloud')),
              ButtonSegment(value: 'webdav', label: Text('Autre cloud WebDAV')),
            ],
            selected: {_genre},
            onSelectionChanged: (v) {
              setState(() {
                _genre = v.first;
                _resultat = null;
              });
              _enregistrer();
            },
          ),
          if (!nc)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Tout service qui propose le WebDAV : pCloud (https://webdav.pcloud.com, ou https://ewebdav.pcloud.com '
                'pour un compte européen), Koofr (https://app.koofr.net/dav/Koofr), kDrive d\'Infomaniak, ownCloud, '
                'Synology… L\'adresse WebDAV figure dans l\'aide du service. Google Drive, OneDrive et Dropbox '
                'ne proposent pas le WebDAV.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _adresse,
            keyboardType: TextInputType.url,
            decoration: nc
                ? deco('Adresse du serveur', aide: 'Celle que vous tapez dans le navigateur, ex. https://cloud.exemple.fr')
                : deco('Adresse WebDAV', aide: 'Donnée par le service, ex. https://webdav.pcloud.com'),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _utilisateur,
            decoration: deco(nc ? 'Identifiant Nextcloud' : 'Identifiant (souvent votre adresse e-mail)'),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _motDePasse,
            obscureText: !_voir,
            decoration: deco(
              nc ? "Mot de passe d'application" : 'Mot de passe (ou mot de passe d\'application)',
              aide: nc
                  ? 'Dans Nextcloud : votre avatar → Paramètres personnels → Sécurité → « Créer un nouveau mot de passe '
                      "d'application ». Il est rangé sur cet appareil, lisible par vous seul."
                  : 'Certains services demandent un mot de passe propre au WebDAV (Koofr : Préférences → Mots de passe). '
                      'Il est rangé sur cet appareil, lisible par vous seul.',
            ).copyWith(
              suffixIcon: IconButton(
                icon: Icon(_voir ? Icons.visibility_off : Icons.visibility),
                tooltip: _voir ? 'Masquer' : 'Afficher',
                onPressed: () => setState(() => _voir = !_voir),
              ),
            ),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dossier,
            decoration: deco(nc ? 'Dossier sur Nextcloud' : 'Dossier sur le cloud', aide: 'Créé automatiquement s\'il n\'existe pas.'),
            onChanged: (_) => _enregistrer(),
          ),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton.tonalIcon(
              onPressed: _test ? null : _tester,
              icon: _test
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.wifi_tethering),
              label: const Text('Tester la connexion'),
            ),
          ]),
          if (_resultat != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_resultat!, style: TextStyle(color: _ok ? theme.colorScheme.primary : theme.colorScheme.error)),
            ),
        ],
      ],
      aide: "Tout le dossier des romans (et vos modèles de fiches) est copié sur votre cloud (Nextcloud ou tout service "
          "WebDAV). Au lancement, le logiciel attend la fin de la synchronisation. Un fichier modifié sur deux "
          "appareils n'est jamais écrasé : les deux versions sont gardées.",
    );
  }
}

/// Lecture à voix haute : vitesse, et voix hors ligne sur ordinateur.
class _SectionLecture extends StatefulWidget {
  const _SectionLecture();

  @override
  State<_SectionLecture> createState() => _SectionLectureState();
}

class _SectionLectureState extends State<_SectionLecture> {
  bool? _installee;
  double? _avancement;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    voixInstallee().then((v) {
      if (mounted) setState(() => _installee = v);
    });
  }

  Future<void> _installer() async {
    setState(() {
      _avancement = 0;
      _erreur = null;
    });
    try {
      await for (final a in installerVoix()) {
        if (mounted) setState(() => _avancement = a);
      }
    } catch (e) {
      final t = '$e';
      _erreur = t.contains('annulé') ? null : 'Échec du téléchargement : ${t.replaceFirst('Exception: ', '')}';
    }
    final v = await voixInstallee();
    if (mounted) {
      setState(() {
        _avancement = null;
        _installee = v;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    return _section(context, 'Lecture à voix haute',
        aide: "Bouton « haut-parleur » de la barre de l'éditeur : la scène est lue depuis le curseur (ou la sélection), "
            'paragraphe par paragraphe, pour repérer répétitions, phrases bancales et dialogues raides.',
        [
          _Curseur('Vitesse', r.vitesseLecture, 0.6, 1.6, 10, (v) => r.modifier((r) => r.vitesseLecture = (v * 10).round() / 10),
              decimales: 1),
          if (voixDuSysteme)
            Text(
                Platform.isWindows
                    ? 'La voix française de Windows est utilisée. Si le texte est lu avec un accent anglais, ajoutez '
                        'une voix française : Paramètres de Windows → Heure et langue → Voix (ou Langue → Français → '
                        'Options → Synthèse vocale).'
                    : Platform.isIOS
                        ? "La voix française de l'iPad est utilisée. Pour une voix plus naturelle : Réglages de l'iPad → "
                            'Accessibilité → Lire et énoncer → Voix → Français.'
                        : "La voix de synthèse d'Android est utilisée (réglable dans les paramètres d'Android → Synthèse vocale).",
                style: theme.textTheme.bodySmall)
          else ...[
            Text('Sur ordinateur, la voix française hors ligne choisie est téléchargée une fois.', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: voixChoisie.id,
              onChanged: (v) async {
                if (v == null || _avancement != null) return;
                LectureVoix.instance.liberer();
                await r.modifier((r) => r.voixLecture = v);
                final i = await voixInstallee();
                if (mounted) setState(() => _installee = i);
              },
              child: Column(children: [
                for (final v in voixOrdinateur)
                  RadioListTile<String>(
                    value: v.id,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${v.nom} (${v.taille})'),
                    subtitle: Text(v.description),
                  ),
              ]),
            ),
            if (_avancement != null) ...[
              LinearProgressIndicator(value: _avancement! > 0 ? _avancement : null),
              Row(children: [
                Text(_avancement! >= 0.99 ? 'Installation…' : '${(_avancement! * 100).floor()} %'),
                const Spacer(),
                TextButton(onPressed: annulerInstallation, child: const Text('Annuler')),
              ]),
            ] else
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (_installee == true) const Chip(avatar: Icon(Icons.download_done, size: 18), label: Text('Voix installée')),
                if (_installee == false)
                  FilledButton.tonalIcon(onPressed: _installer, icon: const Icon(Icons.download), label: const Text('Télécharger la voix')),
                if (_installee == true)
                  TextButton(
                    onPressed: () async {
                      LectureVoix.instance.liberer();
                      await supprimerVoix();
                      final v = await voixInstallee();
                      if (mounted) setState(() => _installee = v);
                    },
                    child: const Text('Supprimer'),
                  ),
              ]),
            if (_erreur != null) Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ]);
  }
}

/// Choix du moteur de dictée et installation des modèles Whisper (hors ligne).
class _SectionDictee extends StatefulWidget {
  const _SectionDictee();

  @override
  State<_SectionDictee> createState() => _SectionDicteeState();
}

class _SectionDicteeState extends State<_SectionDictee> {
  final Map<String, bool> _installes = {};

  /// Modèle en cours de téléchargement et avancement (0 à 1).
  String? _enCours;
  double _avancement = 0;
  String? _erreur;

  static bool get _mobile => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _verifier();
  }

  Future<void> _verifier() async {
    for (final m in modelesWhisper) {
      _installes[m.id] = await modeleInstalle(m);
    }
    if (mounted) setState(() {});
  }

  Future<void> _installer(ModeleWhisper m) async {
    setState(() {
      _enCours = m.id;
      _avancement = 0;
      _erreur = null;
    });
    try {
      await for (final a in installerModele(m)) {
        if (mounted) setState(() => _avancement = a);
      }
      await Reglages.instance.modifier((r) => r.modeleWhisper = m.id);
    } catch (e) {
      final texte = e.toString();
      _erreur = texte.contains('annulé') ? null : 'Échec du téléchargement : ${texte.replaceFirst('Exception: ', '')}';
    }
    _enCours = null;
    await _verifier();
  }

  Future<void> _supprimer(ModeleWhisper m) async {
    await supprimerModeleWhisper(m);
    await _verifier();
  }

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    final theme = Theme.of(context);
    final whisper = r.moteurDictee == 'whisper' || !_mobile;
    return _section(
      context,
      'Dictée',
      aide: 'Touchez le micro de la barre d\'outils pour dicter. Dites « virgule », « point », « à la ligne »… pour la ponctuation.',
      [
        if (_mobile) ...[
          RadioGroup<String>(
            groupValue: r.moteurDictee,
            onChanged: (v) => r.modifier((r) => r.moteurDictee = v ?? 'systeme'),
            child: Column(children: [
              RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: 'systeme',
                title: const Text('Reconnaissance du système'),
                subtitle: Text('Celle ${Platform.isIOS ? 'd\'Apple' : 'd\'Android (Google)'}. Rapide, affiche le texte pendant que vous parlez. '
                    'Hors ligne seulement si le pack français est installé sur l\'appareil.'),
              ),
              const RadioListTile(
                contentPadding: EdgeInsets.zero,
                value: 'whisper',
                title: Text('Hors ligne (Whisper)'),
                subtitle: Text('Tout se passe sur l\'appareil, sans Internet. Le texte apparaît phrase par phrase, '
                    'à chaque pause. Nécessite de télécharger un modèle une fois.'),
              ),
            ]),
          ),
          const SizedBox(height: 8),
        ] else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Sur ordinateur, la dictée fonctionne hors ligne avec Whisper. Téléchargez un modèle une fois :',
                style: theme.textTheme.bodyMedium),
          ),
        if (whisper)
          for (final m in modelesWhisper)
            Card.outlined(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(m.titre, style: theme.textTheme.titleSmall)),
                    if (_installes[m.id] == true)
                      Chip(
                        avatar: Icon(r.modeleWhisper == m.id ? Icons.check_circle : Icons.download_done, size: 18),
                        label: Text(r.modeleWhisper == m.id ? 'Utilisé' : 'Installé'),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text('${m.description} Téléchargement : ${m.aTelecharger}, place occupée : ${m.installe}.',
                      style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  if (_enCours == m.id) ...[
                    LinearProgressIndicator(value: _avancement > 0 ? _avancement : null),
                    const SizedBox(height: 6),
                    Row(children: [
                      Text(_avancement >= 0.99 ? 'Installation…' : '${(_avancement * 100).floor()} %'),
                      const Spacer(),
                      TextButton(onPressed: annulerInstallation, child: const Text('Annuler')),
                    ]),
                  ] else
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (_installes[m.id] != true)
                        FilledButton.tonalIcon(
                          onPressed: _enCours == null ? () => _installer(m) : null,
                          icon: const Icon(Icons.download),
                          label: const Text('Télécharger'),
                        )
                      else ...[
                        if (r.modeleWhisper != m.id)
                          FilledButton.tonal(
                            onPressed: () => r.modifier((r) => r.modeleWhisper = m.id),
                            child: const Text('Utiliser ce modèle'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _enCours == null ? () => _supprimer(m) : null,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Supprimer'),
                        ),
                      ],
                    ]),
                ]),
              ),
            ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error)),
          ),
      ],
    );
  }
}

/// Réglages → Univers : ce qu'affichent les cartes de la vue Univers.
class _Univers extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _Univers({this.projet});
  final ProjetInfo? projet;

  @override
  Widget build(BuildContext context) {
    final r = Reglages.instance;
    Widget bascule(String titre, bool valeur, void Function(Reglages r, bool v) changer, {String? aide}) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(titre),
          subtitle: aide == null ? null : Text(aide),
          value: valeur,
          onChanged: (v) => r.modifier((r) => changer(r, v)),
        );
    return _page([
      _section(context, 'Cartes des fiches', aide: 'Vue « Univers » : touchez UNIVERS dans le panneau de gauche.', [
        bascule('Afficher le nom', r.carteNom, (r, v) => r.carteNom = v),
        bascule('Afficher le type (personnage, lieu…)', r.carteType, (r, v) => r.carteType = v),
        bascule("Afficher l'image", r.carteImage, (r, v) => r.carteImage = v,
            aide: 'Le premier champ « image » de la fiche (portrait, photo du lieu…).'),
        bascule('Afficher le rôle', r.carteRole, (r, v) => r.carteRole = v, aide: 'Le champ « Rôle » de la fiche, s\'il existe.'),
        bascule('Afficher le nombre de relations', r.carteRelations, (r, v) => r.carteRelations = v),
        if (sansScenes(projet?.niveaux ?? r.niveaux))
          bascule('Afficher le nombre de chapitres', r.carteScenes, (r, v) => r.carteScenes = v,
              aide: 'Chapitres liés à la fiche (bouton 👤+ sous le titre) ou contenant son image.')
        else
          bascule('Afficher le nombre de scènes', r.carteScenes, (r, v) => r.carteScenes = v,
              aide: 'Scènes liées à la fiche (bouton 👤+ sous le titre) ou contenant son image.'),
      ]),
      _section(context, 'Taille des cartes : ${r.tailleCartes.round()}', [
        Slider(
          value: r.tailleCartes,
          min: 140,
          max: 320,
          divisions: 9,
          label: '${r.tailleCartes.round()}',
          onChanged: (v) => r.modifier((r) => r.tailleCartes = v),
        ),
      ]),
    ]);
  }
}

/// Curseur avec son libellé et sa valeur.
class _Curseur extends StatelessWidget {
  const _Curseur(this.libelle, this.valeur, this.min, this.max, this.divisions, this.onChanged, {this.decimales = 0});
  final String libelle;
  final double valeur;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final int decimales;

  @override
  Widget build(BuildContext context) {
    final texte = valeur.toStringAsFixed(decimales).replaceAll('.', ',');
    return Row(children: [
      SizedBox(width: 210, child: Text('$libelle : $texte')),
      Expanded(
        child: Slider(
          value: valeur.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: texte,
          onChanged: onChanged,
        ),
      ),
    ]);
  }
}

/// Liste déroulante avec son libellé.
class _Choix<T> extends StatelessWidget {
  const _Choix(this.libelle, this.valeur, this.options, this.onChanged);
  final String libelle;
  final T valeur;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        initialValue: options.containsKey(valeur) ? valeur : options.keys.first,
        decoration: InputDecoration(labelText: libelle, border: const OutlineInputBorder()),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
}


/// Onglet « Ce roman » : les réglages propres au roman ouvert. Les autres onglets
/// sont communs à tous les romans.
class _CeRoman extends StatefulWidget {
  const _CeRoman({required this.projet, this.onStructure});
  final ProjetInfo projet;
  final Future<void> Function(Niveaux? propres)? onStructure;

  @override
  State<_CeRoman> createState() => _CeRomanState();
}

class _CeRomanState extends State<_CeRoman> {
  late Niveaux? _propres = widget.projet.niveaux;
  bool _enCours = false;

  Future<void> _changer(Niveaux? propres) async {
    final changer = widget.onStructure;
    if (changer == null) return;
    setState(() => _enCours = true);
    try {
      await changer(propres);
      final p = await ouvrirRoman(widget.projet.racine);
      if (mounted) setState(() => _propres = p.niveaux);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Reglages.instance;
    final propres = _propres;
    final effective = propres ?? r.niveaux;
    return _page([
      Text(widget.projet.titre, style: theme.textTheme.headlineSmall),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        child: Text(
          "Réglages propres à ce roman, rangés dans son dossier et synchronisés avec lui. « Impression », "
          "« Modèles de fiches » et « Types de relations » montrent aussi ceux de ce roman (ou, au choix, ceux de "
          "l'application). Les autres onglets (Apparence, Écriture…) sont propres à cet appareil.",
          style: theme.textTheme.bodySmall,
        ),
      ),
      _section(context, 'Structure du manuscrit', aide: 'Les niveaux de ce roman, du plus grand au plus petit.', [
        Text(nomStructure(effective), style: theme.textTheme.titleMedium),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 10),
          child: Text(
            'Inscrite dans le roman : la même sur tous vos appareils synchronisés. '
            'Celle des nouveaux romans se choisit dans l\'onglet « Écriture ».',
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (widget.onStructure != null)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in r.structures)
              ChoiceChip(
                label: Text(nomStructure(s)),
                selected: propres != null && memesNiveaux(propres, s),
                onSelected: _enCours ? null : (_) => _changer([...s]),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('Nouvelle structure…'),
              onPressed: _enCours
                  ? null
                  : () async {
                      final n = await demanderStructure(context, initiale: effective);
                      if (n == null) return;
                      retenirStructure(n);
                      await _changer(n);
                    },
            ),
          ]),
      ]),
      _section(context, 'Statuts des scènes', aide: "L'avancement de chaque scène (À écrire, Premier jet…).", [
        ListenableBuilder(
          listenable: Statuts.instance,
          builder: (context, _) {
            final propres = Statuts.instance.romanPropre;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Statuts propres à ce roman'),
                subtitle: Text(propres
                    ? 'Inscrits dans le roman : les mêmes sur tous vos appareils synchronisés.'
                    : "Ce roman suit les statuts de l'application (onglet « Écriture ») : "
                        "${Statuts.instance.application.map((s) => s.libelle).join(', ')}."),
                value: propres,
                onChanged: (v) async {
                  if (!v) {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text("Suivre les statuts de l'application ?"),
                        content: const Text('Les statuts propres à ce roman seront oubliés.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                  }
                  await Statuts.instance.enregistrer(NiveauStatuts.roman, v ? [...Statuts.instance.application] : null);
                },
              ),
              if (propres) const EditeurStatuts(niveau: NiveauStatuts.roman),
            ]);
          },
        ),
      ]),
      _section(context, 'Dossier du roman', [SelectableText(widget.projet.racine)]),
    ]);
  }
}

/// Avertit quand la police du livre n'est pas installée sur cet appareil.
class AvertissementPolice extends StatelessWidget {
  const AvertissementPolice({super.key, required this.police});
  final String police;

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: PolicesInstallees.instance.charger(),
        builder: (context, _) {
          if (PolicesInstallees.instance.installee(police) != false) return const SizedBox.shrink();
          final theme = Theme.of(context);
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: theme.colorScheme.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "La police « $police » n'est pas installée sur cet appareil : l'aperçu et le PDF utilisent PT Serif "
                  "(livrée avec Graphiarium) à la place. Word, LibreOffice et ePub gardent son nom : elle s'affichera "
                  "sur un appareil qui l'a.",
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ),
            ]),
          );
        },
      );
}
