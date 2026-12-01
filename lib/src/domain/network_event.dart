import 'enums/network_phase.dart';
import 'enums/network_protocol.dart';
import 'enums/network_source.dart';
import 'network_trace.dart';

/// One sanitized entry in the inspector timeline.
///
/// The session groups entries from one request or connection. A trace can
/// correlate several sessions across different clients and execution contexts.
final class NetworkEvent {
  NetworkEvent({
    required this.id,
    required this.session,
    required this.time,
    required this.source,
    required this.protocol,
    required this.phase,
    required this.label,
    this.trace,
    this.url,
    this.statusCode,
    this.elapsed,
    this.client,
    this.bodyBytes,
    Map<String, String> headers = const {},
    this.details,
    this.payload,
  }) : headers = Map.unmodifiable(headers);

  final int id;
  final int session;
  final DateTime time;
  final NetworkSource source;
  final NetworkProtocol protocol;
  final NetworkPhase phase;
  final String label;
  final NetworkTrace? trace;
  final String? url;
  final int? statusCode;
  final Duration? elapsed;
  final String? client;

  /// Body length observed by the adapter, when available.
  final int? bodyBytes;
  final Map<String, String> headers;
  final String? details;
  final String? payload;

  bool get isHttpExchange =>
      (source == NetworkSource.http || source == NetworkSource.webView) &&
      switch (phase) {
        NetworkPhase.request || NetworkPhase.response => true,
        NetworkPhase.error => protocol != NetworkProtocol.webSocket,
        _ => false,
      };
}
