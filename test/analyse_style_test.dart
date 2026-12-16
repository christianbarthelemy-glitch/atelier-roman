import 'package:atelier_roman/analyse_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('répétitions proches, sans mots outils ni noms propres', () {
    const texte = 'Alice leva le regard. Son regard se perdit au loin. Alice sourit, et Alice partit.';
    final r = repetitionsDans(texte, 50);
    expect(r.map((e) => e.second.texte), ['regard']);
    expect(repetitionsDans(texte, 1), isEmpty);
    // Pluriel reconnu.
    expect(repetitionsDans('Les vagues battaient. Une vague plus haute.', 10).length, 1);
  });

  test('tics courants et personnels', () {
    final t = ticsCourants.firstWhere((t) => t.libelle == 'sembler');
    expect(occurrencesTic('Il semblait las. Elle sembla sourire. Le semblant.', t).length, 2);
    final c = ticsCourants.firstWhere((t) => t.libelle.startsWith('c’était'));
    expect(occurrencesTic("C'était beau, c’était tard.", c).length, 2);
    final perso = ticsPersonnels(['en effet', "d'ailleurs"]);
    expect(occurrencesTic("En effet, d’ailleurs, en effet.", perso[0]).length, 2);
    expect(occurrencesTic("En effet, d’ailleurs.", perso[1]).length, 1);
  });

  test('adverbes en -ment', () {
    expect(estAdverbeEnMent('lentement'), isTrue);
    expect(estAdverbeEnMent('prudemment'), isTrue);
    expect(estAdverbeEnMent('vraiment'), isTrue);
    expect(estAdverbeEnMent('moment'), isFalse);
    expect(estAdverbeEnMent('mouvement'), isFalse);
  });

  test('verbes faibles sans les auxiliaires', () {
    expect(verbesFaiblesDe('Il était parti et il avait déjà mangé.'), isEmpty);
    expect(verbesFaiblesDe('Il était triste, il avait froid et fit un pas.'), ['être', 'avoir', 'faire']);
  });

  test('incises', () {
    expect(aUneIncise('— Viens, dit-il.'), isTrue);
    expect(aUneIncise('« Viens » Il tendit la main.'), isTrue);
    expect(aUneIncise('— Viens.'), isFalse);
  });

  test('rapport complet', () {
    const md = 'Il marchait. Il pensait. Il avançait. Elle dormait.\n\n'
        '— Oui.\n\n— Non.\n\n— Si.\n\n'
        'Alors il vit la mer, alors il sut, alors tout changea, alors enfin.\n';
    final r = analyserStyle([const SceneAAnalyser('s.md', 'Scène', md)], const ParametresStyle(repliques: 3, phraseLongue: 12));
    expect(r.debuts.single.message, contains('3 phrases'));
    expect(r.incises.single.passage!.extrait, contains('Oui'));
    expect(r.longues.length, 1);
    expect(r.ticsExcessifs.map((t) => t.tic.libelle), contains('alors'));
    expect(r.resume[categorieIncises], 1);
  });

  test('plages pour l’éditeur', () {
    final p = plagesStyle('Le regard, un regard. Bref.', const ParametresStyle(ticsPerso: ['bref']));
    expect(p.repetitions, [(3, 6), (14, 6)]);
    expect(p.tics, [(22, 4)]);
  });
}
