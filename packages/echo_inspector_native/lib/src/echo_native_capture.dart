import 'dart:async';
import 'dart:math';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef _NativeSession = ({int id, String method, String client, Uri uri});

/// Feeds app-owned Android and iOS client activity into an ECHO inspector.
///
/// The platform adapters send metadata only unless [captureBodies] is on. URLs
/// arrive without query strings, credentials, or fragments. Stop the bridge
/// before disposing ECHO.
final class EchoNativeCapture {
  EchoNativeCapture(
    this.inspector, {
    this.captureBodies = false,
    this.onError,
  });

  final EchoNetworkInspector inspector;

  /// Adds headers and complete text bodies. Set `maxPayloadBytes` on the
  /// inspector to leave out larger ones.
  ///
  /// Sensitive values are masked before they are stored. Binary and streamed
  /// bodies are left out.
  final bool captureBodies;
  final void Function(Object error, StackTrace stack)? onError;

  static const _channel = EventChannel('dev.echo.inspector/native_traffic');
  static final _method = RegExp(r'^[A-Z][A-Z0-9_-]{0,31}$');
  static const _activeLimit = 256;
  static const _noLimit = 0x7fffffff;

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
    _subscription = _channel.receiveBroadcastStream(_options).listen(
          _capture,
          onError: (Object error, StackTrace stack) =>
              onError?.call(error, stack),
        );
    return true;
  }

  bool get _wantsBodies =>
      captureBodies && inspector.capturePayloads && !inspector.safeMode;

  Map<String, Object>? get _options {
    if (!_wantsBodies) return null;
    final limit = inspector.maxPayloadBytes;
    return {'maxBodyBytes': limit == 0 ? _noLimit : min(limit, _noLimit)};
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
      uri: uri,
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
    _record(value, session, NetworkPhase.request);
  }

  void _record(
    Map<dynamic, dynamic> value,
    _NativeSession session,
    NetworkPhase phase, {
    String? reason,
  }) {
    final status = value['status'];
    final elapsedMs = value['elapsedMs'];
    final bytes = value['bodyBytes'];
    final headers = _wantsBodies ? _headers(value['headers']) : null;
    final body = _wantsBodies ? value['body'] : null;
    inspector.record(
      session: session.id,
      source: NetworkSource.http,
      phase: phase,
      label: session.method,
      uri: session.uri,
      client: session.client,
      details: reason,
      statusCode:
          status is int && status >= 100 && status <= 599 ? status : null,
      elapsed: elapsedMs is int && elapsedMs >= 0 && elapsedMs <= 86400000
          ? Duration(milliseconds: elapsedMs)
          : null,
      bodyBytes: bytes is int && bytes >= 0 ? bytes : null,
      headers: headers ?? const {},
      contentType: headers?.entries
          .where((header) => header.key.toLowerCase() == 'content-type')
          .firstOrNull
          ?.value,
      payload: body is Uint8List ? body : null,
      requiresRetainedRequest: phase != NetworkPhase.request,
    );
  }

  static Map<String, String> _headers(Object? value) => {
        if (value is Map)
          for (final entry in value.entries)
            if (entry.key case final String name)
              if (entry.value case final String text) name: text,
      };
}
