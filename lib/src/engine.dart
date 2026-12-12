import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'job.dart';

/// Lets the owner of a job stop it early.
class CancelToken {
  final _done = Completer<void>();

  bool get isCancelled => _done.isCompleted;
  Future<void> get whenCancelled => _done.future;

  void cancel() {
    if (!_done.isCompleted) _done.complete();
  }
}

/// The engine could not produce an answer.
class EngineException implements Exception {
  EngineException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Runs a language model on this device.
///
/// Implement this to connect a new runtime.
abstract interface class Engine {
  /// A short name people will recognize, such as `qwen3-4b`.
  String get name;

  /// Answers [job]. [seed] changes on a retry so that the model does not
  /// repeat the same mistake.
  Future<Answer> run(Job job, {required int seed, required CancelToken cancel});
}

/// Any server that speaks the OpenAI chat API: llama.cpp's `llama-server`,
/// Ollama, LM Studio and others.
class OpenAiEngine implements Engine {
  OpenAiEngine(this.baseUrl, {this.model = 'default', this.apiKey});

  /// Up to and including the version, such as `http://localhost:8080/v1`.
  final Uri baseUrl;
  final String model;
  final String? apiKey;

  @override
  String get name => model;

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final client = HttpClient();
    unawaited(cancel.whenCancelled.then((_) => client.close(force: true)));
    final watch = Stopwatch()..start();
    try {
      final base = baseUrl.toString().replaceFirst(RegExp(r'/+$'), '');
      final request = await client.postUrl(Uri.parse('$base/chat/completions'));
      request.headers.contentType = ContentType.json;
      if (apiKey case final key?) {
        request.headers.set('authorization', 'Bearer $key');
      }
      request.write(
        jsonEncode({
          'model': model,
          'messages': [
            if (job.system.isNotEmpty)
              {'role': 'system', 'content': job.system},
            {'role': 'user', 'content': job.prompt},
          ],
          'max_tokens': job.maxTokens,
          'temperature': job.temperature,
          'seed': seed,
        }),
      );
      final response = await request.close();
      final body = await utf8.decodeStream(response);
      if (response.statusCode != 200) {
        throw EngineException(
          'The model server answered ${response.statusCode}: '
          '${body.substring(0, min(200, body.length))}',
        );
      }
      if (jsonDecode(body)
          case {
                'choices': [{'message': {'content': final String text}}, ...],
              } &&
              final Map<String, Object?> json) {
        final tokens = switch (json['usage']) {
          {'completion_tokens': final int n} => n,
          _ => 0,
        };
        return Answer(
          _withoutThinking(text),
          tokens: tokens,
          elapsed: watch.elapsed,
        );
      }
      throw EngineException('The model server sent an answer without text.');
    } on IOException catch (e) {
      throw EngineException(
        cancel.isCancelled ? 'Cancelled' : 'Cannot reach $baseUrl: $e',
      );
    } on FormatException {
      throw EngineException('The model server sent invalid JSON.');
    } finally {
      client.close(force: true);
    }
  }

  /// Reasoning models may include their notes; only the answer is wanted.
  static String _withoutThinking(String text) => text
      .replaceFirst(RegExp(r'^\s*<think>.*?</think>', dotAll: true), '')
      .trim();
}

/// Runs a program for each job: JSON goes in on stdin, the answer comes out
/// on stdout. The simplest way to connect a model with no server.
class CommandEngine implements Engine {
  CommandEngine(this.executable, {this.arguments = const [], String? name})
    : name = name ?? executable.split(Platform.pathSeparator).last;

  final String executable;
  final List<String> arguments;

  @override
  final String name;

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final watch = Stopwatch()..start();
    final Process process;
    try {
      process = await Process.start(executable, arguments);
    } on ProcessException catch (e) {
      throw EngineException('Cannot start $executable: ${e.message}');
    }
    unawaited(cancel.whenCancelled.then((_) => process.kill()));
    // A program may exit without reading its input.
    unawaited(process.stdin.done.then((_) {}, onError: (_) {}));
    process.stdin.write(
      jsonEncode({
        'system': job.system,
        'prompt': job.prompt,
        'max_tokens': job.maxTokens,
        'temperature': job.temperature,
        'seed': seed,
      }),
    );
    unawaited(process.stdin.close().then((_) {}, onError: (_) {}));
    final (out, err, code) = await (
      process.stdout.transform(utf8.decoder).join(),
      process.stderr.transform(utf8.decoder).join(),
      process.exitCode,
    ).wait;
    if (cancel.isCancelled) throw EngineException('Cancelled');
    if (code != 0) {
      throw EngineException('$name stopped with code $code: ${err.trim()}');
    }
    return Answer(out.trim(), elapsed: watch.elapsed);
  }
}

/// Pretends to be a model, for tests and `smolflock demo`. It waits like a
/// real model would but the text means nothing.
class SimulatedEngine implements Engine {
  SimulatedEngine({
    this.name = 'simulated',
    this.delay = const Duration(milliseconds: 400),
    this.badAnswerRate = 0,
    int seed = 1,
  }) : _random = Random(seed);

  @override
  final String name;
  final Duration delay;

  /// How often it gives an empty answer, from 0 to 1.
  final double badAnswerRate;
  final Random _random;

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final wait = delay * (0.8 + _random.nextDouble() * 0.4);
    await Future.any([Future<void>.delayed(wait), cancel.whenCancelled]);
    if (cancel.isCancelled) throw EngineException('Cancelled');
    if (_random.nextDouble() < badAnswerRate) {
      return Answer('', elapsed: wait);
    }
    return Answer('simulated answer to ${job.id}', tokens: 20, elapsed: wait);
  }
}
