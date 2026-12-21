import 'package:atelier_roman/commentaires.dart';
import 'package:atelier_roman/orthographe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('commentaires : lecture, écriture, place du passage', () {
    final meta = <String, dynamic>{};
    final c = Commentaire(id: '1', extrait: 'le port', texte: 'trop vague', position: 30);
    poserCommentaires(meta, [c]);
    final lus = commentairesDe(meta);
    expect(lus.single.texte, 'trop vague');
    expect(lus.single.fait, isFalse);
    const t = 'Elle voit le port. Plus tard, le port est vide.';
    expect(placeDuCommentaire(t, lus.single), 30);
    expect(placeDuCommentaire('Rien ici.', lus.single), isNull);
    poserCommentaires(meta, []);
    expect(meta.containsKey('commentaires'), isFalse);
  });

  test('commentaires : couleur lue, écrite, et ancienne sans couleur', () {
    final meta = <String, dynamic>{};
    poserCommentaires(meta, [
      Commentaire(id: '1', extrait: 'a', texte: 'x', couleur: 0x1E88E5),
      Commentaire(id: '2', extrait: 'b', texte: 'y'),
    ]);
    expect((meta['commentaires'] as List).first['couleur'], '#1e88e5');
    expect((meta['commentaires'] as List).last.containsKey('couleur'), isFalse);
    final lus = commentairesDe(meta);
    expect(lus.first.rvb, 0x1E88E5);
    expect(lus.last.couleur, isNull);
    expect(lus.last.rvb, couleurCommentaireParDefaut);
  });

  test('palette : lecture et écriture', () {
    final c = CouleurCommentaire.depuisJson({'libelle': 'Idée', 'couleur': '#1E88E5'})!;
    expect(c.rvb, 0x1E88E5);
    expect(c.versJson(), {'libelle': 'Idée', 'couleur': '#1e88e5'});
    expect(CouleurCommentaire.depuisJson({'libelle': 'x', 'couleur': 'bleu'}), isNull);
  });

  test('marquage : chaque commentaire surligné de sa couleur', () {
    expect(couleurMarqueCommentaire(marqueCommentaire(0xE53935)), 0xE53935);
    expect(couleurMarqueCommentaire('#fe0001'), isNull);
    expect(estMarque(marqueCommentaire(0x43A047)), isTrue);
    final doc = [
      {'insert': 'Le port est vide.\n'},
    ];
    final ops = calculerMarquage(doc, const [], const [], const [], null, const [], const [], [(0, 2, 0xFFB300), (3, 4, 0x1E88E5)]);
    expect(ops, [
      {'retain': 2, 'attributes': {'color': '#fcffb300'}},
      {'retain': 1},
      {'retain': 4, 'attributes': {'color': '#fc1e88e5'}},
    ]);
  });
}
