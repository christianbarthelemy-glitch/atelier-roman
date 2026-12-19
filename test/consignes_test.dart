import 'dart:convert';
import 'dart:io';

import 'package:atelier_roman/ia/assistant.dart';
import 'package:atelier_roman/ia/consignes.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:atelier_roman/stockage.dart';
import 'package:atelier_roman/src/rust/api/ia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('consignes');
    dernierDossierRomans = '${tmp.path}/Romans';
    Directory('${tmp.path}/Romans/Roman').createSync(recursive: true);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<List<String>> l(List<MessageIa> m) => [for (final x in m) [x.role, x.contenu]];

  test('les consignes par défaut sont exactement celles de la 0.35', () {
    final attendu = (jsonDecode(File('test/donnees_consignes_035.json').readAsStringSync()) as Map)
        .map((k, v) => MapEntry(k as String, [for (final m in v as List) [for (final x in m as List) x as String]]));
    final o = OptionsIa(style: 'poetique', ton: 'tendu', format: 'dialogue', longueur: 'plus2', imiter: true);
    final o2 = OptionsIa(style: 'simple', ton: 'neutre', format: 'identique', longueur: 'moins2', imiter: false);
    const p = 'Il pleuvait sur le port. Marthe attendait, les mains dans les poches, que le bateau revienne enfin.';
    final r = {
      'ref1': consigneReformuler(p, options: o, extraits: 'Mon style.'),
      'ref2': consigneReformuler(p, options: o2),
      'dev1': consigneDevelopper(p, options: o, avant: 'Avant.', extraits: 'X'),
      'dev2': consigneDevelopper(p, options: o2),
      'img1': consigneDecrireImage(options: o2),
      'img2': consigneDecrireImage(demande: 'le visage', sujet: 'Alice', options: o, extraits: 'E'),
      'cor': consigneCorriger(p),
      'syn': consigneSynonymes('pleuvait', p),
      'res': consigneResumer('T', p, 80),
      'mom': consigneMomentsCles('T', p, 5),
      'aud1': consigneAuditChapitre('T', '', '', p),
      'aud2': consigneAuditChapitre('T', 'd', 'o', p),
      'glob': consigneAuditGlobal('plan'),
      for (final x in Presentation.values) x.name: consignePresentation(x, 'Titre', 'plan'),
      'tra': consigneTranscrire(),
    };
    for (final e in r.entries) {
      expect(l(e.value), attendu[e.key], reason: e.key);
    }
  });

  test('parties facultatives et variables', () {
    expect(remplirConsigne('A[[ {x}]] B', {'x': ''}), 'A B');
    expect(remplirConsigne('A[[ {x}]] B', {'x': 'oui'}), 'A oui B');
    expect(remplirConsigne('[[demande : {d}||par défaut]]', {'d': ''}), 'par défaut');
    expect(remplirConsigne('[[demande : {d}||par défaut]]', {'d': 'visage'}), 'demande : visage');
    // Une variable inconnue reste telle quelle ; une valeur n'est jamais relue comme consigne.
    expect(remplirConsigne('{inconnue} {p}', {'p': '{style} [[x]]'}), '{inconnue} {style} [[x]]');
    expect(variablesDe(const Consigne(systeme: '{a}', demande: '{b} {a}')), ['a', 'b']);
  });

  test('consignes modifiées pour tous les romans puis pour un roman, et rétablies', () async {
    final c = ConsignesIa.instance;
    await Reglages.instance.ouvrirRoman('${tmp.path}/Romans/Roman');
    const app = Consigne(systeme: '', demande: 'Corrige (app) : {passage}');
    const roman = Consigne(systeme: 'Rôle', demande: 'Corrige (roman) : {passage}');
    await c.modifier('corriger', NiveauConsigne.application, app);
    expect(l(consigneCorriger('x')), [['user', 'Corrige (app) : x']]);
    expect(File('${tmp.path}/Romans/_consignes-ia/consignes.json').existsSync(), isTrue);
    await c.modifier('corriger', NiveauConsigne.roman, roman);
    expect(l(consigneCorriger('x')), [['system', 'Rôle'], ['user', 'Corrige (roman) : x']]);
    expect(c.modifiee('corriger', NiveauConsigne.roman), isTrue);
    // Rétablir au niveau du roman : on retrouve celle de tous les romans.
    await c.modifier('corriger', NiveauConsigne.roman, null);
    expect(l(consigneCorriger('x')), [['user', 'Corrige (app) : x']]);
    expect(File('${tmp.path}/Romans/Roman/consignes-ia.json').existsSync(), isFalse);
    // Export, tout rétablir, import.
    final export = c.exporter(NiveauConsigne.application);
    await c.toutRetablir(NiveauConsigne.application);
    expect(consigneCorriger('x').last.contenu, startsWith("Corrige l'orthographe"));
    expect(await c.importer(export, NiveauConsigne.application), 1);
    expect(consigneCorriger('x').last.contenu, 'Corrige (app) : x');
    await c.toutRetablir(NiveauConsigne.application);
    Reglages.instance.fermerRoman();
  });

  test('actions personnelles', () async {
    final c = ConsignesIa.instance;
    await Reglages.instance.ouvrirRoman('${tmp.path}/Romans/Roman');
    final a = ActionPerso(
      id: 'perso-1',
      nom: 'Passer au présent',
      consigne: const Consigne(systeme: '', demande: 'Au présent, style {style}[[ ({format})]] : {passage}'),
    );
    await c.enregistrerAction(a, NiveauConsigne.roman);
    expect(c.actionsPerso.map((a) => a.nom), ['Passer au présent']);
    final o = OptionsIa(style: 'simple', ton: 'neutre', format: 'identique', longueur: 'similaire', imiter: false);
    expect(consigneActionPerso('perso-1', 'Il pleuvait.', options: o).single.contenu, 'Au présent, style simple et direct : Il pleuvait.');
    // L'action reste au roman : fermé, elle disparaît.
    Reglages.instance.fermerRoman();
    expect(c.actionsPerso, isEmpty);
    await Reglages.instance.ouvrirRoman('${tmp.path}/Romans/Roman');
    await c.supprimerAction('perso-1');
    expect(c.actionsPerso, isEmpty);
    Reglages.instance.fermerRoman();
  });

  test('différences mot à mot', () {
    final d = differences('le chat dort', 'le chien dort');
    expect(d.where((x) => x.$2 == -1).map((x) => x.$1).join(), 'chat');
    expect(d.where((x) => x.$2 == 1).map((x) => x.$1).join(), 'chien');
  });
}
