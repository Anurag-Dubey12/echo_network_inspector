part of 'inspector.dart';

/// Records a single protocol operation or connection from client callbacks.
///
/// The recorder shares the inspector's redaction and retention policy. The
/// application continues to own the underlying connection and message stream.
final class NetworkRecorder {
  NetworkRecorder._(
    this._inspector, {
    required this.protocol,
    required this.label,
    this.uri,
    this.trace,
  }) : session = _inspector.newSession(trace: trace);

  final EchoNetworkInspector _inspector;
  final int session;
  final NetworkProtocol protocol;
  final String label;
  final Uri? uri;
  final NetworkTrace? trace;

  /// Records an individual phase with optional protocol metadata.
  void record(
    NetworkPhase phase, {
    Object? payload,
    Map<String, Object?> headers = const {},
    String? contentType,
    String? details,
    int? statusCode,
    Duration? elapsed,
  }) {
    final source = switch (protocol) {
      NetworkProtocol.http => NetworkSource.http,
      NetworkProtocol.webSocket => NetworkSource.webSocket,
      NetworkProtocol.webView => NetworkSource.webView,
      _ => NetworkSource.protocol,
    };
    _inspector.record(
      session: session,
      source: source,
      protocol: protocol,
      trace: trace,
      phase: phase,
      label: label,
      uri: uri,
      headers: headers,
      contentType: contentType,
      payload: payload,
      details: details,
      statusCode: statusCode,
      elapsed: elapsed,
    );
  }

  /// Wraps an incoming stream without changing its subscription behavior.
  Stream<T> observeIncoming<T>(Stream<T> stream) => stream.map((message) {
    record(NetworkPhase.received, payload: message);
    return message;
  });

  /// Wraps an outgoing stream without creating an additional subscription.
  Stream<T> observeOutgoing<T>(Stream<T> stream) => stream.map((message) {
    record(NetworkPhase.sent, payload: message);
    return message;
  });
}
