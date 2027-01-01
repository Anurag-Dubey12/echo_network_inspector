import 'dart:convert';
import 'dart:typed_data';

import 'enums/echo_mock_outcome.dart';

/// Replaces or delays matching Dart HTTP calls while capture is active.
///
/// Rules apply to clients instrumented with the Dio and package:http adapters.
/// WebView, WebSocket, and native traffic always reaches the network.
final class EchoMock {
  /// Answers a matching call without contacting the server.
  ///
  /// A string or byte [body] is sent as written. Other values are encoded as
  /// JSON. ECHO adds a content type when [headers] does not include one.
  EchoMock({
    required String url,
    String? method,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Object? body,
    Duration delay = Duration.zero,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          outcome: EchoMockOutcome.response,
          statusCode: statusCode,
          headers: _withContentType(headers, body),
          bodyBytes: _encodeBody(body),
          delay: delay,
          enabled: enabled,
        );

  /// Fails a matching call as if the server could not be reached.
  EchoMock.connectionError({
    required String url,
    String? method,
    Duration delay = Duration.zero,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          outcome: EchoMockOutcome.connectionError,
          delay: delay,
          enabled: enabled,
        );

  /// Waits for [delay], then sends the real request.
  EchoMock.latency({
    required String url,
    String? method,
    required Duration delay,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          outcome: EchoMockOutcome.latency,
          delay: delay,
          enabled: enabled,
        );

  EchoMock._({
    required this.url,
    required String? method,
    required this.outcome,
    this.statusCode = 200,
    Map<String, String> headers = const {},
    Uint8List? bodyBytes,
    required this.delay,
    required this.enabled,
  })  : method = method?.toUpperCase(),
        headers = Map.unmodifiable(headers),
        bodyBytes = bodyBytes ?? Uint8List(0),
        _pattern = _compile(url) {
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError.value(statusCode, 'statusCode');
    }
    if (delay.isNegative) throw ArgumentError.value(delay, 'delay');
  }

  /// The endpoint to match, such as `/orders/*` or `api.example.com/orders`.
  ///
  /// `*` matches any text. A leading slash matches the path on every host, and
  /// a host without a path matches all its paths. Scheme and query are ignored.
  final String url;

  /// The HTTP method to match, or null for every method.
  final String? method;
  final EchoMockOutcome outcome;
  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
  final Duration delay;
  final bool enabled;
  final RegExp _pattern;

  /// The response body as text, for editing and JSON decoding.
  String get bodyText => utf8.decode(bodyBytes, allowMalformed: true);

  bool matches(String method, Uri uri) {
    if (!enabled) return false;
    if (this.method case final expected?
        when expected != method.toUpperCase()) {
      return false;
    }
    final path = uri.path.isEmpty ? '/' : uri.path;
    return _pattern.hasMatch(
      url.trimLeft().startsWith('/') ? path : '${uri.authorityOnly}$path',
    );
  }

  EchoMock withEnabled(bool enabled) => EchoMock._(
        url: url,
        method: method,
        outcome: outcome,
        statusCode: statusCode,
        headers: headers,
        bodyBytes: bodyBytes,
        delay: delay,
        enabled: enabled,
      );

  static RegExp _compile(String url) {
    var target = url
        .trim()
        .replaceFirst(
            RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false), '')
        .split(RegExp('[?#]'))
        .first;
    if (target.isEmpty) throw ArgumentError.value(url, 'url');
    final slash = target.indexOf('/');
    if (slash < 0) {
      target = '${target.toLowerCase()}/*';
    } else {
      // Hosts are case-insensitive. Paths are not.
      target =
          target.substring(0, slash).toLowerCase() + target.substring(slash);
    }
    return RegExp('^${target.split('*').map(RegExp.escape).join('.*')}\$');
  }

  static Uint8List _encodeBody(Object? body) => switch (body) {
        null => Uint8List(0),
        final String text => utf8.encode(text),
        final List<int> bytes => Uint8List.fromList(bytes),
        _ => utf8.encode(jsonEncode(body)),
      };

  static Map<String, String> _withContentType(
    Map<String, String> headers,
    Object? body,
  ) {
    if (body == null ||
        headers.keys.any((name) => name.toLowerCase() == 'content-type')) {
      return headers;
    }
    final type = switch (body) {
      List<int>() => 'application/octet-stream',
      final String text when !_isJson(text) => 'text/plain; charset=utf-8',
      _ => 'application/json; charset=utf-8',
    };
    return {...headers, 'content-type': type};
  }

  static bool _isJson(String text) {
    try {
      jsonDecode(text);
      return true;
    } on FormatException {
      return false;
    }
  }
}

extension on Uri {
  /// Host and explicit port, without credentials.
  String get authorityOnly => hasPort ? '$host:$port' : host;
}
