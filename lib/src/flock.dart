import 'dart:async';
import 'dart:io';

import 'discovery.dart';
import 'flock_key.dart';
import 'job.dart';
import 'secure_channel.dart';
import 'worker.dart';

/// The devices this one can ask for help.
///
/// It finds devices on the network, connects to them and reconnects when they
/// come back.
class Flock {
  Flock({
    required this.key,
    this.peers = const [],
    this.discover = true,
    this.discoveryPort = defaultDiscoveryPort,
    Worker? local,
  }) {
    if (local != null) _workers[local.id] = local;
  }

  final FlockKey key;

  /// Devices at known addresses, for networks that block discovery.
  final List<({String host, int port})> peers;
  final bool discover;
  final int discoveryPort;

  static const _retryAfter = Duration(seconds: 2);

  final _workers = <String, Worker>{};
  final _changes = StreamController<void>.broadcast();
  final _dialing = <String>{};
  final _notBefore = <String, DateTime>{};
  final _channels = <SecureChannel>{};
  BeaconListener? _listener;
  Timer? _peerTimer;
  bool _closed = false;

  /// Addresses that answered but do not have our join code.
  final refused = <String>{};

  List<Worker> get workers => [
    for (final worker in _workers.values)
      if (worker.isConnected) worker,
  ];

  /// Fires when a device joins or leaves.
  Stream<void> get changes => _changes.stream;

  Future<void> open() async {
    if (discover) {
      final listener = _listener = BeaconListener(
        tag: key.tag,
        discoveryPort: discoveryPort,
      );
      listener.found.listen((beacon) {
        if (_workers[beacon.id]?.isConnected ?? false) return;
        unawaited(_dial(beacon.address.address, beacon.port, beacon.id));
      });
      await listener.start();
    }
    if (peers.isNotEmpty) {
      void dialAll() {
        for (final peer in peers) {
          unawaited(_dial(peer.host, peer.port, null));
        }
      }

      dialAll();
      _peerTimer = Timer.periodic(_retryAfter, (_) => dialAll());
    }
  }

  /// Connects to a device at a known address, once.
  Future<void> connectTo(String host, int port) async =>
      unawaited(_dial(host, port, null));

  /// Waits until [count] devices are connected or [timeout] has passed.
  Future<void> waitForWorkers(int count, Duration timeout) async {
    if (workers.length >= count) return;
    await changes
        .firstWhere((_) => workers.length >= count, orElse: () {})
        .timeout(timeout, onTimeout: () {});
  }

  Future<void> close() async {
    _closed = true;
    _peerTimer?.cancel();
    await _listener?.stop();
    for (final channel in [..._channels]) {
      channel.close();
    }
    await _changes.close();
  }

  Future<void> _dial(String host, int port, String? id) async {
    final address = '$host:$port';
    // One device can announce itself on several addresses.
    final target = id ?? address;
    if (_closed ||
        _dialing.contains(target) ||
        _workers.values.any(
          (w) => w is RemoteWorker && w.address == address && w.isConnected,
        ) ||
        DateTime.now().isBefore(_notBefore[address] ?? DateTime(0))) {
      return;
    }
    _dialing.add(target);
    SecureChannel? channel;
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 4),
      );
      channel = await SecureChannel.dial(socket, key);
      _channels.add(channel);
      await channel.send({'type': 'hello'});
      final messages = StreamIterator(channel.messages);
      if (!await messages.moveNext().timeout(SecureChannel.handshakeTimeout)) {
        // A device with another join code hangs up on our hello.
        throw WrongFlockException();
      }
      if (messages.current case {
        'type': 'hello',
        'id': final String id,
        'name': final String name,
        'engine': final String engine,
        'slots': final int slots,
      } when slots > 0) {
        if (_closed || (_workers[id]?.isConnected ?? false)) return;
        refused.remove(address);
        final worker = RemoteWorker._(
          channel,
          id: id,
          address: address,
          name: _printable(name),
          engineName: _printable(engine),
          slots: slots.clamp(1, 64),
        );
        _workers[id] = worker;
        _changes.add(null);
        _dialing.remove(target);
        await worker._listen(messages);
        if (!_closed) _changes.add(null);
      }
    } on WrongFlockException {
      refused.add(address);
      _notBefore[address] = DateTime.now().add(const Duration(seconds: 30));
    } on Exception {
      _notBefore[address] = DateTime.now().add(_retryAfter);
    } finally {
      _dialing.remove(target);
      channel?.close();
      _channels.remove(channel);
    }
  }

  /// Names come from other devices and are printed in a terminal.
  static String _printable(String text) {
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f]'), '');
    return clean.length > 40 ? clean.substring(0, 40) : clean;
  }
}

/// Another device in the flock.
class RemoteWorker implements Worker {
  RemoteWorker._(
    this._channel, {
    required this.id,
    required this.address,
    required this.name,
    required this.engineName,
    required this.slots,
  });

  final SecureChannel _channel;
  final String address;
  @override
  final String id;
  @override
  final String name;
  @override
  final String engineName;
  @override
  final int slots;

  bool _connected = true;
  int _next = 0;
  final _waiting =
      <String, ({Completer<Answer> answer, StreamController<void> alive})>{};

  @override
  bool get isConnected => _connected;

  @override
  Attempt start(Job job, {required int seed, required Duration lease}) {
    // Job ids can hold file names, which are nobody else's business.
    final wireId = '${++_next}';
    final waiting = (
      answer: Completer<Answer>(),
      alive: StreamController<void>(),
    );
    if (!_connected) {
      waiting.answer.completeError(WorkerLost());
    } else {
      _channel.send({
        'type': 'job',
        'id': wireId,
        'system': job.system,
        'prompt': job.prompt,
        'max_tokens': job.maxTokens,
        'temperature': job.temperature,
        'seed': seed,
        'lease_ms': lease.inMilliseconds,
      }).ignore();
      // After sending, because a job that is too large throws.
      _waiting[wireId] = waiting;
    }
    return Attempt(
      answer: waiting.answer.future,
      alive: waiting.alive.stream,
      cancel: () {
        if (_waiting.remove(wireId) == null) return;
        _channel.send({'type': 'cancel', 'id': wireId}).ignore();
      },
    );
  }

  Future<void> _listen(StreamIterator<Map<String, Object?>> messages) async {
    try {
      while (await messages.moveNext()) {
        switch (messages.current) {
          case {'type': 'alive', 'id': final String id}:
            _waiting[id]?.alive.add(null);
          case {
            'type': 'answer',
            'id': final String id,
            'text': final String text,
            'tokens': final int tokens,
            'ms': final int ms,
          }:
            _waiting
                .remove(id)
                ?.answer
                .complete(
                  Answer(
                    text,
                    tokens: tokens,
                    elapsed: Duration(milliseconds: ms),
                  ),
                );
          case {
            'type': 'failed',
            'id': final String id,
            'reason': final String reason,
          }:
            _waiting.remove(id)?.answer.completeError(Exception(reason));
          case {'type': 'busy', 'id': final String id}:
            _waiting.remove(id)?.answer.completeError(WorkerBusy());
        }
      }
    } finally {
      _connected = false;
      for (final waiting in [..._waiting.values]) {
        waiting.answer.completeError(WorkerLost());
      }
      _waiting.clear();
    }
  }
}
