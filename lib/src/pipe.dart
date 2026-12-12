import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// Carries bytes between two devices, directly or through a relay.
abstract interface class BytePipe {
  Stream<Uint8List> get incoming;

  /// Where the other end is, for messages to the user.
  String get remote;

  /// Does nothing once the pipe is closed.
  void add(Uint8List bytes);
  void close();
}

/// A direct connection.
class SocketPipe implements BytePipe {
  SocketPipe(this._socket) : remote = _address(_socket) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    // Write errors also surface on `done`; the reading side reports them.
    unawaited(_socket.done.then((_) {}, onError: (_) {}));
  }

  final Socket _socket;

  @override
  final String remote;

  static String _address(Socket socket) {
    try {
      return socket.remoteAddress.address;
    } on SocketException {
      return 'a device'; // It has left already.
    }
  }

  @override
  Stream<Uint8List> get incoming => _socket;

  @override
  void add(Uint8List bytes) {
    try {
      _socket.add(bytes);
    } on StateError {
      // Closed; the reading side reports it.
    }
  }

  @override
  void close() => _socket.destroy();
}
