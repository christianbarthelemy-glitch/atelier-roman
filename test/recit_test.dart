import 'package:atelier_roman/export/formats.dart';
import 'package:atelier_roman/export/livre.dart';
import 'package:atelier_roman/ia/fiches_ia.dart';
import 'package:atelier_roman/recit.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:atelier_roman/src/rust/api/projet.dart';
import 'package:flutter_test/flutter_test.dart';

ChapitreInfo _ch(String c, {bool hors = false, int mots = 10}) => ChapitreInfo(
      chemin: c,
      titre: c,
      scenes: [SceneInfo(chemin: '$c/001.md', titre: 's', etiquettes: const [], mots: mots)],
      horsRecit: hors,
    );

void main() {
  test('pages hors récit : ni numérotées, ni comptées', () {
    final p = ProjetInfo(racine: '/r', titre: 'T', livres: const [], typesFiches: const [], chapitres: [
      _ch('avertissement', hors: true, mots: 50),
      _ch('un'),
      _ch('deux'),
      _ch('remerciements', hors: true, mots: 30),
    ]);
    expect(p.numeroDe(p.chapitres[0]), 0);
    expect(p.numeroDe(p.chapitres[1]), 1);
    expect(p.numeroDe(p.chapitres[2]), 2);
    expect(p.motsDuRecit, 20);
    expect(projetDuRecit(p).chapitres.map((c) => c.chemin), ['un', 'deux']);
    expect(identical(projetDuRecit(p), projetDuRecit(p)), isTrue);
    expect(enteteChapitre(0, 'Avertissement', 'numero_titre'), 'Avertissement');
    expect(p.horsRecit('remerciements/001.md'), isTrue);
  });

  test('repérage IA : doublons et fiches existantes écartés', () {
    const reponse = 'Voici : [{"type": "personnage", "nom": "Marin", "description": "Un pêcheur."},'
        '{"type": "Lieu", "nom": "Le vieux phare", "description": ""},'
        '{"type": "personnage", "nom": "marin", "description": "doublon"},'
        '{"type": "personnage", "nom": "Alice Lebrun", "description": "existe"}]';
    final l = lireReperage(reponse, ['Alice Lebrun']);
    expect(l.map((f) => '${f.type}:${f.nom}'), ['personnage:Marin', 'lieu:Le vieux phare']);
    expect(lireReperage('[]', const []), isEmpty);
    expect(() => lireReperage('rien', const []), throwsA(anything));
  });

  test('export : une page hors récit garde son seul titre', () {
    final livre = Livre(titre: 'T', chapitres: [
      chapitreDepuisScenes(0, 'Avertissement', ['Toute ressemblance…']),
      chapitreDepuisScenes(1, 'Le port', ['Texte.']),
    ]);
    expect(const MiseEnPage().entete(livre.chapitres[0]), (null, 'Avertissement'));
    expect(const MiseEnPage(titres: 'numero').entete(livre.chapitres[0]), (null, 'Avertissement'));
    expect(const MiseEnPage().entete(livre.chapitres[1]), ('Chapitre 1', 'Le port'));
    final md = exporterMarkdown(livre);
    expect(md, contains('## Avertissement'));
    expect(md, contains('## Chapitre 1. Le port'));
  });
}
