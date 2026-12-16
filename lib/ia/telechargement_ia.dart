// Téléchargements de modèles en cours (ils continuent si l'on quitte les réglages).
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../reglages.dart';
import '../src/rust/api/ia.dart';
import 'modeles.dart';

class TelechargementIa {
  TelechargementIa(this.modele);
  final FichierModele modele;
  int recus = 0;
  int total = 0;
  String? erreur;
  bool fini = false;

  double? get fraction => total > 0 ? recus / total : null;
}

class TelechargementsIa extends ChangeNotifier {
  TelechargementsIa._();
  static final TelechargementsIa instance = TelechargementsIa._();

  final Map<String, TelechargementIa> enCours = {};

  TelechargementIa? de(FichierModele m) => enCours[m.cle];

  /// Modèles téléchargés (d'après les réglages, vérifiés sur le disque).
  Future<List<FichierModele>> installes() async {
    final racine = await dossierModelesIa();
    final liste = <FichierModele>[];
    for (final j in Reglages.instance.iaInstalles) {
      final m = FichierModele.depuisJson(j);
      if (await File(m.chemin(racine)).exists()) liste.add(m);
    }
    return liste;
  }

  Future<bool> estInstalle(FichierModele m) async => File(m.chemin(await dossierModelesIa())).exists();

  Future<void> installer(FichierModele m) async {
    if (enCours.containsKey(m.cle)) return;
    final t = TelechargementIa(m);
    enCours[m.cle] = t;
    notifyListeners();
    final racine = await dossierModelesIa();
    final totalAttendu = m.taille + m.tailleProjection;
    try {
      await for (final a in telechargerModeleIa(
        urlModele: m.url,
        destination: m.chemin(racine),
        urlProjection: m.urlProjection,
        destinationProjection: m.cheminProjection(racine),
      )) {
        if (a.fini) {
          t.erreur = a.erreur;
          break;
        }
        // Les deux fichiers comptent dans une même barre.
        t.recus = a.fichier == 0 ? a.recus.toInt() : m.taille + a.recus.toInt();
        t.total = totalAttendu > 0 ? totalAttendu : a.total.toInt();
        notifyListeners();
      }
    } catch (e) {
      t.erreur = '$e';
    }
    t.fini = true;
    enCours.remove(m.cle);
    if (t.erreur == null) {
      await Reglages.instance.modifier((r) {
        r.iaInstalles = [...r.iaInstalles.where((j) => FichierModele.depuisJson(j).cle != m.cle), m.versJson()];
        r.iaModele ??= m.versJson();
      });
    } else {
      enCours[m.cle] = t; // garde l'erreur affichée
    }
    notifyListeners();
  }

  void annuler() => annulerTelechargementIa();

  void oublierErreur(FichierModele m) {
    enCours.remove(m.cle);
    notifyListeners();
  }

  /// Supprime les fichiers d'un modèle téléchargé (un modèle importé n'est que retiré de la liste).
  Future<void> supprimer(FichierModele m) async {
    final racine = await dossierModelesIa();
    if (!m.local) {
      for (final c in [m.chemin(racine), m.cheminProjection(racine)]) {
        if (c == null) continue;
        for (final f in [File(c), File('$c.partiel')]) {
          if (await f.exists()) await f.delete();
        }
      }
    }
    await Reglages.instance.modifier((r) {
      r.iaInstalles = r.iaInstalles.where((j) => FichierModele.depuisJson(j).cle != m.cle).toList();
      if (r.iaModele != null && FichierModele.depuisJson(r.iaModele!).cle == m.cle) r.iaModele = null;
    });
    notifyListeners();
  }

  /// Ajoute un modèle déjà présent sur l'appareil.
  Future<void> importer(FichierModele m) async {
    await Reglages.instance.modifier((r) {
      r.iaInstalles = [...r.iaInstalles.where((j) => FichierModele.depuisJson(j).cle != m.cle), m.versJson()];
      r.iaModele = m.versJson();
    });
    notifyListeners();
  }
}
