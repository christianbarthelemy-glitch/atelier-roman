import 'dart:convert';
import 'dart:io';

import 'package:atelier_roman/polices.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("réglages d'impression propres au roman, rangés dans son dossier", () async {
    final r = Reglages.instance;
    final dossier = await Directory.systemTemp.createTemp('roman');
    final fichier = File(Reglages.fichierImpression(dossier.path));
    r.impressionApp.policeLivre = 'Georgia';
    r.impressionApp.lettrine = false;

    // Roman sans réglages : il reçoit une copie de ceux de l'application.
    await r.ouvrirRoman(dossier.path);
    expect(await fichier.exists(), isTrue);
    expect(r.policeLivre, 'Georgia');

    // Les modifications portent sur le roman ouvert, pas sur l'application.
    r.lettrine = true;
    r.policeLivre = 'Ubuntu';
    expect(r.impressionApp.lettrine, isFalse);
    expect(r.impressionApp.policeLivre, 'Georgia');

    // Fichier modifié par un autre appareil (synchronisation) : relu.
    fichier.writeAsStringSync(jsonEncode({...r.impression.versJson(), 'titresChapitre': 'titre', 'lettrine': true}));
    await r.ouvrirRoman(dossier.path);
    expect(r.titresChapitre, 'titre');
    expect(r.lettrine, isTrue);

    // Reprendre ceux de l'application.
    await r.reprendreImpressionApp();
    expect(r.lettrine, isFalse);
    expect(jsonDecode(fichier.readAsStringSync())['lettrine'], isFalse);

    // Retour à l'accueil : ceux de l'application.
    r.lettrine = true;
    r.fermerRoman(dossier.path);
    expect(r.impressionRoman, isNull);
    expect(r.lettrine, isFalse);
    await dossier.delete(recursive: true);
  });

  test('polices génériques toujours disponibles, police de secours sinon', () async {
    final p = PolicesInstallees.instance;
    await p.charger();
    expect(p.installee('serif'), isTrue);
    expect(p.pourAfficher('sans-serif'), 'sans-serif');
    if (Platform.isLinux && p.installee('Police Qui N Existe Pas') != null) {
      expect(p.pourAfficher('Police Qui N Existe Pas'), policeDeSecours);
    }
  });
}
