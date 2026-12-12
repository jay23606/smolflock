import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:smolflock/smolflock.dart';
import 'package:smolflock/src/pipe.dart';
import 'package:smolflock/src/secure_channel.dart';
import 'package:test/test.dart';

/// Connects two sockets through a relay that sees and may change the bytes
/// the dialer sends.
Future<(Socket, Socket)> _connect({
  Uint8List Function(Uint8List data)? onDialerData,
}) async {
  final server = await ServerSocket.bind('127.0.0.1', 0);
  final relay = await ServerSocket.bind('127.0.0.1', 0);
  final accepted = server.first;
  relay.first.then((a) async {
    final b = await Socket.connect('127.0.0.1', server.port);
    a.listen((d) => b.add(onDialerData?.call(d) ?? d), onDone: b.destroy);
    b.listen(a.add, onDone: a.destroy);
  }).ignore();
  // The caller owns it.
  // ignore: close_sinks
  final dialer = await Socket.connect('127.0.0.1', relay.port);
  return (dialer, await accepted);
}

Future<(SecureChannel, SecureChannel)> _pair(
  FlockKey a,
  FlockKey b, {
  Uint8List Function(Uint8List data)? onDialerData,
}) async {
  final (x, y) = await _connect(onDialerData: onDialerData);
  return (
    SecureChannel.dial(SocketPipe(x), a),
    SecureChannel.accept(SocketPipe(y), b),
  ).wait;
}

void main() {
  late FlockKey key;
  setUp(() async => key = await FlockKey.generate());

  test('delivers messages in order, both ways, at any size', () async {
    final (a, b) = await _pair(key, key);
    final big = 'ঝাঁক 🐦 ' * 50000;
    for (var i = 0; i < 20; i++) {
      unawaited(a.send({'n': i, 'text': i == 10 ? big : ''}));
    }
    final got = await b.messages.take(20).toList();
    expect([for (final m in got) m['n']], List.generate(20, (i) => i));
    expect(got[10]['text'], big);

    final (c, d) = await _pair(key, key);
    unawaited(d.send({'hello': 1}));
    expect(await c.messages.first, {'hello': 1});
  });

  test('a device with another join code cannot read anything', () async {
    final (a, b) = await _pair(key, await FlockKey.generate());
    unawaited(a.send({'secret': 1}));
    await expectLater(b.messages.first, throwsA(isA<WrongFlockException>()));
  });

  test('nothing readable crosses the network', () async {
    final seen = BytesBuilder();
    final (a, b) = await _pair(
      key,
      key,
      onDialerData: (d) {
        seen.add(d);
        return d;
      },
    );
    unawaited(a.send({'prompt': 'my private diary'}));
    expect(await b.messages.first, {'prompt': 'my private diary'});
    final text = String.fromCharCodes(seen.takeBytes());
    expect(text, isNot(contains('diary')));
    expect(text, isNot(contains('prompt')));
    expect(text, isNot(contains(key.joinCode)));
  });

  test('a changed message is refused', () async {
    var handshakeDone = false;
    final (a, b) = await _pair(
      key,
      key,
      onDialerData: (d) {
        if (!handshakeDone) return d;
        return Uint8List.fromList(d)..last ^= 1;
      },
    );
    handshakeDone = true;
    unawaited(a.send({'pay': 10}));
    await expectLater(b.messages.first, throwsA(isA<WrongFlockException>()));
  });

  test('a replayed message is refused', () async {
    var handshakeDone = false;
    final (a, b) = await _pair(
      key,
      key,
      onDialerData: (d) => handshakeDone ? Uint8List.fromList([...d, ...d]) : d,
    );
    handshakeDone = true;
    // One small message, so it crosses the relay in one piece.
    unawaited(a.send({'n': 1}));
    final got = <Object?>[];
    await expectLater(
      b.messages.forEach((m) => got.add(m['n'])),
      throwsA(isA<WrongFlockException>()),
    );
    expect(got, [1]);
  });

  test('a stranger cannot make it reserve memory', () async {
    final (x, y) = await _connect();
    final accepting = SecureChannel.accept(SocketPipe(y), key);
    x.add([0xff, 0xff, 0xff, 0xff]);
    await expectLater(accepting, throwsA(isA<WrongFlockException>()));
    x.destroy();
  });

  test('refuses to send a message that is too large', () async {
    final (a, _) = await _pair(key, key);
    expect(
      () => a.send({'x': 'x' * (SecureChannel.maxMessageBytes + 1)}),
      throwsArgumentError,
    );
  });
}
