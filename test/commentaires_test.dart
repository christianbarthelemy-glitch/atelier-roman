import 'package:atelier_roman/commentaires.dart';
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
}
