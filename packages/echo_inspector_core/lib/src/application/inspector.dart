import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show ChangeNotifier, kDebugMode, kIsWeb;

import '../domain/echo_history_store.dart';
import '../domain/echo_mock.dart';
import '../domain/echo_replay_request.dart';
import '../domain/enums/echo_log_level.dart';
import '../domain/enums/echo_pause_stage.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_platform.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';
import '../infrastructure/background.dart';
import '../infrastructure/trace_import.dart';
import 'app_log_capture.dart';
import 'capture_history_writer.dart';
import 'capture_sanitizer.dart';
import 'capture_timeline.dart';
import 'echo_breakpoints.dart';
import 'echo_mocks.dart';
import 'graphql_outcome_classifier.dart';
import 'json_preview.dart';
import 'replay_preview.dart';
import 'restore_capture_event.dart';
part 'network_recorder.dart';

/// Owns the bounded capture history and notifies Flutter views of changes.
///
/// Create one instance for the clients and WebViews you want to observe
/// together. Traffic is recorded in debug builds by default.
class EchoNetworkInspector extends ChangeNotifier {
  EchoNetworkInspector({
    this.enabled = kDebugMode,
    this.showOverlayBubble = true,
    this.showSensitiveValues = true,
    this.maxEvents = 500,
    this.maxPayloadBytes = 0,
    this.maxRetainedBytes = 64 * 1024 * 1024,
    this.capturePayloads = true,
    this.capturePlainText = false,
    this.replayHandler,
    this.allowReplayMutations = false,
    Set<String> sensitiveKeys = const {},
  }) {
    if (maxEvents < 1) throw ArgumentError.value(maxEvents, 'maxEvents');
    if (maxPayloadBytes < 0) {
      throw ArgumentError.value(maxPayloadBytes, 'maxPayloadBytes');
    }
    if (maxRetainedBytes < 0) {
      throw ArgumentError.value(maxRetainedBytes, 'maxRetainedBytes');
    }
    _timeline = CaptureTimeline(maxEvents, maxRetainedBytes);
    _sanitizer = CaptureSanitizer(
      maxPayloadBytes: maxPayloadBytes,
      capturePlainText: capturePlainText,
      sensitiveKeys: sensitiveKeys,
    );
    _displaySanitizer = showSensitiveValues && enabled
        ? CaptureSanitizer(
            maxPayloadBytes: maxPayloadBytes,
            capturePlainText: capturePlainText,
            sensitiveKeys: sensitiveKeys,
            redactSensitiveValues: false,
          )
        : null;
  }

  final bool enabled;

  /// Whether a mounted ECHO overlay displays its floating counter.
  ///
  /// Turning this off leaves network capture and manual inspector access active.
  final bool showOverlayBubble;

  /// Shows sensitive headers and body fields in live inspector details.
  ///
  /// ECHO copy actions, exports, replay and saved history use redacted events.
  final bool showSensitiveValues;

  /// Maximum retained rows. An HTTP exchange counts as one row.
  ///
  /// Application logs have a separate limit of the same size.
  final int maxEvents;

  /// Maximum bytes per captured payload. Defaults to zero for no byte limit.
  final int maxPayloadBytes;

  /// Approximate memory budget for all retained bodies, or 0 for no budget.
  ///
  /// The oldest completed rows leave first. Pending calls and the newest row
  /// always stay, so one body larger than the budget remains available.
  final int maxRetainedBytes;
  final bool capturePayloads;
  final bool capturePlainText;

  /// Optional app transport. Replay uses the redacted capture.
  final EchoReplayHandler? replayHandler;
  final bool allowReplayMutations;
  int _restoredThrough = -1;
  CaptureHistoryWriter? _history;
  bool _openingHistory = false;
  late final CaptureTimeline _timeline;
  late final CaptureSanitizer _sanitizer;
  late final CaptureSanitizer? _displaySanitizer;
  var _displayPreviews = Expando<_DisplayPreview>();
  var _images = Expando<Uint8List>();
  final Object _traceKey = Object();
  int _sequence = 0;
  bool _disposed = false;
  bool _notificationScheduled = false;

