import 'dart:convert';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

final _job = Job(id: 'a', system: 'Be brief.', prompt: 'Hi', maxTokens: 7);

void main() {
  group('OpenAiEngine', () {
    late HttpServer server;
    late Map<String, Object?> received;
    var status = 200;
    var reply = '';

    setUp(() async {
      status = 200;
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((request) async {
        received =
            jsonDecode(await utf8.decodeStream(request))
                as Map<String, Object?>;
        request.response
          ..statusCode = status
          ..write(reply);
        await request.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    Future<Answer> ask() => OpenAiEngine(
      Uri.parse('http://127.0.0.1:${server.port}/v1/'),
      model: 'tiny',
    ).run(_job, seed: 3, cancel: CancelToken());

    test('asks and reads the answer', () async {
      reply = jsonEncode({
        'choices': [
          {
            'message': {'content': '<think>hmm</think>\nHello '},
          },
        ],
        'usage': {'completion_tokens': 5},
      });
      final answer = await ask();
      expect(answer.text, 'Hello');
      expect(answer.tokens, 5);
      expect(received['model'], 'tiny');
      expect(received['max_tokens'], 7);
      expect(received['seed'], 3);
      expect(received['messages'], hasLength(2));
    });

    test('explains errors', () async {
      reply = 'model not loaded';
      status = 503;
      await expectLater(
        ask(),
        throwsA(
          isA<EngineException>().having((e) => '$e', 'text', contains('503')),
        ),
      );
      status = 200;
      await expectLater(ask(), throwsA(isA<EngineException>()));
      reply = '{"choices": []}';
      await expectLater(ask(), throwsA(isA<EngineException>()));
    });

    test('explains a server that is not running', () async {
      final url = Uri.parse('http://127.0.0.1:${server.port}/v1');
      await server.close(force: true);
      await expectLater(
        OpenAiEngine(url).run(_job, seed: 1, cancel: CancelToken()),
        throwsA(isA<EngineException>()),
      );
    });
  });

  group('CommandEngine', () {
    Future<Answer> sh(String script, {CancelToken? cancel}) => CommandEngine(
      '/bin/sh',
      arguments: ['-c', script],
    ).run(_job, seed: 1, cancel: cancel ?? CancelToken());

    test('sends JSON and reads the output', () async {
      final sent = jsonDecode((await sh('cat')).text) as Map<String, Object?>;
      expect(sent['prompt'], 'Hi');
      expect(sent['max_tokens'], 7);
    });

    test('reports a program that fails or is missing', () async {
      await expectLater(
        sh('echo broken >&2; exit 3'),
        throwsA(
          isA<EngineException>().having(
            (e) => '$e',
            'text',
            contains('broken'),
          ),
        ),
      );
      await expectLater(
        CommandEngine(
          '/no/such/program',
        ).run(_job, seed: 1, cancel: CancelToken()),
        throwsA(isA<EngineException>()),
      );
    });

    test('stops the program when cancelled', () async {
      final cancel = CancelToken();
      final watch = Stopwatch()..start();
      final running = sh('exec sleep 10', cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      cancel.cancel();
      await expectLater(running, throwsA(isA<EngineException>()));
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });
  }, testOn: '!windows');
}
