import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';
import 'package:flutter/foundation.dart';

import 'web_page_host.dart';

/// Owns the sample's Flutter socket and sends one synthetic event per tick.
class DemoSocketFeed extends ChangeNotifier {
  DemoSocketFeed(
    this._inspector, {
    this.fixture,
    this.interval = const Duration(seconds: 3),
  });

  static final _publicEcho = Uri.parse('wss://ws.postman-echo.com/raw');
  static const _eventTypes = ['order.updated', 'chat.message', 'stock.changed'];

  final EchoNetworkInspector _inspector;
  final Uri? fixture;
  final Duration interval;
  final _random = Random();
  InspectorWebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _timer;
  Future<void> Function()? _closeFixture;
  bool _started = false;
  bool _disposed = false;

  String status = 'Waiting to connect';
  bool get connected => _timer?.isActive == true;
  int sent = 0;
  int received = 0;
  String? lastSent;
  String? lastReceived;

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
      _timer = Timer.periodic(interval, (_) => send());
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
    final name = '$type.${_random.nextInt(1 << 30).toRadixString(36)}.$id';
    try {
      _socket!.sink.add(
        jsonEncode({
          'id': id,
          'event': name,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'data': {
            'reference': _random.nextInt(90000) + 10000,
            'state': _random.nextBool() ? 'queued' : 'confirmed',
            'items': [
              {
                'sku': 'DEMO-${_random.nextInt(900) + 100}',
                'quantity': 1 + _random.nextInt(4),
              },
            ],
            if (!kIsWeb || fixture != null) 'token': 'demo-socket-token',
          },
        }),
      );
      sent = id;
      lastSent = name;
      notifyListeners();
    } on Object {
      _finish('Send failed');
      unawaited(_release());
    }
  }

  void _receive(dynamic message) {
    if (_disposed || message is! String) return;
    try {
      if (jsonDecode(message) case {'event': final String name}) {
        received++;
        lastReceived = name;
        notifyListeners();
      }
    } on FormatException {
      // An echo service may also send unstructured status messages.
    }
  }

  void _finish(String value) {
    _timer?.cancel();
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
    _socket = null;
    _closeFixture = null;
    try {
      await _subscription?.cancel();
      await socket?.sink.close().timeout(const Duration(seconds: 2));
    } on Object {
      // A peer can close before its shutdown is acknowledged.
    } finally {
      await closeFixture?.call();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_release());
    super.dispose();
  }
}
