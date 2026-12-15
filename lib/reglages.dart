// Réglages du logiciel, enregistrés dans un petit fichier JSON
// (~/.local/share/com.example.atelier_roman/reglages.json sous Linux).
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// Polices proposées pour le texte du roman. Les noms génériques (serif, sans-serif,
/// monospace) existent partout ; les autres sont utilisées si elles sont installées.
const policesProposees = <String, String>{
  'serif': 'Avec empattements (classique)',
  'sans-serif': 'Sans empattements',
  'monospace': 'Machine à écrire',
  'Ubuntu': 'Ubuntu',
  'Noto Serif': 'Noto Serif',
  'Liberation Serif': 'Liberation Serif',
  'DejaVu Serif': 'DejaVu Serif',
  'Georgia': 'Georgia',
};

/// Intervalles de sauvegarde automatique proposés, en secondes (0 = dès que vous faites une pause).
const intervallesSauvegarde = <int, String>{
  0: 'Dès que je fais une pause (1 s)',
  60: 'Toutes les minutes',
  120: 'Toutes les 2 minutes',
  300: 'Toutes les 5 minutes',
  600: 'Toutes les 10 minutes',
  900: 'Toutes les 15 minutes',
  1800: 'Toutes les 30 minutes',
};

class Reglages extends ChangeNotifier {
  Reglages._();
  static final Reglages instance = Reglages._();

  ThemeMode theme = ThemeMode.system;

  /// Couleur du fond autour de la page (null = couleur du thème).
  int? couleurFond;

  /// Couleur de la page d'écriture (null = couleur du thème).
  int? couleurPage;

  String policeTexte = 'serif';
  double tailleTexte = 18;
  double interligne = 1.6;

  /// Agrandissement de l'interface (menus, boutons) : 1 = normal.
  double tailleInterface = 1;

  /// Dossier des romans choisi par l'utilisateur (null = dossier par défaut).
  String? dossierRomans;

  bool sauvegardeAuto = true;
  int intervalleSauvegarde = 0;

  /// Souligne les mots inconnus du dictionnaire.
  bool correcteur = true;

  /// Correcteur de grammaire (Grammalecte).
  bool grammaire = true;

  /// Grammaire : signaler aussi la typographie fine (apostrophe typographique, espaces insécables).
  bool typographie = false;

  /// Moteur de dictée sur Android : « systeme » (reconnaissance d'Android) ou « whisper » (hors ligne).
  /// Sur ordinateur, seule la dictée Whisper existe.
  String moteurDictee = 'systeme';

  /// Modèle Whisper utilisé pour la dictée hors ligne (« small » ou « base »).
  String modeleWhisper = 'small';

  /// Affiche la description et les objectifs du chapitre au-dessus du texte.
  bool donneesChapitreVisibles = true;

  File? _fichier;

  Duration get delaiSauvegarde =>
      intervalleSauvegarde <= 0 ? const Duration(seconds: 1) : Duration(seconds: intervalleSauvegarde);

  Future<void> charger() async {
    try {
      final f = await _fichierReglages();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      theme = ThemeMode.values.firstWhere((t) => t.name == j['theme'], orElse: () => ThemeMode.system);
      couleurFond = j['couleurFond'] as int?;
      couleurPage = j['couleurPage'] as int?;
      policeTexte = (j['policeTexte'] as String?) ?? policeTexte;
      tailleTexte = (j['tailleTexte'] as num?)?.toDouble() ?? tailleTexte;
      interligne = (j['interligne'] as num?)?.toDouble() ?? interligne;
      tailleInterface = (j['tailleInterface'] as num?)?.toDouble() ?? tailleInterface;
      dossierRomans = j['dossierRomans'] as String?;
      sauvegardeAuto = (j['sauvegardeAuto'] as bool?) ?? sauvegardeAuto;
      intervalleSauvegarde = (j['intervalleSauvegarde'] as int?) ?? intervalleSauvegarde;
      donneesChapitreVisibles = (j['donneesChapitreVisibles'] as bool?) ?? donneesChapitreVisibles;
      correcteur = (j['correcteur'] as bool?) ?? correcteur;
      grammaire = (j['grammaire'] as bool?) ?? grammaire;
      typographie = (j['typographie'] as bool?) ?? typographie;
      moteurDictee = (j['moteurDictee'] as String?) ?? moteurDictee;
      modeleWhisper = (j['modeleWhisper'] as String?) ?? modeleWhisper;
    } catch (_) {
      // Fichier abîmé : on garde les valeurs par défaut.
    }
  }

  Map<String, dynamic> versJson() => {
        'theme': theme.name,
        'couleurFond': couleurFond,
        'couleurPage': couleurPage,
        'policeTexte': policeTexte,
        'tailleTexte': tailleTexte,
        'interligne': interligne,
        'tailleInterface': tailleInterface,
        'dossierRomans': dossierRomans,
        'sauvegardeAuto': sauvegardeAuto,
        'intervalleSauvegarde': intervalleSauvegarde,
        'donneesChapitreVisibles': donneesChapitreVisibles,
        'correcteur': correcteur,
        'grammaire': grammaire,
        'typographie': typographie,
        'moteurDictee': moteurDictee,
        'modeleWhisper': modeleWhisper,
      };

  /// Applique une modification, prévient l'interface et enregistre.
  Future<void> modifier(void Function(Reglages r) changement) async {
    changement(this);
    notifyListeners();
    try {
      final f = await _fichierReglages();
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(versJson()), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  Future<File> _fichierReglages() async {
    if (_fichier != null) return _fichier!;
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      final maison = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
      base = '$maison${Platform.pathSeparator}.config${Platform.pathSeparator}atelier-roman';
    }
    return _fichier = File('$base${Platform.pathSeparator}reglages.json');
  }
}