  bool get isCapturing => enabled && !_disposed;

  /// Mock responses, failures, and delays for instrumented Dart HTTP clients.
  final EchoMocks mocks = EchoMocks();

  /// The rule an HTTP adapter should apply. Null whenever capture is inactive.
  ///
  /// Call once per request, because a capture server advances on each call.
  EchoMock? mockFor(String method, Uri uri, {String? operation}) =>
      isCapturing ? mocks.resolve(method, uri, operation: operation) : null;

  /// Breakpoints that hold calls for editing.
  final EchoBreakpoints breakpoints = EchoBreakpoints();

  bool shouldPause(EchoPauseStage stage, String method, Uri uri) =>
      isCapturing && breakpoints.matches(stage, method, uri);

  /// Holds a call for an HTTP adapter and returns the user's decision.
  ///
  /// The editor shows real values when [showSensitiveValues] is on. Otherwise
  /// sensitive headers are masked and a body that contains them is read-only.
  Future<EchoPauseDecision> pauseCall({
    required EchoPauseStage stage,
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    int? statusCode,
    Future<void>? cancelled,
  }) {
    final hidesBody = !showSensitiveValues &&
        body != null &&
        (_sanitizer
                .payload(body, 'application/json', onIncomplete: () {})
                ?.contains(CaptureSanitizer.redactedValue) ??
            false);
    return breakpoints.hold(
      stage: stage,
      method: method,
      url: _sanitizer.url(uri),
      headers: showSensitiveValues ? headers : _sanitizer.headers(headers),
      body: hidesBody ? null : body,
      statusCode: statusCode,
      cancelled: cancelled,
    );
  }

  /// A snapshot of the capture history, ordered from oldest to newest.
  List<NetworkEvent> get events => _timeline.events;

  /// An image body kept for live viewing only. It never enters exports.
  Uint8List? imageForDisplay(NetworkEvent event) => _images[event];

  /// Whether [event] came from saved history instead of this session.
  bool isRestored(NetworkEvent event) => event.id <= _restoredThrough;

  /// Retained traffic rows. An HTTP request and its result count once, and
  /// application logs are not included.
  int get entryCount => _timeline.entryCount;

  /// Adds an application log beside the traffic it relates to.
  ///
  /// Logs inside [runInTrace] join its flow. Recognized `key: value` secrets
  /// and bearer tokens are masked in copies, exports, and saved history. Other
  /// text is kept as written, so leave secrets and personal data out of logs.
  void log(
    String message, {
    EchoLogLevel level = EchoLogLevel.info,
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!isCapturing) return;
    final session = beginCaptureSession();
    final text = [
      message,
      if (error != null) 'Error: $error',
      if (stackTrace != null) '$stackTrace'.trimRight(),
    ].join('\n');
    var incomplete = !capturePayloads;
    final preview = capturePayloads
        ? _sanitizer.logText(text, onIncomplete: () => incomplete = true)
        : null;
    final trace = session.trace;
    final event = NetworkEvent(
      id: ++_sequence,
      session: session.id,
      time: DateTime.now(),
      source: NetworkSource.protocol,
      platform: kIsWeb ? NetworkPlatform.web : null,
      protocol: NetworkProtocol.custom,
      phase: NetworkPhase.console,
      label: level.label,
      client: NetworkEvent.appLogClient,
      trace: trace == null
          ? null
          : NetworkTrace(trace.id, _sanitizer.label(trace.label)),
      details: tag == null ? null : _sanitizer.details(tag),
      payload: preview,
      payloadIncomplete: incomplete,
    );
    final display = preview?.contains(CaptureSanitizer.redactedValue) == true
        ? _displaySanitizer?.logText(text, onIncomplete: () {})
        : null;
    if (display != null) {
      _displayPreviews[event] = _DisplayPreview(payload: display);
    }
    _append(event, (preview?.length ?? 0) + (display?.length ?? 0));
  }

  /// Logs debugPrint output, Flutter errors, and uncaught errors automatically.
  ///
  /// Existing handlers keep running. Set up a crash reporter first if it
  /// replaces the error handlers. Plain `print` output is not included. The
  /// capture ends when the returned callback runs or the inspector is disposed.
  void Function() captureAppLogs() {
    if (!isCapturing) return () {};
    return _stopLogs ??= _startLogs();
  }

