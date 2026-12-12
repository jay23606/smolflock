import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'chat.dart';
import 'discovery.dart';
import 'engine.dart';
import 'flock_key.dart';
import 'job.dart';
import 'secure_channel.dart';

String newDeviceId() {
  final random = Random.secure();
  return List.generate(
    8,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Lends this device to the flock: it accepts jobs, runs them on [engine] and
/// sends the answers back.
///
/// A job is only text for the model. Nothing a job contains is ever run as
/// code or opened as a file.
class WorkerServer {
  WorkerServer({
    required this.key,
    required this.engine,
    required this.name,
    this.slots = 1,
    this.port = 0,
    this.announce = true,
    this.discoveryPort = defaultDiscoveryPort,
    this.canWork,
    this.isComputer = true,
    this.log,
  }) : id = newDeviceId();

  final FlockKey key;
  final Engine engine;
  final String name;

  /// How many jobs run at the same time.
  final int slots;
  final int port;
  final bool announce;
  final int discoveryPort;

  /// Asked before each job. A phone can refuse while it is hot or not
  /// charging, and the job goes to another device.
  final bool Function()? canWork;
  final bool isComputer;
  final void Function(String message)? log;
  final String id;

  static const _maxConnections = 32;
  static const _maxTokens = 8192;

  ServerSocket? _server;
  BeaconSender? _beacon;
  final _sockets = <Socket>{};
  final _running = <CancelToken>{};

  int get boundPort => _server!.port;

  Future<void> start() async {
    final server = _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      port,
    );
    server.listen((socket) {
      if (_sockets.length >= _maxConnections) {
        socket.destroy();
        return;
      }
      _sockets.add(socket);
      unawaited(_serve(socket).whenComplete(() => _sockets.remove(socket)));
    });
    if (announce) {
      _beacon = BeaconSender(
        tag: key.tag,
        id: id,
        port: server.port,
        discoveryPort: discoveryPort,
      );
      await _beacon!.start();
    }
  }

  /// Leaves the flock at once. Unfinished jobs go to other devices.
  Future<void> stop() async {
    _beacon?.stop();
    for (final cancel in [..._running]) {
      cancel.cancel();
    }
    for (final socket in [..._sockets]) {
      socket.destroy();
    }
    await _server?.close();
  }

  Future<void> _serve(Socket socket) async {
    final mine = <String, CancelToken>{};
    SecureChannel? channel;
    // Not readable any more once the other side has gone.
    var from = 'a device';
    try {
      from = socket.remoteAddress.address;
      channel = await SecureChannel.accept(socket, key);
      // A stranger can connect but not say hello, so do not wait for long.
      final strangerTimer = Timer(
        SecureChannel.handshakeTimeout,
        socket.destroy,
      );
      var welcomed = false;
      try {
        await for (final message in channel.messages) {
          switch (message) {
            case {'type': 'hello'} when !welcomed:
              welcomed = true;
              strangerTimer.cancel();
              await channel.send({
                'type': 'hello',
                'id': id,
                'name': name,
                'engine': engine.name,
                'slots': slots,
                'computer': isComputer,
                if (engine case final ChatEngine e) ...{
                  'chat': true,
                  'model_bytes': e.modelBytes,
                },
              });
            case {
                  'type': 'job',
                  'id': final String jobId,
                  'system': final String system,
                  'prompt': final String prompt,
                  'max_tokens': final int maxTokens,
                  'temperature': final num temperature,
                  'seed': final int seed,
                  'lease_ms': final int leaseMs,
                }
                when welcomed && !mine.containsKey(jobId):
              if (_running.length >= slots || !(canWork?.call() ?? true)) {
                await channel.send({'type': 'busy', 'id': jobId});
                continue;
              }
              final cancel = mine[jobId] = CancelToken();
              _running.add(cancel);
              final job = Job(
                id: jobId,
                system: system,
                prompt: prompt,
                maxTokens: maxTokens.clamp(1, _maxTokens),
                temperature: temperature.toDouble().clamp(0, 2),
              );
              unawaited(
                _run(channel, job, seed, leaseMs, cancel).whenComplete(() {
                  _running.remove(cancel);
                  mine.remove(jobId);
                }),
              );
            case {
                  'type': 'chat',
                  'id': final String chatId,
                  'messages': final List<Object?> messages,
                  'max_tokens': final int maxTokens,
                  'temperature': final num temperature,
                  'lease_ms': final int leaseMs,
                }
                when welcomed && !mine.containsKey(chatId):
              if (engine is! ChatEngine ||
                  _running.length >= slots ||
                  !(canWork?.call() ?? true)) {
                await channel.send({'type': 'busy', 'id': chatId});
                continue;
              }
              final cancel = mine[chatId] = CancelToken();
              _running.add(cancel);
              final request = ChatRequest(
                [for (final m in messages) ChatMessage.fromJson(m)],
                maxTokens: maxTokens.clamp(1, _maxTokens),
                temperature: temperature.toDouble().clamp(0, 2),
              );
              unawaited(
                _chat(channel, chatId, request, leaseMs, cancel).whenComplete(
                  () {
                    _running.remove(cancel);
                    mine.remove(chatId);
                  },
                ),
              );
            case {'type': 'cancel', 'id': final String jobId}:
              mine[jobId]?.cancel();
          }
        }
      } finally {
        strangerTimer.cancel();
      }
    } on WrongFlockException {
      log?.call('Refused $from: wrong join code');
    } on TimeoutException {
      // Connected but never spoke.
    } on SocketException {
      // Left during the handshake.
    } on FormatException {
      log?.call('Closed a connection that sent an unreadable message');
    } finally {
      for (final cancel in [...mine.values]) {
        cancel.cancel();
      }
      channel?.close();
      socket.destroy();
    }
  }

  /// Writes one answer of a conversation and sends it while it grows.
  Future<void> _chat(
    SecureChannel channel,
    String id,
    ChatRequest request,
    int leaseMs,
    CancelToken cancel,
  ) => _report(channel, id, leaseMs, cancel, 'chat', () async {
    // Several words per message: one message per word would cost a phone more
    // than the words are worth.
    final waiting = StringBuffer();
    void flush() {
      if (waiting.isEmpty) return;
      unawaited(
        channel.send({'type': 'text', 'id': id, 'text': waiting.toString()}),
      );
      waiting.clear();
    }

    final timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      flush();
    });
    try {
      await for (final text in (engine as ChatEngine).chat(
        request,
        cancel: cancel,
      )) {
        if (cancel.isCancelled) return;
        waiting.write(text);
      }
    } finally {
      timer.cancel();
    }
    if (cancel.isCancelled) return;
    flush();
    await channel.send({'type': 'end', 'id': id});
  });

  Future<void> _run(
    SecureChannel channel,
    Job job,
    int seed,
    int leaseMs,
    CancelToken cancel,
  ) => _report(channel, job.id, leaseMs, cancel, 'job', () async {
    final answer = await engine.run(job, seed: seed, cancel: cancel);
    if (cancel.isCancelled) return;
    await channel.send({
      'type': 'answer',
      'id': job.id,
      'text': answer.text,
      'tokens': answer.tokens,
      'ms': answer.elapsed.inMilliseconds,
    });
  });

  /// Runs [work] and tells the asker that this device is alive, or why the work
  /// failed.
  Future<void> _report(
    SecureChannel channel,
    String id,
    int leaseMs,
    CancelToken cancel,
    String what,
    Future<void> Function() work,
  ) async {
    log?.call('Working on $what $id');
    // Tells the asker that this device is still here and still busy.
    final alive = Timer.periodic(
      Duration(milliseconds: max(50, leaseMs ~/ 3)),
      (_) => unawaited(channel.send({'type': 'alive', 'id': id})),
    );
    try {
      await work();
    } catch (e) {
      // Whatever an engine throws, the asker must hear that the job failed.
      if (cancel.isCancelled) return;
      log?.call('Could not finish $what $id: $e');
      final reason = '$e';
      await channel.send({
        'type': 'failed',
        'id': id,
        'reason': reason.substring(0, min(500, reason.length)),
      });
    } finally {
      alive.cancel();
    }
  }
}
