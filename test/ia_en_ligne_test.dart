import 'dart:convert';
import 'dart:io';

import 'package:atelier_roman/ia/en_ligne.dart';
import 'package:atelier_roman/reglages.dart';
import 'package:atelier_roman/src/rust/api/ia.dart' show MessageIa;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer serveur;
  final recues = <Map<String, dynamic>>[];

  setUp(() async {
    recues.clear();
    serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    serveur.listen((req) async {
      if (req.uri.path.endsWith('/models')) {
        req.response.write(jsonEncode({
          'data': [
            {'id': 'models/zeta'},
            {'id': 'alpha'},
          ]
        }));
        await req.response.close();
        return;
      }
      final corps = jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>;
      recues.add(corps);
      if (corps['model'] == 'sans-temperature' && corps.containsKey('temperature')) {
        req.response.statusCode = 400;
        req.response.write(jsonEncode({
          'type': 'error',
          'error': {'type': 'invalid_request_error', 'message': '`temperature` is deprecated for this model.'}
        }));
        await req.response.close();
        return;
      }
      if (corps['model'] == 'inconnu') {
        req.response.statusCode = 404;
        req.response.write(jsonEncode({
          'error': {'message': 'model not found'}
        }));
        await req.response.close();
        return;
      }
      req.response.headers.contentType = ContentType('text', 'event-stream');
      if (req.uri.path.endsWith('/messages')) {
        for (final t in ['Bon', 'jour']) {
          req.response.write('event: content_block_delta\ndata: ${jsonEncode({'type': 'content_block_delta', 'delta': {'type': 'text_delta', 'text': t}})}\n\n');
        }
        req.response.write('data: {"type":"message_stop"}\n\n');
      } else {
        for (final t in ['Bon', 'jour']) {
          req.response.write('data: ${jsonEncode({'choices': [{'delta': {'content': t}}]})}\n\n');
        }
        req.response.write('data: [DONE]\n\n');
      }
      await req.response.close();
    });
  });

  tearDown(() => serveur.close(force: true));

  const messages = [
    MessageIa(role: 'system', contenu: 'Consigne'),
    MessageIa(role: 'user', contenu: 'Texte'),
  ];

  test('service compatible OpenAI : flux, liste des modèles, erreurs', () async {
    final r = Reglages.instance;
    r.iaFournisseur = 'autre';
    r.iaUrlEnLigne = {'autre': 'http://127.0.0.1:${serveur.port}/v1/'};
    r.iaModelesEnLigne = {'autre': 'mon-modele'};
    final ia = IaEnLigne.instance;
    expect(await ia.pret(), isTrue); // pas de clé exigée
    expect(await ia.generer(messages).join(), 'Bonjour');
    expect(recues.single['model'], 'mon-modele');
    expect(recues.single['stream'], isTrue);
    expect((recues.single['messages'] as List).first['role'], 'system');
    expect(await ia.listerModeles(), ['alpha', 'zeta']);

    r.iaModelesEnLigne = {'autre': 'inconnu'};
    await expectLater(
      ia.generer(messages).join(),
      throwsA(isA<IaEnLigneException>().having((e) => e.message, 'message', contains('model not found'))),
    );
  });

  test('Anthropic : consigne système à part, image en base64', () async {
    final r = Reglages.instance;
    r.iaFournisseur = 'anthropic';
    r.iaUrlEnLigne = {'anthropic': 'http://127.0.0.1:${serveur.port}/v1'};
    r.iaModelesEnLigne = {};
    final image = File('${Directory.systemTemp.createTempSync().path}/page.png')..writeAsBytesSync([1, 2, 3]);
    expect(await IaEnLigne.instance.generer(messages, image: image.path).join(), 'Bonjour');
    final corps = recues.single;
    expect(corps['model'], 'claude-sonnet-5-5');
    expect(corps['system'], 'Consigne');
    expect(corps.containsKey('temperature'), isFalse); // refusée par les modèles Claude récents
    final contenu = (corps['messages'] as List).single['content'] as List;
    expect(contenu.first['source']['data'], base64Encode([1, 2, 3]));
    expect(contenu.first['source']['media_type'], 'image/png');
  });

  test('modèle qui refuse la température : nouvel essai sans elle, puis plus jamais', () async {
    final r = Reglages.instance;
    r.iaFournisseur = 'autre';
    r.iaUrlEnLigne = {'autre': 'http://127.0.0.1:${serveur.port}/v1'};
    r.iaModelesEnLigne = {'autre': 'sans-temperature'};
    expect(await IaEnLigne.instance.generer(messages).join(), 'Bonjour');
    expect(recues.length, 2);
    expect(recues.last.containsKey('temperature'), isFalse);
    recues.clear();
    expect(await IaEnLigne.instance.generer(messages).join(), 'Bonjour');
    expect(recues.single.containsKey('temperature'), isFalse);
  });
}
