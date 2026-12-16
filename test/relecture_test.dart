import 'dart:io';

import 'package:atelier_roman/analyse_style.dart';
import 'package:atelier_roman/analyses.dart';
import 'package:atelier_roman/ia/relecture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scenes = [
    SceneAAnalyser('m/01/001-quai.md', 'Le quai', 'Le brouillard montait de l’eau comme une respiration.\n\n— Viens, dit-il.\n'),
    SceneAAnalyser('m/02/001-phare.md', 'Le phare', 'Le phare clignotait au loin, **obstiné**.\n'),
  ];

  test('remarques de l’IA : citation, catégorie et passage retrouvé', () {
    const reponse = 'Voici mes remarques :\n'
        '- [Rythme] Le début traîne un peu (« Le brouillard montait de l\'eau »).\n'
        '* Le phare apparaît sans préparation : « Le phare clignotait au loin, obstiné ».\n'
        '1. Remarque sans citation.\n'
        '- Rien à signaler.\n';
    final r = lireRemarques(reponse, scenes);
    expect(r.length, 3);
    expect(r[0].categorie, 'Rythme');
    expect(r[0].texte, 'Le début traîne un peu');
    expect(r[0].scene, 'm/01/001-quai.md');
    expect(r[0].citation, 'Le brouillard montait de l’eau');
    expect(r[1].scene, 'm/02/001-phare.md');
    expect(r[2].scene, isNull);
  });

  test('historique : conserver, relire, tout supprimer', () async {
    final dossier = await Directory.systemTemp.createTemp('historique');
    final h = Historique(dossier.path);
    final a = Analyse(genre: 'style', titre: 'Style', portee: 'Tout le roman', date: DateTime(2026, 12, 16, 17, 5),
        resume: const {'Répétitions': 4}, remarques: [Remarque(categorie: 'Répétitions', texte: 'x', citation: 'y', scene: 's')]);
    await h.conserver(a);
    a.remarques.first.traitee = true;
    await h.conserver(a);
    final liste = await h.lister();
    expect(liste.length, 1);
    expect(liste.first.remarques.first.traitee, isTrue);
    expect(liste.first.resume['Répétitions'], 4);
    expect(a.enMarkdown('Roman'), contains('[x] x — « y »'));
    await h.toutSupprimer();
    expect(await h.lister(), isEmpty);
    await dossier.delete(recursive: true);
  });
}
