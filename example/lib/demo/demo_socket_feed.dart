import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';
import 'package:flutter/foundation.dart';

import 'web_page_host.dart';

/// Owns the sample's Flutter socket and sends events on demand.
class DemoSocketFeed extends ChangeNotifier {
  DemoSocketFeed(this._inspector, {this.fixture});

  static final _publicEcho = Uri.parse('wss://ws.postman-echo.com/raw');
  static const _eventTypes = ['order.updated', 'chat.message', 'stock.changed'];

  final EchoNetworkInspector _inspector;
  final Uri? fixture;
  final _random = Random();
  InspectorWebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  bool _connected = false;
  Future<void> Function()? _closeFixture;
  bool _started = false;
  bool _disposed = false;

  String status = 'Waiting to connect';
  bool get connected => _connected;
  int sent = 0;
  int received = 0;
  String? lastSent;
  String? lastReceived;
  final List<({String text, bool sent})> _chat = [];
  List<({String text, bool sent})> get chat => List.unmodifiable(_chat);

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _updateStatus('Connecting');
    try {
      var server = fixture;
      if (server == null && !kIsWeb) {
        final local = await startDemoWebPage();
        if (_disposed) {
          await local.close();
          return;
        }
        server = local.uri;
        _closeFixture = local.close;
      }
      final endpoint = server == null
          ? _publicEcho
          : server
              .resolve('/ws/events')
              .replace(scheme: server.scheme == 'https' ? 'wss' : 'ws');
      final socket = _inspector.runInTrace(
        _inspector.createTrace('Live socket demo'),
        () => InspectorWebSocketChannel.connect(_inspector, endpoint),
      );
      _socket = socket;
      await socket.ready.timeout(const Duration(seconds: 10));
      if (_disposed) return;
      _subscription = socket.stream.listen(
        _receive,
        onError: (Object _) {
          _finish('Connection failed');
          unawaited(_release());
        },
        onDone: () {
          if (connected) {
            _finish('Disconnected');
            unawaited(_release());
          }
        },
        cancelOnError: true,
      );
      _connected = true;
      _updateStatus('Connected');
    } on Object {
      _finish('Connection failed');
      await _release();
    }
  }

  void send() {
    if (!connected) return;
    final id = sent + 1;
    final type = _eventTypes[_random.nextInt(_eventTypes.length)];
    _sendEvent(type, id, {
      'reference': _random.nextInt(90000) + 10000,
      'state': _random.nextBool() ? 'queued' : 'confirmed',
      'items': [
        {
          'sku': 'DEMO-${_random.nextInt(900) + 100}',
          'quantity': 1 + _random.nextInt(4),
        },
      ],
    });
  }

  void sendChat(String input) {
    final text = input.trim();
    if (!connected || text.isEmpty || text.length > 200) return;
    if (_sendEvent('chat.message', sent + 1, {'text': text})) {
      _addChat(text, sent: true);
    }
  }

  bool _sendEvent(String type, int id, Map<String, Object> data) {
    final name = '$type.${_random.nextInt(1 << 30).toRadixString(36)}.$id';
    try {
      _socket!.sink.add(
        jsonEncode({
          'id': id,
          'event': name,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'data': {
            ...data,
            if (!kIsWeb || fixture != null) 'token': 'demo-socket-token',
          },
        }),
      );
      sent = id;
      lastSent = name;
      notifyListeners();
      return true;
    } on Object {
      _finish('Send failed');
      unawaited(_release());
      return false;
    }
  }

  void _receive(dynamic message) {
    if (_disposed || message is! String) return;
    try {
      final payload = jsonDecode(message);
      if (payload case {'event': final String name}) {
        received++;
        lastReceived = name;
        if (payload case {'data': {'text': final String text}}
            when name.contains('chat.message.')) {
          _addChat(text, sent: false);
        } else {
          notifyListeners();
        }
      }
    } on FormatException {
      // An echo service may also send unstructured status messages.
    }
  }

  void _addChat(String text, {required bool sent}) {
    if (_chat.length == 40) _chat.removeAt(0);
    _chat.add((text: text, sent: sent));
    notifyListeners();
  }

  void _finish(String value) {
    _connected = false;
    _updateStatus(value);
  }

  void _updateStatus(String value) {
    if (_disposed) return;
    status = value;
    notifyListeners();
  }

  Future<void> _release() async {
    final socket = _socket;
    final closeFixture = _closeFixture;
    final subscription = _subscription;
    _socket = null;
    _closeFixture = null;
    _subscription = null;
    try {
      await subscription?.cancel();
      await socket?.sink.close().timeout(const Duration(seconds: 2));
    } on Object {
      // A peer can close before its shutdown is acknowledged.
    } finally {
      await closeFixture?.call();
      if (!_disposed) {
        _started = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connected = false;
    unawaited(_release());
    super.dispose();
  }
}
