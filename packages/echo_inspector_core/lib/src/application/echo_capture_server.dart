import 'dart:convert';

import '../domain/echo_mock.dart';
import '../domain/endpoint_pattern.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import 'capture_sanitizer.dart';
import 'http_capture_metadata.dart';

/// Answers calls with the HTTP responses saved in an ECHO capture.
///
/// Repeated calls receive their responses in capture order, and the last one
/// keeps repeating. Redacted values stay redacted in the served bodies.
final class EchoCaptureServer {
  factory EchoCaptureServer(List<NetworkEvent> events, {String? name}) {
    final exchanges = <_Exchange>[];
    final latest = <int, _Exchange>{};
    for (final event in events) {
      if (!event.isHttpExchange ||
          event.source != NetworkSource.http ||
          event.isNative) {
        continue;
      }
      if (event.phase == NetworkPhase.request) {
        // A later request can reuse its session and starts a new exchange.
        exchanges.add(latest[event.session] = _Exchange(event));
      } else {
        var exchange = latest[event.session];
        if (exchange == null) {
          exchanges.add(exchange = latest[event.session] = _Exchange(null));
        }
        exchange.result = event;
      }
    }

    final replies = <_Reply>[];
    var skipped = 0;
    for (final exchange in exchanges) {
      final reply = _reply(exchange);
      if (reply == null) {
        skipped++;
      } else {
        replies.add(reply);
      }
    }
    return EchoCaptureServer._(name, replies, skipped);
  }

  /// Serves [mocks] in order, for tests. Each keeps its own matching rules.
  EchoCaptureServer.fromMocks(List<EchoMock> mocks, {this.name})
      : _replies = [for (final mock in mocks) _MockReply(mock)],
        skippedCount = 0;

  EchoCaptureServer._(this.name, this._replies, this.skippedCount);

  final String? name;
  final List<_Reply> _replies;

  /// Calls left out because they were unfinished, streamed, or not fully saved.
  final int skippedCount;
  int get responseCount => _replies.length;

  /// The saved responses as mocks for the endpoints they answer.
  List<EchoMock> get responses => [for (final reply in _replies) reply.rule];

  /// Starts every endpoint from its first saved response again.
  void restart() {
    for (final reply in _replies) {
      reply.used = false;
    }
  }

  /// Takes the next saved response for a call.
  EchoMock? next(String method, Uri uri, {String? operation}) {
    _Reply? last;
    for (final reply in _replies) {
      if (!reply.matches(method, uri, operation)) continue;
      if (!reply.used) {
        reply.used = true;
        return reply.mock;
      }
      last = reply;
    }
    return last?.mock;
  }

  static _Reply? _reply(_Exchange exchange) {
    final result = exchange.result;
    final call = exchange.request ?? result;
    final url = call?.url;
    final uri = Uri.tryParse(url ?? '');
    if (result == null ||
        call == null ||
        url!.endsWith('…') ||
        uri == null ||
        uri.host.isEmpty ||
        result.phase == NetworkPhase.cancelled ||
        !const {NetworkProtocol.http, NetworkProtocol.graphQl}
            .contains(result.protocol)) {
      return null;
    }
    final status = result.statusCode;
    final EchoMock mock;
    if (status == null) {
      if (result.phase != NetworkPhase.error) return null;
      mock = EchoMock.connectionError(url: '*');
    } else {
      if (result.payloadIncomplete == true || status < 100 || status > 599) {
        return null;
      }
      mock = EchoMock(
        url: '*',
        statusCode: status,
        headers: {
          for (final MapEntry(:key, :value) in result.headers.entries)
            // The stored text is decoded, and masked headers carry no meaning.
            if (!const {
                  'content-length',
                  'content-encoding',
                  'transfer-encoding',
                  'connection',
                }.contains(key.toLowerCase()) &&
                value != CaptureSanitizer.redactedValue &&
                !value.endsWith('…'))
              key: value,
        },
        body: result.payload,
      );
    }
    return _SavedReply(
      method: call.label.toUpperCase(),
      uri: uri,
      operation: _operation(call),
      mock: mock,
    );
  }

  static String? _operation(NetworkEvent call) {
    if (call.protocol != NetworkProtocol.graphQl) return null;
    try {
      return graphQlOperation(jsonDecode(call.payload ?? 'null'));
    } on FormatException {
      return null;
    }
  }
}

final class _Exchange {
  _Exchange(this.request);
  final NetworkEvent? request;
  NetworkEvent? result;
}

sealed class _Reply {
  /// What the client receives.
  EchoMock get mock;

  /// The same answer as a rule for its endpoint.
  EchoMock get rule;
  bool used = false;

  bool matches(String method, Uri uri, String? operation);
}

final class _MockReply extends _Reply {
  _MockReply(this.mock);

  @override
  final EchoMock mock;

  @override
  EchoMock get rule => mock;

  @override
  bool matches(String method, Uri uri, String? operation) =>
      mock.matches(method, uri, operation: operation);
}

final class _SavedReply extends _Reply {
  _SavedReply({
    required this.method,
    required this.uri,
    required this.operation,
    required this.mock,
  }) : _query = _parameters(uri);

  final String method;
  final Uri uri;
  final String? operation;
  @override
  final EchoMock mock;
  final Map<String, List<String>> _query;

  @override
  EchoMock get rule => mock.forEndpoint(
        '${endpointHost(uri)}${_path(uri)}',
        method: method,
        operation: operation,
      );

  @override
  bool matches(String method, Uri uri, String? operation) {
    if (this.method != method.toUpperCase() ||
        this.operation != operation ||
        endpointHost(this.uri) != endpointHost(uri) ||
        _path(this.uri) != _path(uri)) {
      return false;
    }
    final query = _parameters(uri);
    if (query.length != _query.length) return false;
    for (final MapEntry(:key, :value) in _query.entries) {
      final actual = query[key];
      if (actual == null) return false;
      if (value.length == 1 &&
          const {CaptureSanitizer.redactedValue, '[OMITTED]'}
              .contains(value.single)) {
        continue; // The original value was never saved, so accept any.
      }
      if (actual.join('\u0000') != value.join('\u0000')) return false;
    }
    return true;
  }

  static String _path(Uri uri) => uri.path.isEmpty ? '/' : uri.path;

  static Map<String, List<String>> _parameters(Uri uri) {
    try {
      return uri.queryParametersAll;
    } on FormatException {
      return {
        '': [uri.query],
      };
    }
  }
}
