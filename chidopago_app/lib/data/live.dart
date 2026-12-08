import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// Avisos en tiempo real del backend (pagos, estado de módulos y cuenta de banco).
/// Solo avisa "algo cambió"; las pantallas vuelven a pedir sus datos.
abstract class LiveFeed {
  Stream<void> get changes;
  void dispose();
}

class SocketLiveFeed implements LiveFeed {
  SocketLiveFeed(String baseUrl, String token) {
    _socket = io.io(
      baseUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': token}).build(),
    );
    for (final e in const ['payment', 'module', 'bank']) {
      _socket.on(e, (_) => _notify());
    }
    // Al reconectar pudimos perder eventos: pedir datos de nuevo.
    _socket.onConnect((_) => _notify());
  }

  late final io.Socket _socket;
  final _ctrl = StreamController<void>.broadcast();

  void _notify() {
    if (!_ctrl.isClosed) _ctrl.add(null);
  }

  @override
  Stream<void> get changes => _ctrl.stream;

  @override
  void dispose() {
    _socket.dispose();
    _ctrl.close();
  }
}
