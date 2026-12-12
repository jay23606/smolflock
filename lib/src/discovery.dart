import 'dart:async';
import 'dart:convert';
import 'dart:io';

const _group = '239.255.77.77';
const defaultDiscoveryPort = 47474;

/// A device that announced itself on the local network.
typedef Beacon = ({String id, InternetAddress address, int port});

/// Announces this device every couple of seconds.
///
/// The announcement holds only a random id, the port and the flock's tag: no
/// device name, and nothing that helps to join the flock.
class BeaconSender {
  BeaconSender({
    required this.tag,
    required this.id,
    required this.port,
    this.discoveryPort = defaultDiscoveryPort,
    this.interval = const Duration(seconds: 2),
  });

  final String tag;
  final String id;
  final int port;
  final int discoveryPort;
  final Duration interval;
  Timer? _timer;

  Future<void> start() async {
    await _announce();
    _timer = Timer.periodic(interval, (_) => _announce());
  }

  void stop() => _timer?.cancel();

  Future<void> _announce() async {
    final data = utf8.encode(
      jsonEncode({'smolflock': 1, 'tag': tag, 'id': id, 'port': port}),
    );
    // Looked up every time because phones change networks.
    final List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: true,
      );
    } on SocketException {
      return;
    }
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        try {
          final socket = await RawDatagramSocket.bind(address, 0);
          // A network may block broadcast or multicast; errors are expected.
          socket.listen((_) {}, onError: (_) {});
          socket.broadcastEnabled = true;
          for (final target in [_group, '255.255.255.255']) {
            try {
              socket.send(data, InternetAddress(target), discoveryPort);
            } on SocketException {
              // Try the other one.
            }
          }
          socket.close();
        } on SocketException {
          // This interface cannot be used; the others may work.
        }
      }
    }
  }
}

/// Listens for announcements from devices with the same [tag].
class BeaconListener {
  BeaconListener({
    required this.tag,
    this.discoveryPort = defaultDiscoveryPort,
  });

  final String tag;
  final int discoveryPort;
  final _found = StreamController<Beacon>.broadcast();
  final _strangers = StreamController<String>.broadcast();
  RawDatagramSocket? _socket;

  /// Repeats a device each time it announces itself.
  Stream<Beacon> get found => _found.stream;

  /// The ids of devices that belong to another flock.
  Stream<String> get strangers => _strangers.stream;

  /// Throws [SocketException] if the port cannot be used.
  Future<void> start() async {
    final socket = _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      discoveryPort,
      reuseAddress: true,
      reusePort: !Platform.isWindows && !Platform.isAndroid,
    );
    for (final interface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: true,
    )) {
      try {
        socket.joinMulticast(InternetAddress(_group), interface);
      } on OSError {
        // Broadcast may still work on this interface.
      } on SocketException {
        // Same.
      }
    }
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null || datagram.data.length > 512) return;
      try {
        if (jsonDecode(utf8.decode(datagram.data)) case {
          'smolflock': 1,
          'tag': final String tag,
          'id': final String id,
          'port': final int port,
        } when port > 0 && port < 65536) {
          if (tag == this.tag) {
            _found.add((id: id, address: datagram.address, port: port));
          } else {
            _strangers.add(id);
          }
        }
      } on FormatException {
        // Not ours.
      }
    }, onError: (_) {});
  }

  Future<void> stop() async {
    _socket?.close();
    await _found.close();
    await _strangers.close();
  }
}
