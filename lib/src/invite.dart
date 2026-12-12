import 'flock_key.dart';

/// What one device shows and another one scans to join its flock.
class FlockInvite {
  FlockInvite(this.key, {this.relay});

  final FlockKey key;

  /// The relay this flock uses, if it connects over the internet.
  final Uri? relay;

  /// What the QR code holds.
  String get link => relay == null
      ? key.link
      : '${key.link}?relay=${Uri.encodeQueryComponent('$relay')}';

  /// Reads a [link] or a plain join code.
  ///
  /// A relay that is not encrypted is ignored: a relay cannot read anything, but
  /// others on the way should not see which flocks meet there either.
  static Future<FlockInvite> parse(String text) async {
    final [code, ...query] = text.trim().split('?');
    final key = await FlockKey.parse(code);
    Uri? relay;
    try {
      relay = Uri.tryParse(
        Uri.splitQueryString(query.join('?'))['relay'] ?? '',
      );
    } on ArgumentError {
      // Damaged; the code alone is enough.
    }
    final usable = relay != null && relay.isScheme('wss') && relay.host != '';
    return FlockInvite(key, relay: usable ? relay : null);
  }
}
