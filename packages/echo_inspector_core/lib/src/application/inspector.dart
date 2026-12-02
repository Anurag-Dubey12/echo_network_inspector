import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier, kDebugMode;

import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';
import 'capture_sanitizer.dart';
import 'capture_timeline.dart';
import 'graphql_outcome_classifier.dart';
part 'network_recorder.dart';

/// Owns the bounded capture history and notifies Flutter views of changes.
///
/// Create one instance for the clients and WebViews you want to observe
/// together. Traffic is recorded in debug builds by default.
class EchoNetworkInspector extends ChangeNotifier {
  EchoNetworkInspector({
    this.enabled = kDebugMode,
    this.maxEvents = 500,
    this.maxPayloadBytes = 8192,
    this.capturePayloads = true,
    this.capturePlainText = false,
    Set<String> sensitiveKeys = const {},
  }) {
    if (maxEvents < 1) throw ArgumentError.value(maxEvents, 'maxEvents');
    if (maxPayloadBytes < 1) {
      throw ArgumentError.value(maxPayloadBytes, 'maxPayloadBytes');
    }
    _timeline = CaptureTimeline(maxEvents);
    _sanitizer = CaptureSanitizer(
      maxPayloadBytes: maxPayloadBytes,
      capturePlainText: capturePlainText,
      sensitiveKeys: sensitiveKeys,
    );
  }

  final bool enabled;
  final int maxEvents;
  final int maxPayloadBytes;
  final bool capturePayloads;
  final bool capturePlainText;
  late final CaptureTimeline _timeline;
  late final CaptureSanitizer _sanitizer;
  final Object _traceKey = Object();
  int _sequence = 0;
  bool _disposed = false;
  bool _notificationScheduled = false;

  bool get isCapturing => enabled && !_disposed;

  /// A snapshot of the capture history, ordered from oldest to newest.
  List<NetworkEvent> get events => _timeline.events;

  /// Creates an action identifier to share across Dart and WebView integrations.
  NetworkTrace createTrace(String label) =>
      NetworkTrace(++_sequence, _sanitizer.label(label));

  /// Associates sessions started in [action] with [trace].
  ///
  /// Dart asynchronous callbacks inherit this context. Supply [trace]
  /// explicitly when work crosses an isolate or a WebView bridge.
  T runInTrace<T>(NetworkTrace trace, T Function() action) =>
      runZoned(action, zoneValues: {_traceKey: trace});

  /// Allocates a session for a request, connection, or logical operation.
  int newSession({NetworkTrace? trace}) {
    final session = beginCaptureSession(trace: trace);
    if (session.trace case final inherited? when isCapturing) {
      _timeline.linkTrace(session.id, inherited);
    }
    return session.id;
  }

  /// Starts an adapter session that carries its trace for its full lifetime.
  ///
  /// Keep this handle with the operation and supply its trace on each record.
  /// The adapter owns its lifetime independently of retained history.
  ({int id, NetworkTrace? trace}) beginCaptureSession({NetworkTrace? trace}) =>
      (
        id: ++_sequence,
        trace: trace ?? Zone.current[_traceKey] as NetworkTrace?,
      );

  /// Creates a recorder for a client that exposes lifecycle callbacks.
  ///
  /// Use this with GraphQL subscriptions, gRPC interceptors, MQTT clients,
  /// webhook handlers, native SDK callbacks, or raw socket streams.
  NetworkRecorder recorder({
    required NetworkProtocol protocol,
    required String label,
    Uri? uri,
    NetworkTrace? trace,
  }) => NetworkRecorder._(
    this,
    protocol: protocol,
    label: label,
    uri: uri,
    trace: trace ?? Zone.current[_traceKey] as NetworkTrace?,
  );

  /// Sanitizes and appends an event reported by an integration.
  ///
  /// Use labels and details for diagnostic metadata. Pass sensitive fields as
  /// keyed headers, query parameters, or structured payloads for redaction.
  void record({
    required int session,
    required NetworkSource source,
    required NetworkPhase phase,
    required String label,
    NetworkProtocol? protocol,
    NetworkTrace? trace,
    Uri? uri,
    int? statusCode,
    Duration? elapsed,
    Duration? headersElapsed,
    Duration? streamElapsed,
    String? client,
    int? bodyBytes,
    Map<String, Object?> headers = const {},
    String? details,
    Object? payload,
    String? contentType,
  }) {
    if (!isCapturing) return;

    final activeTrace = trace ?? _timeline.traceFor(session);
    final traceLabel = activeTrace == null
        ? null
        : _sanitizer.label(activeTrace.label);
    var payloadIncomplete = !capturePayloads && payload != null;
    final preview = capturePayloads
        ? _sanitizer.payload(
            payload,
            contentType,
            onIncomplete: () => payloadIncomplete = true,
          )
        : null;
    _timeline.add(
      NetworkEvent(
        id: ++_sequence,
        session: session,
        time: DateTime.now(),
        source: source,
        protocol:
            protocol ??
            switch (source) {
              NetworkSource.http => NetworkProtocol.http,
              NetworkSource.webSocket => NetworkProtocol.webSocket,
              NetworkSource.webView => NetworkProtocol.webView,
              NetworkSource.protocol => NetworkProtocol.custom,
            },
        trace: activeTrace == null || traceLabel == activeTrace.label
            ? activeTrace
            : NetworkTrace(activeTrace.id, traceLabel!),
        phase: phase,
        label: _sanitizer.label(label),
        url: uri == null ? null : _sanitizer.url(uri),
        statusCode: statusCode,
        graphQlOutcome:
            protocol == NetworkProtocol.graphQl &&
                (phase == NetworkPhase.response || phase == NetworkPhase.error)
            ? classifyGraphQlResponse(payload, maxPayloadBytes)
            : null,
        elapsed: elapsed,
        headersElapsed: headersElapsed,
        streamElapsed: streamElapsed,
        client: client == null ? null : _sanitizer.label(client),
        bodyBytes: bodyBytes,
        headers: _sanitizer.headers(headers),
        details: details == null ? null : _sanitizer.details(details),
        payload: preview,
        payloadIncomplete: payloadIncomplete,
      ),
    );
    _scheduleNotification();
  }

  /// Removes all captured entries and their stored session associations.
  void clear() {
    if (!_disposed && _timeline.clear()) _scheduleNotification();
  }

  void _scheduleNotification() {
    if (_notificationScheduled) return;
    _notificationScheduled = true;
    // Coalesce same-turn events to avoid repeatedly rebuilding a live timeline.
    Future<void>.microtask(() {
      _notificationScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timeline.clear();
    super.dispose();
  }
}
