import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/constants.dart';

class SocketService {
  static io.Socket? _socket;
  static int? _userId;

  static io.Socket get socket {
    _socket ??= io.io(
      AppConstants.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(2000)
          .setReconnectionAttempts(10)
          .setTimeout(5000)
          .build(),
    );
    return _socket!;
  }

  static void connect(int userId) {
    _userId = userId;
    final s = socket;
    s.off('connect');
    s.on('connect', (_) {
      if (_userId != null) {
        s.emit('join', _userId);
      }
    });
    s.onConnectError((_) {
      // Silently handle connection errors — don't block the app
    });

    if (!s.connected) {
      s.connect();
    } else if (_userId != null) {
      s.emit('join', _userId);
    }
  }

  static void disconnect() {
    socket.disconnect();
  }

  static void on(String event, Function(dynamic) handler) {
    socket.on(event, handler);
  }

  static void emit(String event, dynamic data) {
    if (socket.connected) {
      socket.emit(event, data);
    }
  }

  static void off(String event) {
    socket.off(event);
  }

  static void dispose() {
    socket.dispose();
    _socket = null;
  }
}