  void Function()? _stopLogs;

  void Function() _startLogs() {
    final stop = startAppLogCapture(this);
    return () {
      stop();
      _stopLogs = null;
    };
  }

  void _append(NetworkEvent event, int size) {
    _timeline.add(event, size: size);
    _history?.schedule(() => events);
    _scheduleNotification();
  }

  /// Header values for a live detail page. Use [events] for exports.
  Map<String, String> headersForDisplay(NetworkEvent event) =>
      _displayPreviews[event]?.headers ?? event.headers;

  /// Body preview for a live detail page. Use [events] for exports.
  String? payloadForDisplay(NetworkEvent event) =>
      _displayPreviews[event]?.payloadFor(event) ?? event.payload;

  /// Rows evicted since capture started or traffic was last cleared.
  int get droppedEntries => _timeline.droppedEntries;

  /// Restores a private snapshot and enables autosave. Call before attaching
  /// adapters, and await completion before starting captured traffic.
  Future<void> attachHistory(
    EchoHistoryStore store, {
    void Function(Object, StackTrace)? onError,
  }) async {
    if (!isCapturing) return;
    if (_history != null || _openingHistory || events.isNotEmpty) {
      throw StateError('Attach history once, before starting capture.');
    }
    _openingHistory = true;
    final before = _sequence;
    try {
      final snapshot = await store.read();
      final restored = snapshot == null
          ? const <NetworkEvent>[]
          : await runOnText(decodeEchoTrace, snapshot);
      if (!isCapturing || _sequence != before) {
        throw StateError('Traffic changed while stored history was loading.');
      }
      for (final event in restored) {
        final safe = restoreCaptureEvent(
          event,
          _sanitizer,
          capturePayloads: capturePayloads,
        );
        for (final id in [safe.id, safe.session, safe.trace?.id ?? 0]) {
          if (id > _sequence) _sequence = id;
        }
        _timeline.add(safe, size: safe.payload?.length ?? 0);
      }
      _restoredThrough = _sequence;
      _history = CaptureHistoryWriter(store, onError);
      if (restored.isNotEmpty) {
        // Rewrite with the current retention and redaction policy.
        _history!.schedule(() => events);
        _scheduleNotification();
      }
    } finally {
      _openingHistory = false;
    }
  }

  /// Commits a snapshot immediately and reports any storage error to the caller.
  Future<void> flushHistory() async => _history?.save(events);

  /// Builds a replay only for a retained request captured in this session.
  EchoReplayRequest? prepareReplay(NetworkEvent request) {
    if (!isCapturing ||
        replayHandler == null ||
        request.id <= _restoredThrough ||
        !identical(_timeline.eventWithId(request.id), request) ||
        !_timeline.hasCompletedRequest(request.session)) {
      return null;
    }
    return buildReplayRequest(request, allowMutations: allowReplayMutations);
  }

