// Onglet « Relecture par l'IA » de l'écran Analyse : un intitulé simple par
// angle de relecture, chapitre par chapitre (par défaut), ou sur tout le roman
// d'un seul tenant quand le modèle et l'appareil en sont capables.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../analyse_style.dart' show SceneAAnalyser, paragraphesDe;
import '../analyses.dart';
import '../ia/assistant.dart';
import '../ia/relecture.dart';
import '../reglages.dart';
import '../src/rust/api/projet.dart';
import 'icone_ia.dart';
import 'reglages.dart';
import 'reglages_ia.dart' show SuiviTelechargementsIa;
import 'remarques.dart';

enum _Portee { chapitre, chacun, roman }

/// Dernière relecture de chaque roman (gardée pendant la session).
final _derniere = <String, Analyse>{};

class OngletRelecture extends StatefulWidget {
  const OngletRelecture({super.key, required this.projet, required this.onOuvrirScene, required this.onConservee});
  final ProjetInfo projet;
  final void Function(String chemin) onOuvrirScene;
  final VoidCallback onConservee;

  @override
  State<OngletRelecture> createState() => _OngletRelectureState();
}

class _OngletRelectureState extends State<OngletRelecture> {
  TypeRelecture _type = TypeRelecture.complete;
  _Portee _portee = _Portee.chapitre;
  int _chapitre = 0;
  bool _pret = false;
  List<ChapitreARelire>? _chapitres;
  String _fiches = '';
  String? _travail;
  bool _arret = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    if (_travail != null) {
      _arret = true;
      AssistantIa.instance.arreter();
    }
    super.dispose();
  }

  Future<void> _charger() async {
    final racine = widget.projet.racine;
    final liste = <ChapitreARelire>[];
    for (final (i, ch) in widget.projet.chapitres.indexed) {
      var meta = <String, dynamic>{};
      try {
        meta = (jsonDecode((await lireDocument(racine: racine, chemin: '${ch.chemin}/_chapitre.md')).metaJson) as Map)
            .cast<String, dynamic>();
      } catch (_) {}
      final scenes = <SceneAAnalyser>[];
      for (final sc in ch.scenes) {
        try {
          scenes.add(SceneAAnalyser(sc.chemin, sc.titre, (await lireDocument(racine: racine, chemin: sc.chemin)).corps));
        } catch (_) {}
      }
      final texte = [for (final s in scenes) paragraphesDe(s.markdown).map((p) => p.texte).join('\n\n')]
          .where((t) => t.trim().isNotEmpty)
          .join('\n\n* * *\n\n');
      liste.add(ChapitreARelire(
        numero: i + 1,
        titre: ch.titre,
        texte: texte,
        description: '${meta['description'] ?? ''}'.trim(),
        objectifs: '${meta['objectifs'] ?? ''}'.trim(),
        resume: '${meta['resume'] ?? ''}'.trim(),
        scenes: scenes,
      ));
    }
    final fiches = await _texteFiches();
    final pret = await AssistantIa.instance.pret();
    if (mounted) {
      setState(() {
        _chapitres = liste;
        _fiches = fiches;
        _pret = pret;
      });
    }
  }

  /// Les fiches de l'Univers en quelques lignes : nom, type et champs remplis.
  Future<String> _texteFiches() async {
    final sb = StringBuffer();
    for (final t in widget.projet.typesFiches) {
      for (final f in t.fiches) {
        try {
          final meta = (jsonDecode((await lireDocument(racine: widget.projet.racine, chemin: f.chemin)).metaJson) as Map)
              .cast<String, dynamic>();
          final champs = [
            for (final e in meta.entries)
              if (!const {'titre', 'nom', 'type', 'image', 'images', 'qa', 'relations', 'clone_de', 'onglets'}.contains(e.key) &&
                  (e.value is String || e.value is num) &&
                  '${e.value}'.trim().isNotEmpty &&
                  !'${e.value}'.contains('medias/'))
                '${e.key} : ${'${e.value}'.trim().replaceAll('\n', ' ')}',
          ];
          sb.writeln('- ${f.nom} (${t.id})${champs.isEmpty ? '' : ' — ${champs.join(' ; ')}'}');
        } catch (_) {}
      }
    }
    return sb.toString().trim();
  }

  /// Fiches à joindre, raccourcies pour laisser la place au texte.
  String _fichesPour(int place) {
    if (!_type.avecFiches || _fiches.isEmpty) return '';
    final max = (place * 0.25 * 3.4).floor();
    return _fiches.length <= max ? _fiches : '${_fiches.substring(0, max)}…';
  }

  void _etape(String t) {
    if (mounted) setState(() => _travail = t);
  }

  /// Relit un texte (découpé s'il ne tient pas dans la mémoire de lecture).
  Future<List<Remarque>> _relire(String intitule, String texte, List<SceneAAnalyser> scenes, {String prevu = '', String suite = ''}) async {
    final place = AssistantIa.instance.placePourTexte(reponse: jetonsReponse);
    final fiches = _fichesPour(place);
    final reste = place - jetonsEstimes(fiches) - jetonsEstimes(prevu) - jetonsEstimes(suite);
    final morceaux = decouper(texte, reste);
    final remarques = <Remarque>[];
    for (final (i, m) in morceaux.indexed) {
      if (_arret) break;
      final nom = morceaux.length == 1 ? intitule : '$intitule (partie ${i + 1} sur ${morceaux.length})';
      _etape('${_type.titre} : $nom');
      final reponse = await AssistantIa.instance.completer(
        consigneRelecture(_type, intitule: nom, texte: m, prevu: prevu, fiches: fiches, suite: suite),
        maxJetons: jetonsReponse,
        temperature: 0.3,
      );
      remarques.addAll(lireRemarques(reponse, scenes));
    }
    return remarques;
  }

  Future<void> _lancer() async {
    final chapitres = _chapitres;
    if (chapitres == null) return;
    setState(() {
      _arret = false;
      _erreur = null;
      _travail = 'Préparation…';
    });
    try {
      await AssistantIa.instance.preparer();
      final remarques = <Remarque>[];
      String portee;
      switch (_portee) {
        case _Portee.chapitre:
          final c = chapitres[_chapitre];
          portee = c.intitule;
          final suite = _type == TypeRelecture.fils
              ? [for (final s in chapitres.skip(_chapitre + 1)) if (s.resume.isNotEmpty) '${s.intitule} : ${s.resume}'].join('\n')
              : '';
          remarques.addAll(await _relire(c.intitule, c.texte, c.scenes, prevu: prevuDe([c]), suite: suite));
        case _Portee.chacun:
          portee = 'Chaque chapitre';
          for (final (i, c) in chapitres.indexed) {
            if (_arret) break;
            if (c.texte.trim().isEmpty) continue;
            final suite = _type == TypeRelecture.fils
                ? [for (final s in chapitres.skip(i + 1)) if (s.resume.isNotEmpty) '${s.intitule} : ${s.resume}'].join('\n')
                : '';
            for (final r in await _relire(c.intitule, c.texte, c.scenes, prevu: prevuDe([c]), suite: suite)) {
              // Regroupées par chapitre ; la partie éventuelle ([Rythme]…) passe dans le texte.
              remarques.add(Remarque(
                categorie: c.intitule,
                texte: r.categorie.isEmpty ? r.texte : '${r.categorie} : ${r.texte}',
                citation: r.citation,
                scene: r.scene,
                titreScene: r.titreScene,
              ));
            }
          }
        case _Portee.roman:
          portee = 'Tout le roman';
          final scenes = [for (final c in chapitres) ...c.scenes];
          _etape('${_type.titre} : tout le roman');
          final place = AssistantIa.instance.placePourTexte(reponse: jetonsReponse);
          final reponse = await AssistantIa.instance.completer(
            consigneRelecture(_type,
                intitule: 'Roman « ${widget.projet.titre} »',
                texte: texteDuRoman(chapitres),
                prevu: prevuDe(chapitres),
                fiches: _fichesPour(place)),
            maxJetons: jetonsReponse,
            temperature: 0.3,
          );
          remarques.addAll(lireRemarques(reponse, scenes));
      }
      if (_arret && remarques.isEmpty) return;
      final analyse = Analyse(
        genre: 'ia',
        titre: _type.titre,
        portee: _arret ? '$portee (interrompue)' : portee,
        date: DateTime.now(),
        modele: AssistantIa.instance.nomModele,
        remarques: remarques,
      );
      if (Reglages.instance.conserverAnalyses) {
        await Historique(widget.projet.racine).conserver(analyse);
        widget.onConservee();
      }
      _derniere[widget.projet.racine] = analyse;
    } catch (e) {
      _erreur = '$e';
    } finally {
      if (mounted) setState(() => _travail = null);
    }
  }

  Future<void> _reglagesIa() async {
    await EcranReglages.ouvrir(context, projet: widget.projet, onglet: OngletReglages.assistant);
    final p = await AssistantIa.instance.pret();
    if (mounted) setState(() => _pret = p);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chapitres = _chapitres;
    if (chapitres == null) return const Center(child: CircularProgressIndicator());
    final occupe = _travail != null;
    final ia = AssistantIa.instance;
    final roman = romanEntierPossible(chapitres, fiches: _type.avecFiches ? jetonsEstimes(_fichesPour(ia.placePourTexte(reponse: jetonsReponse))) : 0);
    if (_portee == _Portee.roman && !roman.possible) _portee = _Portee.chapitre;
    if (_chapitre >= chapitres.length) _chapitre = 0;
    final derniere = _derniere[widget.projet.racine];
    String milliers(int n) => n >= 1000 ? '${(n / 1000).round()} 000' : '$n';

    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 40), children: [
      Row(children: [
        IconeIa(color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _pret ? 'Relecture par ${ia.nomModele}${ia.enLigne ? '' : ' (sur cet appareil)'}' : 'Relecture par l’IA',
            style: theme.textTheme.titleMedium,
          ),
        ),
        IconButton(tooltip: 'Réglages de l’assistant', icon: const Icon(Icons.tune), onPressed: _reglagesIa),
      ]),
      const SuiviTelechargementsIa(marge: EdgeInsets.only(top: 8)),
      if (!_pret)
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(ia.enLigne ? 'Service d’IA en ligne à configurer' : 'Aucun modèle d’IA installé'),
            subtitle: const Text('Ouvrez Réglages → Assistant IA.'),
            trailing: FilledButton(onPressed: _reglagesIa, child: Text(ia.enLigne ? 'Configurer' : 'Installer')),
          ),
        ),
      const SizedBox(height: 8),
      Text('Relecture', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      RadioGroup<TypeRelecture>(
        groupValue: _type,
        onChanged: (v) => occupe ? null : setState(() => _type = v!),
        child: Column(children: [
          for (final t in TypeRelecture.values)
            RadioListTile<TypeRelecture>(
              value: t,
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(t.titre),
              subtitle: Text(t.description),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Text('Sur quoi', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      RadioGroup<_Portee>(
        groupValue: _portee,
        onChanged: (v) => occupe ? null : setState(() => _portee = v!),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RadioListTile<_Portee>(
            value: _Portee.chapitre,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Row(children: [
              const Text('Un chapitre : '),
              const SizedBox(width: 8),
              Flexible(
                child: DropdownButton<int>(
                  value: _chapitre,
                  isExpanded: true,
                  isDense: true,
                  items: [
                    for (final c in chapitres)
                      DropdownMenuItem(value: c.numero - 1, child: Text(c.intitule, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: occupe ? null : (v) => setState(() {
                        _chapitre = v ?? 0;
                        _portee = _Portee.chapitre;
                      }),
                ),
              ),
            ]),
          ),
          RadioListTile<_Portee>(
            value: _Portee.chacun,
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Chaque chapitre, l’un après l’autre'),
            subtitle: Text('${chapitres.length} relectures successives, regroupées par chapitre.'),
          ),
          RadioListTile<_Portee>(
            value: _Portee.roman,
            dense: true,
            enabled: roman.possible,
            contentPadding: EdgeInsets.zero,
            title: const Text('Tout le roman d’un seul tenant'),
            subtitle: Text(roman.possible
                ? 'Le roman (environ ${milliers(roman.jetons)} jetons) tient dans la mémoire de lecture du modèle (${milliers(roman.place)}).'
                : 'Le roman (environ ${milliers(roman.jetons)} jetons) dépasse la mémoire de lecture '
                    '${ia.enLigne ? 'choisie (${milliers(roman.place)}) : augmentez-la dans Réglages → Assistant IA, ou choisissez un modèle à grande mémoire.' : 'du modèle sur cet appareil (${milliers(roman.place)}) : réservé à une IA en ligne à grande mémoire (Réglages → Assistant IA → En ligne).'}'),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        FilledButton.icon(
          onPressed: occupe || !_pret ? null : _lancer,
          icon: const IconeIa(size: 18),
          label: const Text('Lancer la relecture'),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Checkbox(
            value: Reglages.instance.conserverAnalyses,
            onChanged: (v) => Reglages.instance.modifier((r) => r.conserverAnalyses = v ?? true).then((_) => setState(() {})),
          ),
          const Text('Conserver l’analyse (datée)'),
        ]),
      ]),
      if (occupe) ...[
        const SizedBox(height: 12),
        Row(children: [
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text(ia.chargement ? 'Chargement du modèle en mémoire…' : _travail!)),
          TextButton(
            onPressed: () {
              _arret = true;
              ia.arreter();
            },
            child: const Text('Arrêter'),
          ),
        ]),
      ],
      if (_erreur != null)
        Padding(padding: const EdgeInsets.only(top: 12), child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.error))),
      if (derniere != null && !occupe) ...[
        const SizedBox(height: 20),
        Text(derniere.titre, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        VueAnalyse(
          key: ObjectKey(derniere),
          analyse: derniere,
          projet: widget.projet,
          onOuvrirScene: widget.onOuvrirScene,
          onConservation: widget.onConservee,
        ),
      ],
    ]);
  }
}
