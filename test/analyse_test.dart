import 'package:atelier_roman/analyse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('répartit dialogues, action, narration et description', () {
    const md = '— Tu viens ? demanda-t-elle.\n\n'
        'Il se leva. La porte claqua.\n\n'
        'Le vent soufflait depuis la mer et faisait trembler les vitres de la vieille maison.\n\n'
        "Le brouillard montait lentement de l'eau grise comme une respiration lourde, enveloppant les quais, "
        'les grues immobiles et les silhouettes pressées des dockers qui rentraient chez eux.\n\n'
        'Elle murmura « je reste ici » et se tut.\n\n'
        '![Alice](medias/a.png){fiche=fiches/personnages/a.md}\n';
    final r = analyserTexte(md);
    expect(r.mots[Categorie.dialogues], 3 + 3);
    expect(r.mots[Categorie.action], 3 + 3 + 5);
    expect(r.mots[Categorie.narration], 15);
    expect(r.mots[Categorie.description], 27);
    expect(r.signes[Categorie.dialogues], greaterThan(0));
  });

  test('retire les marques Markdown', () {
    expect(texteBrut('## **Un** <u>titre</u> ~~barré~~ {align=center}'), 'Un titre barré');
  });
}
