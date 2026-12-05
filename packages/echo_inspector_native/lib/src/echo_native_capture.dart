import 'dart:async';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef _NativeSession = ({int id, String method, String client});

/// Feeds app-owned Android and iOS client activity into an ECHO inspector.
///
/// The platform adapters send metadata only. URLs arrive without query
/// strings, credentials, or fragments. Stop the bridge before disposing ECHO.
final class EchoNativeCapture {
  EchoNativeCapture(this.inspector, {this.onError});

  final EchoNetworkInspector inspector;
  final void Function(Object error, StackTrace stack)? onError;

  static const _channel = EventChannel('dev.echo.inspector/native_traffic');
  static final _method = RegExp(r'^[A-Z][A-Z0-9_-]{0,31}$');
  static const _activeLimit = 256;

  final _sessions = <String, _NativeSession>{};
  StreamSubscription<Object?>? _subscription;

  /// Listens once. Returns false if the current platform or capture is off.
  bool start() {
    if (_subscription != null) return true;
    if (!inspector.isCapturing ||
        kIsWeb ||
        !const {
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform)) {
      return false;
    }
    _subscription = _channel.receiveBroadcastStream().listen(
          _capture,
          onError: (Object error, StackTrace stack) =>
              onError?.call(error, stack),
        );
    return true;
  }

  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    for (final session in _sessions.values) {
      _record(
        const {},
        session,
        NetworkPhase.cancelled,
        reason: 'Native capture stopped',
      );
    }
    _sessions.clear();
    await subscription?.cancel();
  }

  void _capture(Object? value) {
    if (value is! Map || !inspector.isCapturing) return;
    final id = value['id'];
    if (id is! String || id.isEmpty || id.length > 80) return;
    if (value['phase'] == 'request') {
      _startCall(id, value);
      return;
    }
    final phase = switch (value['phase']) {
      'response' => NetworkPhase.response,
      'error' => NetworkPhase.error,
      'cancelled' => NetworkPhase.cancelled,
      _ => null,
    };
    if (phase == null || !_sessions.containsKey(id)) return;
    final session = _sessions.remove(id)!;
    _record(value, session, phase);
  }

  void _startCall(String id, Map<dynamic, dynamic> value) {
    if (_sessions.containsKey(id)) return;
    final uri = Uri.tryParse(
      value['url'] is String ? value['url'] as String : '',
    );
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.toString().length > 2048) {
      return;
    }
    final method = value['method'];
    final client = value['client'];
    if (method is! String ||
        !_method.hasMatch(method) ||
        client is! String ||
        !const {'OkHttp', 'URLSession'}.contains(client)) {
      return;
    }
    final session = (
      id: inspector.beginCaptureSession().id,
      method: method,
      client: client,
    );
    _sessions[id] = session;
    if (_sessions.length > _activeLimit) {
      final older = _sessions.remove(_sessions.keys.first)!;
      _record(
        const {},
        older,
        NetworkPhase.cancelled,
        reason: 'Native capture tracking limit reached',
      );
    }
    _record(value, session, NetworkPhase.request, uri: uri);
  }

  void _record(
    Map<dynamic, dynamic> value,
    _NativeSession session,
    NetworkPhase phase, {
    Uri? uri,
    String? reason,
  }) {
    final status = value['status'];
    final elapsedMs = value['elapsedMs'];
    final bytes = value['bodyBytes'];
    inspector.record(
      session: session.id,
      source: NetworkSource.http,
      phase: phase,
      label: session.method,
      uri: uri,
      client: session.client,
      details: reason,
      statusCode:
          status is int && status >= 100 && status <= 599 ? status : null,
      elapsed: elapsedMs is int && elapsedMs >= 0 && elapsedMs <= 86400000
          ? Duration(milliseconds: elapsedMs)
          : null,
      bodyBytes: bytes is int && bytes >= 0 ? bytes : null,
      requiresRetainedRequest: phase != NetworkPhase.request,
    );
  }
}
