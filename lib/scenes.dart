// Statut et fiche de scène.
//
// - Statut : clé `statut` de l'en-tête de la scène (À écrire, Premier jet,
//   Révisé, Relu, Final). L'ancienne valeur « Brouillon » vaut « Premier jet ».
// - Fiche de scène : champs définis comme ceux des fiches, dans le modèle
//   réservé `_scene.schema.json` (dossier `modeles/` du roman, sinon `_modeles`
//   de l'application, sinon le modèle par défaut ci-dessous). Les valeurs vont
//   dans l'en-tête de la scène. Les étiquettes libres sont dans `etiquettes`.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'modele.dart';
import 'stockage.dart';

/// Identifiant du modèle des champs de scène (fichier `_scene.schema.json`).
const idModeleScene = '_scene';

enum StatutScene {
  aEcrire('À écrire', Color(0xFF9E9E9E)),
  premierJet('Premier jet', Color(0xFFEF8F00)),
  revise('Révisé', Color(0xFF1E88E5)),
  relu('Relu', Color(0xFF8E24AA)),
  final_('Final', Color(0xFF2E7D32));

  const StatutScene(this.libelle, this.couleur);
  final String libelle;
  final Color couleur;

  /// Statut lu dans l'en-tête (sans statut : « À écrire » si la scène est vide,
  /// sinon « Premier jet »).
  static StatutScene depuis(String? texte, {int mots = 0}) {
    final t = (texte ?? '').trim().toLowerCase();
    return switch (t) {
      'à écrire' || 'a ecrire' || 'a écrire' || 'à ecrire' => aEcrire,
      'premier jet' || 'brouillon' => premierJet,
      'révisé' || 'revise' || 'révisée' => revise,
      'relu' || 'relue' => relu,
      'final' || 'finale' || 'terminé' => final_,
      _ => mots == 0 ? aEcrire : premierJet,
    };
  }
}

/// Modèle par défaut des champs de scène.
Map<String, dynamic> modeleSceneParDefaut() => {
      'title': 'Scènes',
      'titleSingular': 'Scène',
      'description': "Champs de la fiche de chaque scène (bouton « Fiche de scène » au-dessus du texte).",
      'type': 'object',
      'properties': {
        'pov': {
          'type': 'string',
          'title': 'Point de vue',
          'description': 'Le personnage par les yeux de qui la scène est racontée.',
          'format': 'fiche',
          'x-type-fiche': 'personnages',
        },
        'but': {'type': 'string', 'title': 'But', 'description': 'Ce que veut le personnage dans cette scène.', 'format': 'textarea'},
        'conflit': {'type': 'string', 'title': 'Conflit', 'description': "Ce qui s'y oppose.", 'format': 'textarea'},
        'issue': {
          'type': 'string',
          'title': 'Issue',
          'description': 'Comment la scène se termine : réussite, échec, rebondissement…',
          'format': 'textarea',
        },
        'jour': {'type': 'string', 'title': "Jour de l'histoire", 'description': 'Par exemple « Jour 3 » ou « Lundi ».'},
      },
      'x-ordre': ['pov', 'but', 'conflit', 'issue', 'jour'],
    };

/// Modèle des champs de scène d'un roman.
Future<Modele> modeleScene(String racine) async {
  final roman = await lireModeles(dossierModelesRoman(racine));
  if (roman[idModeleScene] case final m?) return Modele.depuisCarte(m);
  final appli = await lireModeles(await dossierModelesAppli());
  if (appli[idModeleScene] case final m?) return Modele.depuisCarte(m);
  return Modele.depuisCarte(modeleSceneParDefaut());
}

/// Crée le modèle de scène de l'application s'il n'existe pas encore, pour qu'il
/// apparaisse dans l'onglet « Modèles de fiches ».
Future<void> assurerModeleScene(String dossierModeles) async {
  final f = File('$dossierModeles${Platform.pathSeparator}$idModeleScene.schema.json');
  if (await f.exists()) return;
  try {
    await ecrireModele(dossierModeles, idModeleScene, modeleSceneParDefaut());
  } catch (_) {}
}

/// Étiquettes de l'en-tête d'une scène.
List<String> etiquettesDe(Map<String, dynamic> meta) =>
    [for (final e in (meta['etiquettes'] as List?) ?? const []) if ('$e'.trim().isNotEmpty) '$e'.trim()];
