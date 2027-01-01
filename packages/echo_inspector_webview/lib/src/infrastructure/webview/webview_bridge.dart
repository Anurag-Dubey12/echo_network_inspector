import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/adapter_support.dart';
import 'webview_script.dart';

/// Receives messages from the inspector user script in a trusted WebView.
class InspectorWebViewBridge {
  InspectorWebViewBridge(
    this.inspector, {
    required Set<String> allowedOrigins,
    this.trace,
  }) : _allowedOrigins = Set.unmodifiable(allowedOrigins);

  static const channelName = 'EchoNetworkInspector';
  static const _activeSessionLimit = 512;

  final EchoNetworkInspector inspector;

  /// The action associated with this WebView or navigation, when provided.
  final NetworkTrace? trace;
  final Set<String> _allowedOrigins;
  ({String id, String origin, int next, StringBuffer data})? _pendingMessage;
  final _sessions = <String,
      ({int id, NetworkTrace? trace, NetworkProtocol? requestProtocol})>{};

  /// Install at document start when the WebView plugin supports it.
  String get initializationScript {
    if (!inspector.isCapturing || _allowedOrigins.isEmpty) return '';
    return webViewCaptureScript
        .replaceFirst('__PAYLOADS__', '${inspector.capturePayloads}')
        .replaceFirst(
          '__LIMIT__',
          inspector.maxPayloadBytes == 0
              ? 'Infinity'
              : '${inspector.maxPayloadBytes.clamp(1, 32768)}',
        )
        .replaceFirst('__ORIGINS__', jsonEncode(_allowedOrigins.toList()));
  }

  /// Pass this to the WebView's JavaScript message callback.
  void handleMessage(String message) {
    if (!inspector.isCapturing || message.length > 208000) return;
    _decodeMessage(message, allowChunks: inspector.maxPayloadBytes == 0);
  }

  void _decodeMessage(String message, {required bool allowChunks}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final page = Uri.tryParse(_string(decoded, 'page') ?? '');
    if (page == null ||
        !{'http', 'https'}.contains(page.scheme) ||
        page.host.isEmpty ||
        !_allowedOrigins.contains(page.origin)) {
      return;
    }

    final key = _string(decoded, 'id');
    final kind = _string(decoded, 'kind');
    if (kind == 'chunk') {
      if (allowChunks) _acceptChunk(decoded, page.origin);
      return;
    }
    final label = _string(decoded, 'label');
    final phaseName = _string(decoded, 'phase');
    if (key == null || key.length > 100 || label == null) return;
    final phase = switch ((kind, phaseName)) {
      ('http', 'request') => NetworkPhase.request,
      ('http', 'response') => NetworkPhase.response,
      ('http', 'cancelled') => NetworkPhase.cancelled,
      ('http', 'error') || ('socket', 'error') => NetworkPhase.error,
      ('socket', 'connecting') => NetworkPhase.connecting,
      ('socket', 'opened') => NetworkPhase.opened,
      ('socket', 'sent') => NetworkPhase.sent,
      ('socket', 'received') => NetworkPhase.received,
      ('socket', 'closed') => NetworkPhase.closed,
      ('console', 'console') => NetworkPhase.console,
      _ => null,
    };
    if (phase == null) return;

    final rawUrl = _string(decoded, 'url');
    final status = decoded['status'];
    final elapsed = _duration(decoded['ms']);
    final headersElapsed = _duration(decoded['headersMs']);
    final closeCode = decoded['code'];
    final headers = decoded['headers'];
    final bodyBytes = decoded['bodyBytes'];
    final uri =
        rawUrl == null ? page : page.resolveUri(Uri.tryParse(rawUrl) ?? page);
    final contentType = _string(decoded, 'contentType');
    final payload = decoded['payload'];
    final requestProtocol = kind == 'http' && phase == NetworkPhase.request
        ? httpRequestProtocol(
            uri,
            payload,
            contentType,
            inspector.maxPayloadBytes,
          )
        : null;
    ({int id, NetworkTrace? trace, NetworkProtocol? requestProtocol})
        startSession() {
      final session = inspector.beginCaptureSession(trace: trace);
      return (
        id: session.id,
        trace: session.trace,
        requestProtocol: requestProtocol,
      );
    }

    final terminal = phase == NetworkPhase.response ||
        phase == NetworkPhase.closed ||
        phase == NetworkPhase.cancelled ||
        (kind == 'http' && phase == NetworkPhase.error);
    // One-off events and unmatched terminal frames never consume a slot.
    final existingSession = _sessions[key];
    final session = phase == NetworkPhase.console
        ? startSession()
        : terminal
            ? _sessions.remove(key) ?? startSession()
            : _sessions.putIfAbsent(key, startSession);
    if (_sessions.length > _activeSessionLimit) {
      _sessions.remove(_sessions.keys.first);
    }

    // A generic JSON response can still belong to a GraphQL request. Inspect
    // GET URLs again when capture began after the request or its session expired.
    final httpProtocol = requestProtocol ??
        session.requestProtocol ??
        (kind == 'http'
            ? httpRequestProtocol(uri, null, null, inspector.maxPayloadBytes)
            : null);
    final protocol = switch (kind) {
      'http' => httpResponseProtocol(contentType) ??
          httpProtocol ??
          NetworkProtocol.http,
      'socket' => NetworkProtocol.webSocket,
      _ => NetworkProtocol.webView,
    };
    inspector.record(
      session: session.id,
      source: NetworkSource.webView,
      trace: session.trace,
      protocol: protocol,
      phase: phase,
      label: label,
      requiresRetainedRequest:
          kind == 'http' && terminal && existingSession != null,
      socketEventFields: switch (decoded['socketEventFields']) {
        final Map<String, dynamic> fields when kind == 'socket' => {
            for (final key in const ['event', 'type', 'action'])
              if (fields[key] case final String value) key: value,
          },
        _ => null,
      },
      client: kind == 'http' ? _string(decoded, 'client') : null,
      bodyBytes: bodyBytes is int && bodyBytes >= 0 ? bodyBytes : null,
      headers: headers is Map<String, dynamic> ? headers : const {},
      contentType: contentType,
      uri: httpCaptureUri(
        uri,
        httpProtocol == NetworkProtocol.graphQl ? httpProtocol : protocol,
      ),
      statusCode:
          status is int && status >= 100 && status <= 599 ? status : null,
      elapsed: elapsed,
      headersElapsed: headersElapsed,
      streamElapsed: headersElapsed != null &&
              elapsed != null &&
              elapsed >= headersElapsed &&
              (phase == NetworkPhase.error || phase == NetworkPhase.cancelled)
          ? elapsed - headersElapsed
          : null,
      details: phase == NetworkPhase.closed && closeCode is int
          ? 'Code $closeCode'
          : null,
      payload: switch (phase) {
        NetworkPhase.request => httpRequestPreview(
            payload,
            protocol,
            inspector.maxPayloadBytes,
          ),
        NetworkPhase.console => _consolePayload(payload),
        _ => payload,
      },
    );
  }

