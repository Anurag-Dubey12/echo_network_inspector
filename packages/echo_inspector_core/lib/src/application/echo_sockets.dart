import 'package:flutter/foundation.dart' show ChangeNotifier;

/// An open WebSocket that can receive simulated messages.
final class EchoSocketConnection {
  EchoSocketConnection({
    required this.session,
    required this.url,
    required void Function(Object message) deliver,
  }) : _deliver = deliver;

  final int session;
  final String url;
  final void Function(Object message) _deliver;

  /// Hands [message] to the app as if the server had sent it.
  ///
  /// The server never sees it. Text stays a string, as it would on a socket.
  void receive(Object message) => _deliver(message);
}

/// WebSocket connections the app currently listens to.
class EchoSockets extends ChangeNotifier {
  final _connections = <EchoSocketConnection>[];
  bool _disposed = false;

  List<EchoSocketConnection> get connections => List.unmodifiable(_connections);

  /// Registers a connection from an adapter until the callback runs.
  void Function() register(EchoSocketConnection connection) {
    if (_disposed) return () {};
    _connections.add(connection);
    _notifyLater();
    return () {
      if (_connections.remove(connection)) _notifyLater();
    };
  }

  // An app can open or close a socket while Flutter builds a screen.
  void _notifyLater() => Future<void>.microtask(() {
        if (!_disposed) notifyListeners();
      });

  @override
  void dispose() {
    _disposed = true;
    _connections.clear();
    super.dispose();
  }
}
