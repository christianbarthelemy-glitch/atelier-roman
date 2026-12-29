// Dernière position dans chaque roman, sur cet appareil : l'élément ouvert (scène,
// fiche…), et pour la dernière scène la place du curseur et du défilement. En
// rouvrant le roman, on retrouve la même scène, à la même ligne.
//
// Fichier `positions.json` du dossier des réglages (non synchronisé : chaque
// appareil a sa propre position).
import 'dart:convert';
import 'dart:io';

import 'reglages.dart';

class PositionRoman {
  PositionRoman({this.genre, this.chemin, this.scene, this.curseur = 0, this.defilement = 0});

  /// Élément ouvert en quittant le roman (nom d'un `Genre` de l'écran du roman) et son chemin.
  String? genre;
  String? chemin;

  /// Dernière scène ouverte, avec la position du curseur (en caractères) et du défilement (en pixels).
  String? scene;
  int curseur;
  double defilement;

  Map<String, dynamic> versJson() => {
        'genre': ?genre,
        'chemin': ?chemin,
        'scene': ?scene,
        'curseur': curseur,
        'defilement': defilement,
      };

  static PositionRoman depuisJson(Map j) => PositionRoman(
        genre: j['genre'] as String?,
        chemin: j['chemin'] as String?,
        scene: j['scene'] as String?,
        curseur: (j['curseur'] as num?)?.toInt() ?? 0,
        defilement: (j['defilement'] as num?)?.toDouble() ?? 0,
      );
}

class Positions {
  Positions._();
  static final Positions instance = Positions._();

  final _romans = <String, PositionRoman>{};
  File? _fichier;

  /// Lu au démarrage de l'application.
  Future<void> charger() async {
    try {
      _fichier = File('${(await Reglages.instance.dossierReglages()).path}${Platform.pathSeparator}positions.json');
      if (!await _fichier!.exists()) return;
      final j = jsonDecode(await _fichier!.readAsString());
      if (j is Map) {
        for (final e in j.entries) {
          if (e.value is Map) _romans['${e.key}'] = PositionRoman.depuisJson(e.value as Map);
        }
      }
    } catch (_) {}
  }

  /// Le roman est reconnu à son dossier. Sur iPad, au nom du dossier seulement : le
  /// chemin complet change à chaque mise à jour de l'application.
  static String _cle(String racine) => Platform.isIOS ? racine.split('/').last : racine;

  PositionRoman? de(String racine) => _romans[_cle(racine)];

  /// Retient l'élément ouvert dans un roman.
  void retenirElement(String racine, String genre, String chemin) {
    final p = _romans.putIfAbsent(_cle(racine), PositionRoman.new);
    p
      ..genre = genre
      ..chemin = chemin;
    _planifier();
  }

  /// Retient la position du curseur et du défilement dans une scène.
  void retenirScene(String racine, String scene, int curseur, double defilement) {
    final p = _romans.putIfAbsent(_cle(racine), PositionRoman.new);
    p
      ..scene = scene
      ..curseur = curseur
      ..defilement = defilement;
    _planifier();
  }

  /// Roman renommé ou supprimé : sa position est oubliée.
  void oublier(String racine) {
    if (_romans.remove(_cle(racine)) != null) _planifier();
  }

  bool _prevu = false;

  /// Plusieurs changements de suite (fermeture de l'éditeur puis du roman) : une seule écriture.
  void _planifier() {
    if (_prevu) return;
    _prevu = true;
    Future.delayed(const Duration(milliseconds: 300), () async {
      _prevu = false;
      await enregistrer();
    });
  }

  Future<void> enregistrer() async {
    final f = _fichier;
    if (f == null) return;
    try {
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode({for (final e in _romans.entries) e.key: e.value.versJson()}), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }
}
