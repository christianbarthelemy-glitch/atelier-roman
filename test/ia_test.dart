import 'package:atelier_roman/ia/assistant.dart';
import 'package:atelier_roman/ia/modeles.dart';
import 'package:atelier_roman/src/rust/api/ia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  InfosMateriel ram(double go) =>
      InfosMateriel(ramTotale: BigInt.from(go * 1e9), ramDisponible: BigInt.from(go * 1e9), coeurs: 8);

  test('compatibilité selon la mémoire', () {
    final standard = modelesConseilles[1];
    expect(evaluer(standard, 4096, ram(16), ['gemma4']).compatibilite, Compatibilite.bonne);
    expect(evaluer(standard, 4096, ram(8), ['gemma4']).compatibilite, Compatibilite.juste);
    expect(evaluer(modelesConseilles[2], 4096, ram(8), ['gemma4']).compatibilite, Compatibilite.insuffisante);
    expect(evaluer(standard, 4096, ram(16), ['llama']).compatibilite, Compatibilite.nonPriseEnCharge);
    // Plus de mémoire de lecture, plus de mémoire nécessaire.
    expect(memoireNecessaire(standard, 32768), greaterThan(memoireNecessaire(standard, 4096)));
  });

  test('paramètres estimés depuis la taille du fichier', () {
    const f = FichierModele(depot: 'x/y', fichier: 'modele-7B-Q4_K_M.gguf', taille: 4000000000);
    expect(f.milliardsDeParametres, closeTo(7, 0.5));
    expect(f.url, 'https://huggingface.co/x/y/resolve/main/modele-7B-Q4_K_M.gguf');
    expect(FichierModele.depuisJson(f.versJson()).cle, f.cle);
  });

  test('découpage des longs textes', () {
    final texte = List.generate(400, (i) => 'Phrase numéro $i du chapitre.').join('\n');
    final morceaux = decouper(texte, 1000);
    expect(morceaux.length, greaterThan(1));
    expect(morceaux.join('\n').replaceAll('\n', '').length, texte.replaceAll('\n', '').length);
    expect(decouper('court', 1000), ['court']);
  });

  test('les synonymes proposés sont nettoyés', () {
    expect(
      lireSynonymes('1. brume\n- « vapeur »\n• nappe de brouillard (plus littéraire)\nBrouillard\n\nbrume\nfrimas.', 'brouillard'),
      ['brume', 'vapeur', 'nappe de brouillard', 'frimas'],
    );
  });

  test('les cinq réglages choisis dans la fenêtre passent dans les consignes', () {
    final o = OptionsIa(style: 'poetique', ton: 'tendu', format: 'dialogue', longueur: 'plus3', imiter: true);
    final ref = consigneReformuler('Il pleut.', options: o).last.contenu;
    expect(ref, contains('poétique'));
    expect(ref, contains('tendu'));
    expect(ref, contains('dialoguée'));
    final dev = consigneDevelopper('Il pleut.', options: o, extraits: 'Mon style à moi.');
    expect(dev.last.contenu, contains('trois fois plus long'));
    expect(dev.last.contenu, contains('dialoguée'));
    expect(dev.first.contenu, contains('Mon style à moi.'));
    final img = consigneDecrireImage(demande: 'décris juste le visage', sujet: 'Alice', options: o).last.contenu;
    expect(img, contains('décris juste le visage'));
    expect(img, contains('« Alice »'));
    expect(img, contains('390 mots'));
    expect(consigneDecrireImage(options: o..longueur = 'moins2').last.contenu, allOf(contains('Décris ce que montre'), contains('70 mots')));
    // Longueur relative au passage : 3× moins long, similaire, 2× plus long.
    final passage = List.filled(30, 'mot').join(' ');
    expect(consigneReformuler(passage, options: o..longueur = 'moins3').last.contenu,
        allOf(contains('trois fois plus court'), contains('environ 10 mots')));
    expect(consigneReformuler(passage, options: o..longueur = 'similaire').last.contenu, contains('même longueur (environ 30 mots)'));
    expect(consigneDevelopper(passage, options: o..longueur = 'plus2').last.contenu,
        allOf(contains('deux fois plus long'), contains('environ 60 mots')));
  });
}
