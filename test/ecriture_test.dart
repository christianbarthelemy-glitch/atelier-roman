import 'package:atelier_roman/journal.dart';
import 'package:atelier_roman/lecture.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:atelier_roman/scenes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;

void main() {
  test('mots par jour pour tenir l\'échéance', () {
    final o = Objectifs(mots: 1000, echeance: DateTime(2027, 1, 10));
    // Du 1er au 10 janvier compris : 10 jours pour 900 mots.
    expect(motsParJour(total: 100, objectifs: o, aujourdhui: DateTime(2027, 1, 1, 15)), 90);
    expect(motsParJour(total: 1200, objectifs: o, aujourdhui: DateTime(2027, 1, 1)), 0);
    expect(motsParJour(total: 100, objectifs: o, aujourdhui: DateTime(2027, 2, 1)), isNull);
    expect(motsParJour(total: 100, objectifs: Objectifs(mots: 1000)), isNull);
  });

  test("série de jours d'affilée", () {
    final j = <String, Jour>{
      '2027-01-03': (mots: 10, secondes: 0),
      '2027-01-04': (mots: 5, secondes: 0),
      '2027-01-05': (mots: 0, secondes: 60),
    };
    // Rien encore aujourd'hui (le 5) : la série s'arrête hier.
    expect(serieDeJours(j, aujourdhui: DateTime(2027, 1, 5)), 2);
    expect(serieDeJours(j, aujourdhui: DateTime(2027, 1, 4)), 2);
    expect(serieDeJours(j, aujourdhui: DateTime(2027, 1, 7)), 0);
  });

  test('objectifs : lecture et écriture', () {
    final o = Objectifs.lire({'mots': 120000, 'echeance': '2027-06-30', 'seance': 1000});
    expect(o.versJson(), {'mots': 120000, 'echeance': '2027-06-30', 'seance': 1000});
    expect(Objectifs().versJson(), isEmpty);
  });

  test('statut des scènes, ancien « Brouillon » compris', () {
    final d = statutsParDefaut;
    expect(StatutScene.depuis('Brouillon'), d[1]);
    expect(StatutScene.depuis('révisé'), d[2]);
    expect(StatutScene.depuis('a ecrire'), d[0]);
    expect(StatutScene.depuis(null, mots: 0), d[0]);
    expect(StatutScene.depuis(null, mots: 12), d[1]);
    expect(StatutScene.depuis(d[4].libelle), d[4]);
    final inconnu = StatutScene.depuis('Abandonnée');
    expect(inconnu.horsListe, isTrue);
    expect(inconnu.libelle, 'Abandonnée');
    expect(etiquettesDe({'etiquettes': ['intrigue', ' ', 'flash-back']}), ['intrigue', 'flash-back']);
  });

  test('statuts : JSON (couleur, anciens noms)', () {
    final s = StatutScene.depuisJson({'libelle': 'Deuxième jet', 'couleur': '#1e88e5', 'anciens': ['Révisé']})!;
    expect(s.couleur, const Color(0xFF1E88E5));
    expect(s.versJson(), {'libelle': 'Deuxième jet', 'couleur': '#1e88e5', 'anciens': ['Révisé']});
    expect(StatutScene.depuisJson({'libelle': ' '}), isNull);
    expect(cleStatut('  À   Écrire '), 'a ecrire');
  });

  test('phonèmes Piper : propositions, ponctuation et phrases', () {
    final vus = <String>[];
    final p = phonemesPiper("« Bonjour, dit-elle. » Viens-tu ? Oui", (c) {
      vus.add(c);
      return 'X$c-\n';
    });
    expect(vus, ['Bonjour', 'dit-elle', 'Viens-tu', 'Oui']);
    expect(p, ['XBonjour, Xditelle.', 'XVienstu?', 'XOui.']);
  });

  test('paragraphes à lire depuis le curseur', () {
    const t = 'Premier paragraphe.\n\nDeuxième paragraphe.\n***';
    expect(paragraphesALire(t), [(0, 'Premier paragraphe.'), (21, 'Deuxième paragraphe.')]);
    expect(paragraphesALire(t, depuis: 30), [(30, 'paragraphe.')]);
  });

  test('titre du chapitre en tête de l\'éditeur', () {
    expect(enteteChapitre(3, 'Le tronc de droite', 'titre'), 'Le tronc de droite');
    expect(enteteChapitre(3, 'Le tronc de droite', 'numero_titre'), 'Chapitre 3. Le tronc de droite');
    expect(enteteChapitre(3, ' ', 'titre'), 'Chapitre 3');
  });
}