  /// Reconstructs a captured request and sends it with the configured handler.
  Future<void> replay(NetworkEvent request) async {
    final preview = prepareReplay(request);
    if (preview == null) throw StateError('This request cannot be replayed.');
    await runInTrace(createTrace('Replay'), () => replayHandler!(preview));
  }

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
  }) =>
      NetworkRecorder._(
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
  /// Adapters can set [requiresRetainedRequest] for updates to a recorded
  /// exchange so it cannot reappear after eviction or clearing.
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
    Map<String, String>? socketEventFields,
    bool requiresRetainedRequest = false,
    bool mocked = false,
  }) {
    if (!isCapturing ||
        requiresRetainedRequest && !_timeline.hasRequest(session)) {
      return;
    }

    final eventProtocol = protocol ??
        switch (source) {
          NetworkSource.http => NetworkProtocol.http,
          NetworkSource.webSocket => NetworkProtocol.webSocket,
          NetworkSource.webView => NetworkProtocol.webView,
          NetworkSource.protocol => NetworkProtocol.custom,
        };

    final activeTrace = trace ?? _timeline.traceFor(session);
    final traceLabel =
        activeTrace == null ? null : _sanitizer.label(activeTrace.label);
    var payloadIncomplete = !capturePayloads && payload != null;
    final hidden = _displaySanitizer == null ? null : <HiddenJson>[];
    final preview = capturePayloads
        ? _sanitizer.payload(
            payload,
            contentType,
            onIncomplete: () => payloadIncomplete = true,
            hidden: hidden,
          )
        : null;
    final event = NetworkEvent(
      id: ++_sequence,
      session: session,
      time: DateTime.now(),
      source: source,
      platform: kIsWeb ? NetworkPlatform.web : null,
      protocol: eventProtocol,
      trace: activeTrace == null || traceLabel == activeTrace.label
          ? activeTrace
          : NetworkTrace(activeTrace.id, traceLabel!),
      phase: phase,
      label: _sanitizer.label(label),
      socketEventName: eventProtocol == NetworkProtocol.webSocket &&
              (phase == NetworkPhase.sent || phase == NetworkPhase.received)
          ? _sanitizer.socketEventName(socketEventFields ?? payload)
          : null,
      url: uri == null ? null : _sanitizer.url(uri),
      statusCode: statusCode,
      graphQlOutcome: protocol == NetworkProtocol.graphQl &&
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
      mocked: mocked,
    );
    var retainedSize = preview?.length ?? 0;
    if (_displaySanitizer case final display?) {
      final displayHeaders =
          event.headers.containsValue(CaptureSanitizer.redactedValue)
              ? display.headers(headers)
              : null;
      final revealed = hidden!.isNotEmpty;
      final displayPayload = !revealed &&
              (preview?.contains(CaptureSanitizer.redactedValue) ?? false)
          ? display.payload(payload, contentType, onIncomplete: () {})
          : null;
      if (displayHeaders != null || displayPayload != null || revealed) {
        // Keep live previews separate so they never enter storage or exports.
        _displayPreviews[event] = _DisplayPreview(
          headers: displayHeaders,
          payload: displayPayload,
          hidden: hidden,
        );
        retainedSize += displayPayload?.length ?? 0;
        for (final item in hidden) {
          retainedSize += item.value.length;
        }
      }
    }
    if (_imageBytes(payload, contentType) case final image?) {
      _images[event] = image;
      retainedSize += image.length;
    }
    _append(event, retainedSize);
  }

  static const _maxImageBytes = 5 * 1024 * 1024;

  Uint8List? _imageBytes(Object? payload, String? contentType) {
    if (!capturePayloads ||
        payload is! Uint8List ||
        payload.isEmpty ||
        payload.length > _maxImageBytes ||
        maxPayloadBytes > 0 && payload.length > maxPayloadBytes) {
      return null;
    }
    final type = contentType?.trimLeft().toLowerCase() ?? '';
    return type.startsWith('image/') && !type.startsWith('image/svg')
        ? payload
        : null;
  }

  /// Removes all captured entries and their stored session associations.
  void clear() {
    if (_disposed) return;
    _sequence++; // Invalidate a history read that started before this clear.
    _displayPreviews = Expando();
    _images = Expando();
    if (_timeline.clear()) _scheduleNotification();
    _history?.saveLater(const []);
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
    _stopLogs?.call();
    _disposed = true;
    _history?.finish(events);
    _displayPreviews = Expando();
    _images = Expando();
    _timeline.clear();
    mocks.dispose();
    breakpoints.dispose();
    super.dispose();
  }
}

/// Real values for a live detail screen, kept apart from the saved event.
final class _DisplayPreview {
  _DisplayPreview({this.headers, String? payload, List<HiddenJson>? hidden})
      : _payload = payload,
        _hidden = hidden ?? const [];

  final Map<String, String>? headers;
  String? _payload;
  List<HiddenJson> _hidden;

  /// Most calls are never opened, so the full text is built on first use.
  String? payloadFor(NetworkEvent event) {
    if (_hidden.isNotEmpty) {
      _payload = revealJson(event.payload!, _hidden);
      _hidden = const [];
    }
    return _payload;
  }
}
