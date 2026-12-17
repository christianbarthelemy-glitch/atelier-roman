// Ce qui reste à enregistrer et à envoyer.
//
// Deux indicateurs :
// - « à enregistrer » : un écran (scène, fiche, description de chapitre) a des
//   modifications pas encore écrites sur l'appareil (sauvegarde automatique
//   espacée, ou désactivée) ;
// - « à envoyer » : des fichiers ont changé sur l'appareil depuis la dernière
//   synchronisation réussie avec le cloud.
//
// Ils servent à la sortie de l'application : question « Enregistrer avant de
// quitter ? » sur ordinateur, enregistrement et synchronisation en arrière-plan
// sur Android.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'stockage.dart';
import 'synchro.dart';

class Modifications extends ChangeNotifier {
  Modifications._();
  static final Modifications instance = Modifications._();

  /// Écrans qui ont des modifications non écrites, avec de quoi les enregistrer.
  final Map<Object, Future<void> Function()> _aEnregistrer = {};

  bool _aEnvoyer = false;

  /// Vrai si un écran a des modifications pas encore enregistrées sur l'appareil.
  bool get aEnregistrer => _aEnregistrer.isNotEmpty;

  /// Vrai si des enregistrements ont eu lieu depuis la dernière synchronisation
  /// (pendant cette session). [verifierAEnvoyer] regarde aussi les fichiers.
  bool get aEnvoyer => _aEnvoyer;

  /// Un écran signale une modification, et comment l'enregistrer.
  void modifie(Object source, Future<void> Function() enregistrer) {
    final nouveau = !_aEnregistrer.containsKey(source);
    _aEnregistrer[source] = enregistrer;
    if (nouveau) notifyListeners();
  }

  /// Un écran a écrit ses modifications sur l'appareil.
  void enregistre(Object source) {
    _aEnregistrer.remove(source);
    _aEnvoyer = true;
    notifyListeners();
  }

  /// Un écran est fermé sans rien à enregistrer.
  void oublier(Object source) {
    if (_aEnregistrer.remove(source) != null) notifyListeners();
  }

  /// Une écriture faite directement (notes, chronologie…).
  void ecriture() {
    if (_aEnvoyer) return;
    _aEnvoyer = true;
    notifyListeners();
  }

  /// Après une synchronisation réussie.
  void synchronise() {
    _aEnvoyer = false;
    notifyListeners();
  }

  /// Enregistre tout ce qui attend, puis attend les écritures en cours.
  Future<void> toutEnregistrer() async {
    for (final enregistrer in [..._aEnregistrer.values]) {
      try {
        await enregistrer();
      } catch (_) {}
    }
    await enregistrementsTermines();
  }

  /// Vrai si des fichiers du dossier des romans ont changé depuis la dernière
  /// synchronisation (date du fichier d'état écrit à chaque synchronisation).
  Future<bool> verifierAEnvoyer() async {
    if (!Synchro.instance.configuree) return false;
    if (_aEnvoyer) return true;
    final racine = await dossierRomans();
    final etat = File('${racine.path}${Platform.pathSeparator}.synchro${Platform.pathSeparator}etat.json');
    if (!await etat.exists()) return true;
    final reference = await etat.lastModified();
    // Mêmes fichiers que la synchronisation : ni cachés (.cache, .synchro…), ni temporaires.
    bool ignore(String nom) => nom.startsWith('.') || nom.endsWith('.tmp') || nom.endsWith('~');
    Future<bool> parcourir(Directory d) async {
      await for (final e in d.list(followLinks: false)) {
        if (ignore(e.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => ''))) continue;
        if (e is Directory) {
          if (await parcourir(e)) return true;
        } else if (e is File && (await e.lastModified()).isAfter(reference)) {
          return true;
        }
      }
      return false;
    }

    try {
      if (await parcourir(racine)) {
        _aEnvoyer = true;
        return true;
      }
    } catch (_) {}
    return false;
  }
}
