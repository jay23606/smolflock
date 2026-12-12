import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// The secret that every device in one flock shares.
///
/// People move it between devices as a [joinCode]: 24 random characters
/// (120 bits) plus one check character that catches typing mistakes.
class FlockKey {
  FlockKey._(this._secret, this.joinCode, this.psk, this.tag, this.room);

  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const _secretBytes = 15;

  final Uint8List _secret;

  /// The code to type or scan on another device. Anyone who has it can use
  /// the flock, so treat it like a password.
  final String joinCode;

  /// What the QR code holds. The prefix keeps other apps from mistaking the
  /// code for text, and lets ours ignore unrelated QR codes.
  String get link => '$_scheme$joinCode';

  static const _scheme = 'smolflock:';

  /// Mixed into every connection; see `SecureChannel`.
  final Uint8List psk;

  /// Announced on the network so devices recognize their own flock. It is
  /// derived one way and does not reveal the join code.
  final String tag;

  /// Where the devices of this flock meet on a relay. It is derived one way
  /// too, so a relay cannot learn the join code or the [tag] from it.
  final String room;

  static Future<FlockKey> generate() {
    final random = Random.secure();
    return _fromSecret(
      Uint8List.fromList(
        List.generate(_secretBytes, (_) => random.nextInt(256)),
      ),
    );
  }

  /// Parses a join code or a [link]. Case, spaces and dashes do not matter, and the
  /// look-alikes O, I and L are read as 0, 1 and 1.
  static Future<FlockKey> parse(String code) async {
    final text = code.trim().toLowerCase();
    final clean =
        (text.startsWith(_scheme) ? text.substring(_scheme.length) : text)
            .toUpperCase()
            .replaceAll(RegExp(r'[\s-]'), '')
            .replaceAll('O', '0')
            .replaceAll(RegExp('[IL]'), '1');
    if (clean.length != 25) {
      throw FormatException(
        'A join code has 25 characters, but this one has ${clean.length}.',
      );
    }
    final values = [for (final c in clean.split('')) _alphabet.indexOf(c)];
    if (values.contains(-1)) {
      throw const FormatException(
        'The join code has a character that is never used in one.',
      );
    }
    final secret = Uint8List(_secretBytes);
    var buffer = 0, bits = 0, out = 0;
    for (final value in values.take(24)) {
      buffer = (buffer << 5) | value;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        secret[out++] = (buffer >> bits) & 0xff;
        buffer &= (1 << bits) - 1;
      }
    }
    final key = await _fromSecret(secret);
    if (key.joinCode.replaceAll('-', '') != clean) {
      throw const FormatException(
        'The join code has a typing mistake. Please check it again.',
      );
    }
    return key;
  }

  static Future<FlockKey> _fromSecret(Uint8List secret) async {
    final hmac = Hmac.sha256();
    Future<Uint8List> derive(String label) async => Uint8List.fromList(
      (await hmac.calculateMac(
        label.codeUnits,
        secretKey: SecretKey(secret),
      )).bytes,
    );

    final chars = StringBuffer();
    var buffer = 0, bits = 0;
    for (final byte in secret) {
      buffer = (buffer << 8) | byte;
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        chars.write(_alphabet[(buffer >> bits) & 31]);
        buffer &= (1 << bits) - 1;
      }
    }
    final check = await derive('smolflock/1 check');
    chars.write(_alphabet[check.first & 31]);
    final plain = chars.toString();
    final code = [
      for (var i = 0; i < plain.length; i += 5) plain.substring(i, i + 5),
    ].join('-');

    String hex(Iterable<int> bytes) =>
        bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return FlockKey._(
      secret,
      code,
      await derive('smolflock/1 psk'),
      hex((await derive('smolflock/1 beacon')).take(8)),
      hex((await derive('smolflock/1 relay')).take(16)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FlockKey && other.joinCode == joinCode;

  @override
  int get hashCode => Object.hashAll(_secret);

  /// Never prints the secret, so logging a key by accident is harmless.
  @override
  String toString() => 'FlockKey(tag: $tag)';
}
