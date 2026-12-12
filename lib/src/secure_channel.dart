import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'flock_key.dart';

/// The other side does not have our join code, or is not SmolFlock at all.
class WrongFlockException implements Exception {
  @override
  String toString() =>
      'WrongFlockException: the other device is not in this flock';
}

/// An encrypted, ordered stream of JSON messages between two devices.
///
/// 1. Each side sends a fresh X25519 public key.
/// 2. Both derive one key per direction with HKDF-SHA256 from the shared
///    secret, the flock's pre-shared key and the two public keys.
/// 3. Every later message is sealed with ChaCha20-Poly1305. The nonce is a
///    counter, so a replayed, reordered or dropped message fails to decrypt.
///
/// A device without the join code derives different keys, so its first message
/// cannot be read and the connection is closed. The full description is in
/// docs/protocol.md. This design has not been audited.
class SecureChannel {
  SecureChannel._(this._socket, this._frames, this._sendKey, this._receiveKey);

  static const _version = 1;
  static const _maxHandshakeBytes = 64;

  /// Large enough for a long document chunk, small enough that one message
  /// cannot fill a phone's memory.
  static const maxMessageBytes = 4 * 1024 * 1024;

  static const handshakeTimeout = Duration(seconds: 5);

  final Socket _socket;
  final StreamIterator<Uint8List> _frames;
  final SecretKey _sendKey;
  final SecretKey _receiveKey;
  final _cipher = Chacha20.poly1305Aead();
  int _sent = 0;
  int _received = 0;
  Future<void> _lastSend = Future.value();
  bool _closed = false;

  String get remote => '${_socket.remoteAddress.address}:${_socket.remotePort}';

  static Future<SecureChannel> dial(Socket socket, FlockKey key) =>
      _handshake(socket, key, dialer: true);

  static Future<SecureChannel> accept(Socket socket, FlockKey key) =>
      _handshake(socket, key, dialer: false);

  static Future<SecureChannel> _handshake(
    Socket socket,
    FlockKey key, {
    required bool dialer,
  }) async {
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
      // Write errors also surface on `done`; the reading side reports them.
      unawaited(socket.done.then((_) {}, onError: (_) {}));
      final limit = _Limit(_maxHandshakeBytes);
      final frames = StreamIterator(_readFrames(socket, limit));
      final x25519 = X25519();
      final pair = await x25519.newKeyPair();
      final mine = Uint8List.fromList((await pair.extractPublicKey()).bytes);
      _writeFrame(socket, Uint8List.fromList([_version, ...mine]));

      if (!await frames.moveNext().timeout(handshakeTimeout)) {
        throw WrongFlockException();
      }
      final hello = frames.current;
      if (hello.length != 33 || hello[0] != _version) {
        throw WrongFlockException();
      }
      final theirs = Uint8List.sublistView(hello, 1);
      final shared = await x25519.sharedSecretKey(
        keyPair: pair,
        remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519),
      );
      final transcript = await Sha256().hash([
        ...'smolflock/1'.codeUnits,
        ...dialer ? mine : theirs,
        ...dialer ? theirs : mine,
      ]);
      final keys =
          await (await Hkdf(hmac: Hmac.sha256(), outputLength: 64).deriveKey(
            secretKey: shared,
            nonce: key.psk,
            info: transcript.bytes,
          )).extractBytes();
      final dialerKey = SecretKey(keys.sublist(0, 32));
      final accepterKey = SecretKey(keys.sublist(32));
      limit.bytes = maxMessageBytes + 16;
      return SecureChannel._(
        socket,
        frames,
        dialer ? dialerKey : accepterKey,
        dialer ? accepterKey : dialerKey,
      );
    } catch (_) {
      socket.destroy();
      rethrow;
    }
  }

  /// Messages from the other side, in order. Ends when the connection does.
  ///
  /// Throws [WrongFlockException] if a message cannot be decrypted.
  Stream<Map<String, Object?>> get messages async* {
    try {
      while (await _frames.moveNext()) {
        final frame = _frames.current;
        if (frame.length < 16) throw WrongFlockException();
        final List<int> clear;
        try {
          clear = await _cipher.decrypt(
            SecretBox(
              Uint8List.sublistView(frame, 0, frame.length - 16),
              nonce: _nonce(_received++),
              mac: Mac(Uint8List.sublistView(frame, frame.length - 16)),
            ),
            secretKey: _receiveKey,
          );
        } on SecretBoxAuthenticationError {
          throw WrongFlockException();
        }
        final decoded = jsonDecode(utf8.decode(clear));
        if (decoded is! Map<String, Object?>) {
          throw const FormatException('A message must be a JSON object.');
        }
        yield decoded;
      }
    } on SocketException {
      // The device left; to the reader that is simply the end.
    } finally {
      close();
    }
  }

  /// Sends one message. Messages arrive in the order of the calls.
  ///
  /// Throws [ArgumentError] if the message is too large to send.
  Future<void> send(Map<String, Object?> message) {
    final clear = utf8.encode(jsonEncode(message));
    if (clear.length > maxMessageBytes) {
      throw ArgumentError(
        'The message is ${clear.length} bytes; the limit is $maxMessageBytes.',
      );
    }
    return _lastSend = _lastSend.then((_) async {
      if (_closed) return;
      final box = await _cipher.encrypt(
        clear,
        secretKey: _sendKey,
        nonce: _nonce(_sent++),
      );
      if (_closed) return;
      _writeFrame(
        _socket,
        (BytesBuilder(copy: false)
              ..add(box.cipherText)
              ..add(box.mac.bytes))
            .takeBytes(),
      );
    });
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _socket.destroy();
  }

  static Uint8List _nonce(int counter) =>
      Uint8List(12)..buffer.asByteData().setUint64(4, counter);

  static void _writeFrame(Socket socket, Uint8List payload) {
    // In one piece, so that a small message is also one packet.
    final frame = Uint8List(4 + payload.length)
      ..buffer.asByteData().setUint32(0, payload.length)
      ..setAll(4, payload);
    try {
      socket.add(frame);
    } on StateError {
      // Already closed; the reading side reports it.
    }
  }

  static Stream<Uint8List> _readFrames(
    Stream<Uint8List> source,
    _Limit limit,
  ) async* {
    final buffer = BytesBuilder(copy: false);
    int? need;
    await for (final data in source) {
      buffer.add(data);
      while (buffer.length >= (need ?? 4)) {
        final bytes = buffer.takeBytes();
        final size = need ?? 4;
        final head = Uint8List.sublistView(bytes, 0, size);
        if (bytes.length > size) buffer.add(Uint8List.sublistView(bytes, size));
        if (need == null) {
          need = head.buffer.asByteData(head.offsetInBytes, 4).getUint32(0);
          if (need > limit.bytes) throw WrongFlockException();
        } else {
          need = null;
          yield head;
        }
      }
    }
  }
}

class _Limit {
  _Limit(this.bytes);
  int bytes;
}
