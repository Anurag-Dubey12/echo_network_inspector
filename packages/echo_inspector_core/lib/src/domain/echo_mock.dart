import 'dart:convert';
import 'dart:typed_data';

import 'endpoint_pattern.dart';
import 'enums/echo_mock_outcome.dart';

/// Replaces or delays matching Dart HTTP calls while capture is active.
///
/// Rules apply to clients with the Dio and package:http adapters, and to every
/// dart:io client under automatic capture. WebView, WebSocket, and native
/// traffic always reaches the network.
final class EchoMock {
  /// Answers a matching call without contacting the server.
  ///
  /// A string or byte [body] is sent as written. Other values are encoded as
  /// JSON. ECHO adds a content type when [headers] does not include one.
  EchoMock({
    required String url,
    String? method,
    String? operation,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Object? body,
    Duration delay = Duration.zero,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          operation: operation,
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
    String? operation,
    Duration delay = Duration.zero,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          operation: operation,
          outcome: EchoMockOutcome.connectionError,
          delay: delay,
          enabled: enabled,
        );

  /// Waits for [delay], then sends the real request.
  EchoMock.latency({
    required String url,
    String? method,
    String? operation,
    required Duration delay,
    bool enabled = true,
  }) : this._(
          url: url,
          method: method,
          operation: operation,
          outcome: EchoMockOutcome.latency,
          delay: delay,
          enabled: enabled,
        );

  EchoMock._({
    required String url,
    required String? method,
    required this.operation,
    required this.outcome,
    this.statusCode = 200,
    Map<String, String> headers = const {},
    Uint8List? bodyBytes,
    required this.delay,
    required this.enabled,
  })  : _endpoint = EndpointPattern(url, method),
        headers = Map.unmodifiable(headers),
        bodyBytes = bodyBytes ?? Uint8List(0) {
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError.value(statusCode, 'statusCode');
    }
    if (delay.isNegative) throw ArgumentError.value(delay, 'delay');
  }

  /// The endpoint to match, such as `/orders/*` or `api.example.com/orders`.
  ///
  /// `*` matches any text. A leading slash matches the path on every host, and
  /// a host without a path matches all its paths. Scheme and query are ignored.
  String get url => _endpoint.url;

  /// The HTTP method to match, or null for every method.
  String? get method => _endpoint.method;

  /// The GraphQL operation name to match, or null for every operation.
  final String? operation;
  final EchoMockOutcome outcome;
  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
  final Duration delay;
  final bool enabled;
  final EndpointPattern _endpoint;

  /// The response body as text, for editing and JSON decoding.
  String get bodyText => utf8.decode(bodyBytes, allowMalformed: true);

  bool matches(String method, Uri uri, {String? operation}) =>
      enabled &&
      (this.operation == null || this.operation == operation) &&
      _endpoint.matches(method, uri);

  EchoMock withEnabled(bool enabled) => EchoMock._(
        url: url,
        method: method,
        operation: operation,
        outcome: outcome,
        statusCode: statusCode,
        headers: headers,
        bodyBytes: bodyBytes,
        delay: delay,
        enabled: enabled,
      );

  /// The same outcome for a different endpoint.
  EchoMock forEndpoint(String url, {String? method, String? operation}) =>
      EchoMock._(
        url: url,
        method: method,
        operation: operation,
        outcome: outcome,
        statusCode: statusCode,
        headers: headers,
        bodyBytes: bodyBytes,
        delay: delay,
        enabled: enabled,
      );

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