  // WebView transports have a per-message limit. Reassemble a single
  // sequential message from the trusted origin before applying capture policy.
  void _acceptChunk(Map<String, dynamic> frame, String origin) {
    final id = _string(frame, 'id');
    final part = _string(frame, 'part');
    final index = frame['index'];
    final last = frame['last'];
    if (id == null ||
        id.length > 100 ||
        part == null ||
        part.length > 20000 ||
        index is! int ||
        index < 0 ||
        last is! bool) {
      return;
    }
    if (index == 0) {
      _pendingMessage = (id: id, origin: origin, next: 0, data: StringBuffer());
    }
    final pending = _pendingMessage;
    if (pending == null ||
        pending.id != id ||
        pending.origin != origin ||
        pending.next != index) {
      return;
    }
    pending.data.write(part);
    if (last) {
      _pendingMessage = null;
      _decodeMessage(pending.data.toString(), allowChunks: false);
    } else {
      _pendingMessage =
          (id: id, origin: origin, next: index + 1, data: pending.data);
    }
  }

  Object? _consolePayload(Object? payload) {
    if (!inspector.capturePayloads) return null;
    if (payload is! List || payload.isEmpty) return payload;

    // Decode JSON-string arguments before storing the list so the shared
    // sanitizer can redact keys inside console.log(JSON.stringify(data)).
    return [
      for (final argument in payload.take(16)) _consoleArgument(argument),
    ];
  }

  Object? _consoleArgument(Object? argument) {
    if (argument is! String) return argument;
    if (inspector.maxPayloadBytes > 0 &&
        argument.length > inspector.maxPayloadBytes) {
      return '[Capture limit exceeded]';
    }
    try {
      final decoded = jsonDecode(argument);
      if (decoded is Map || decoded is List) return decoded;
    } on FormatException {
      // The capture policy still controls unstructured console text.
    }
    if (inspector.capturePlainText || argument.trim().isEmpty) return argument;
    return '[Console text omitted]';
  }

  String? _string(Map<String, dynamic> event, String key) {
    final value = event[key];
    return value is String ? value : null;
  }

  Duration? _duration(Object? milliseconds) =>
      milliseconds is num && milliseconds >= 0 && milliseconds < 1e9
          ? Duration(microseconds: (milliseconds * 1000).round())
          : null;
}
