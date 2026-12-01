import 'dart:convert';

import '../../../core.dart';
import '../http/http_capture_metadata.dart';
import 'webview_script.dart';

/// Receives messages from the inspector user script in a trusted WebView.
class InspectorWebViewBridge {
  InspectorWebViewBridge(
    this.inspector, {
    required Set<String> allowedOrigins,
    this.trace,
  }) : _allowedOrigins = Set.unmodifiable(allowedOrigins);

  static const channelName = 'EchoNetworkInspector';

  final EchoNetworkInspector inspector;

  /// The action associated with this WebView or navigation, when provided.
  final NetworkTrace? trace;
  final Set<String> _allowedOrigins;
  final _sessions = <String, int>{};

  /// Install at document start when the WebView plugin supports it.
  String get initializationScript {
    if (!inspector.isCapturing || _allowedOrigins.isEmpty) return '';
    return webViewCaptureScript
        .replaceFirst('__PAYLOADS__', '${inspector.capturePayloads}')
        .replaceFirst(
          '__LIMIT__',
          '${inspector.maxPayloadBytes.clamp(1, 32768)}',
        )
        .replaceFirst('__ORIGINS__', jsonEncode(_allowedOrigins.toList()));
  }

  /// Pass this to the WebView's JavaScript message callback.
  void handleMessage(String message) {
    if (!inspector.isCapturing || message.length > 208000) return;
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
    final label = _string(decoded, 'label');
    final phaseName = _string(decoded, 'phase');
    if (key == null || key.length > 100 || label == null) return;
    final phase = switch ((kind, phaseName)) {
      ('http', 'request') => NetworkPhase.request,
      ('http', 'response') => NetworkPhase.response,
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

    final session = _sessions.putIfAbsent(
      key,
      () => inspector.newSession(trace: trace),
    );
    if (_sessions.length > inspector.maxEvents) {
      _sessions.remove(_sessions.keys.first);
    }
    if (phase == NetworkPhase.response ||
        phase == NetworkPhase.closed ||
        phase == NetworkPhase.console ||
        (kind == 'http' && phase == NetworkPhase.error)) {
      _sessions.remove(key);
    }

    final rawUrl = _string(decoded, 'url');
    final status = decoded['status'];
    final milliseconds = decoded['ms'];
    final closeCode = decoded['code'];
    final headers = decoded['headers'];
    final bodyBytes = decoded['bodyBytes'];
    final uri = rawUrl == null
        ? page
        : page.resolveUri(Uri.tryParse(rawUrl) ?? page);
    final contentType = _string(decoded, 'contentType');
    final payload = decoded['payload'];
    final protocol = switch (kind) {
      'http' when phase == NetworkPhase.request =>
        httpRequestProtocol(
              uri,
              payload,
              contentType,
              inspector.maxPayloadBytes,
            ) ??
            NetworkProtocol.http,
      'http' => httpResponseProtocol(contentType) ?? NetworkProtocol.http,
      'socket' => NetworkProtocol.webSocket,
      _ => NetworkProtocol.webView,
    };
    inspector.record(
      session: session,
      source: NetworkSource.webView,
      trace: trace,
      protocol: protocol,
      phase: phase,
      label: label,
      client: kind == 'http' ? _string(decoded, 'client') : null,
      bodyBytes: bodyBytes is int && bodyBytes >= 0 ? bodyBytes : null,
      headers: headers is Map<String, dynamic> ? headers : const {},
      contentType: contentType,
      uri: httpCaptureUri(uri, protocol),
      statusCode: status is int && status >= 100 && status <= 599
          ? status
          : null,
      elapsed: milliseconds is num && milliseconds >= 0 && milliseconds < 1e9
          ? Duration(microseconds: (milliseconds * 1000).round())
          : null,
      details: phase == NetworkPhase.closed && closeCode is int
          ? 'Code $closeCode'
          : null,
      payload: phase == NetworkPhase.request
          ? httpRequestPreview(payload, protocol, inspector.maxPayloadBytes)
          : payload,
    );
  }

  String? _string(Map<String, dynamic> event, String key) {
    final value = event[key];
    return value is String ? value : null;
  }
}
