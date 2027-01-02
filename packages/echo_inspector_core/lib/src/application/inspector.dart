import 'dart:async';
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, kDebugMode, protected;

import '../domain/echo_capture_filter.dart';
import '../domain/echo_history_store.dart';
import '../domain/echo_log_handler.dart';
import '../domain/echo_mock.dart';
import '../domain/echo_replay_request.dart';
import '../domain/enums/echo_log_level.dart';
import '../domain/enums/echo_pause_stage.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import '../domain/network_failure_handler.dart';
import '../domain/network_trace.dart';
import '../infrastructure/trace_import.dart';
import 'app_log_capture.dart';
import 'background.dart';
import 'capture_event_factory.dart';
import 'capture_history_writer.dart';
import 'capture_sanitizer.dart';
import 'capture_timeline.dart';
import 'console_printer.dart';
import 'echo_breakpoints.dart';
import 'echo_mocks.dart';
import 'echo_sockets.dart';
import 'ignored_sessions.dart';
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
    bool showOverlayBubble = true,
    bool showSensitiveValues = true,
    this.maxEvents = 500,
    this.maxPayloadBytes = 0,
    this.maxRetainedBytes = 64 * 1024 * 1024,
    bool capturePayloads = true,
    this.safeMode = false,
    this.onFailure,
    this.onLog,
    this.filter,
    this.printToConsole = false,
    this.capturePlainText = false,
    this.replayHandler,
    this.allowReplayMutations = false,
    Set<String> sensitiveKeys = const {},
  })  : showOverlayBubble = showOverlayBubble && !safeMode,
        showSensitiveValues = showSensitiveValues && !safeMode,
        capturePayloads = capturePayloads && !safeMode {
    if (maxEvents < 1) throw ArgumentError.value(maxEvents, 'maxEvents');
    if (maxPayloadBytes < 0) {
      throw ArgumentError.value(maxPayloadBytes, 'maxPayloadBytes');
    }
    if (maxRetainedBytes < 0) {
      throw ArgumentError.value(maxRetainedBytes, 'maxRetainedBytes');
    }
    _timeline = CaptureTimeline(maxEvents, maxRetainedBytes);
    _captures = CaptureEventFactory(
      maxPayloadBytes: maxPayloadBytes,
      capturePayloads: this.capturePayloads,
      capturePlainText: capturePlainText,
      sensitiveKeys: sensitiveKeys,
      keepRealValues: this.showSensitiveValues && enabled,
      metadataOnly: safeMode,
    );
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

  /// Keeps only failed calls, without anything that can identify a person.
  ///
  /// Meant for a released app together with `enabled: true` and [onFailure].
  /// Headers, bodies, queries, logs, and record IDs in paths are never stored,
  /// the floating counter is hidden, and mocks and breakpoints do nothing. A
  /// stream that breaks after it started is not reported.
  final bool safeMode;

  /// Runs after each failed call, for example to add it to a crash report.
  ///
  /// The event is redacted in the same way as [events]. ECHO itself sends
  /// nothing anywhere.
  final NetworkFailureHandler? onFailure;

  /// Runs after each app log, for example to add it to a crash report.
  ///
  /// The text is in [NetworkEvent.payload], masked as in [events]. Logs that
  /// the handler itself writes are left out. Safe mode records no logs.
  final EchoLogHandler? onLog;

  /// Calls and logs to leave out of the capture.
  final EchoCaptureFilter? filter;

  /// Also prints each finished call and each [log] to the computer's console.
  ///
  /// Logs from [captureAppLogs] are already there, so they are not repeated.
  final bool printToConsole;

  /// Optional app transport. Replay uses the redacted capture.
  final EchoReplayHandler? replayHandler;
  final bool allowReplayMutations;
  int _restoredThrough = -1;
  CaptureHistoryWriter? _history;
  bool _openingHistory = false;
  late final CaptureTimeline _timeline;
  late final CaptureEventFactory _captures;
  CaptureSanitizer get _sanitizer => _captures.sanitizer;
  final Object _traceKey = Object();
  int _sequence = 0;
  bool _disposed = false;
  bool _notificationScheduled = false;
  bool _handlingLog = false;

  late final _ignored = IgnoredSessions(filter);

  bool get isCapturing => enabled && !_disposed;

  /// Mock responses, failures, and delays for instrumented Dart HTTP clients.
  final EchoMocks mocks = EchoMocks();

  /// The rule an HTTP adapter should apply. Null whenever capture is inactive.
  ///
  /// Call once per request, because a capture server advances on each call.
  EchoMock? mockFor(String method, Uri uri, {String? operation}) =>
      isCapturing && !safeMode
          ? mocks.resolve(method, uri, operation: operation)
          : null;

  /// Whether a mock or breakpoint could change this call.
  bool canSimulate(String method, Uri uri) =>
      isCapturing &&
      !safeMode &&
      (mocks.mayApply(method, uri) ||
          EchoPauseStage.values
              .any((stage) => breakpoints.matches(stage, method, uri)));

  /// Breakpoints that hold calls for editing.
  final EchoBreakpoints breakpoints = EchoBreakpoints();

  bool shouldPause(EchoPauseStage stage, String method, Uri uri) =>
      isCapturing && !safeMode && breakpoints.matches(stage, method, uri);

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

  /// Open WebSockets that can receive simulated messages.
  final EchoSockets sockets = EchoSockets();

  /// The screen to store with new traffic. Null when it is not known.
  String? get currentScreen => null;

  /// A snapshot of the capture history, ordered from oldest to newest.
  List<NetworkEvent> get events => _timeline.events;

  /// An image body kept for live viewing only. It never enters exports.
  Uint8List? imageForDisplay(NetworkEvent event) => _captures.imageFor(event);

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
  }) =>
      _log(
        message,
        level: level,
        tag: tag,
        error: error,
        stackTrace: stackTrace,
        print: printToConsole,
      );

  void _log(
    String message, {
    required EchoLogLevel level,
    String? tag,
    Object? error,
    StackTrace? stackTrace,
    bool print = false,
  }) {
    if (!isCapturing ||
        safeMode ||
        _handlingLog ||
        (filter?.ignoresLog(level, message, tag) ?? false)) {
      return;
    }
    final session = beginCaptureSession();
    final (event, size) = _captures.log(
      id: ++_sequence,
      session: session.id,
      trace: session.trace,
      level: level,
      tag: tag,
      screen: currentScreen,
      text: [
        message,
        if (error != null) 'Error: $error',
        if (stackTrace != null) '$stackTrace'.trimRight(),
      ].join('\n'),
    );
    _append(event, size);
    if (print) printConsoleEvent(event);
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
    final stop = startAppLogCapture(_log);
    return () {
      stop();
      _stopLogs = null;
    };
  }

  void _append(NetworkEvent event, int size) {
    if (event.isFailure && !event.isAppLog) {
      if (onFailure case final handler?) {
        // An error in the handler must not reach the app's own call.
        scheduleMicrotask(() => handler(event));
      }
    } else if (safeMode && event.phase != NetworkPhase.request) {
      if (event.isHttpExchange) _timeline.discard(event.session);
      return;
    }
    _timeline.add(event, size: size);
    if (event.isAppLog && onLog != null) {
      scheduleMicrotask(() => _report(event));
    }
    onRecorded(event);
    _history?.schedule(() => events);
    _scheduleNotification();
  }

  void _report(NetworkEvent log) {
    // A handler that prints would otherwise record its own output forever.
    _handlingLog = true;
    try {
      onLog?.call(log);
    } finally {
      _handlingLog = false;
    }
  }

  bool _ignores(int session, Uri? uri) =>
      _ignored.contains(session, uri, listed: _timeline.hasRequest(session));

  /// Runs for each stored event. Subclasses can forward it elsewhere.
  @protected
  void onRecorded(NetworkEvent event) {}

  /// Adds an event that an inspector in another isolate already redacted.
  void recordFromIsolate(
    NetworkEvent event, {
    required String name,
    required int session,
    NetworkTrace? trace,
  }) {
    if (!isCapturing ||
        event.isHttpExchange &&
            event.phase != NetworkPhase.request &&
            !_timeline.hasRequest(session) ||
        _ignores(session, Uri.tryParse(event.url ?? ''))) {
      return;
    }
    final safe = restoreCaptureEvent(
      event,
      _sanitizer,
      capturePayloads: capturePayloads,
      id: ++_sequence,
      session: session,
      trace: trace,
      isolate: _sanitizer.label(name),
    );
    _append(safe, safe.payload?.length ?? 0);
  }

  /// Keeps an entry when older ones are dropped and when traffic is cleared.
  ///
  /// The [note] is saved and shared with the capture as written. Pin the entry
  /// again to change it.
  void pin(NetworkEvent event, {String note = ''}) =>
      _setNote(event, note.trim());

  void unpin(NetworkEvent event) => _setNote(event, null);

  void _setNote(NetworkEvent event, String? note) {
    final start = _timeline.rowStart(event);
    if (!isCapturing || start == null || start.note == note) return;
    final copy = start.withNote(note);
    _captures.movePreviews(start, copy);
    _timeline.replace(start, copy);
    _history?.schedule(() => events);
    _scheduleNotification();
  }

  /// Header values for a live detail page. Use [events] for exports.
  Map<String, String> headersForDisplay(NetworkEvent event) =>
      _captures.headersFor(event);

  /// Body preview for a live detail page. Use [events] for exports.
  String? payloadForDisplay(NetworkEvent event) => _captures.payloadFor(event);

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
  /// exchange so it cannot reappear after eviction or clearing. [time] defaults
  /// to now.
  void record({
    required int session,
    required NetworkSource source,
    required NetworkPhase phase,
    required String label,
    DateTime? time,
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
        requiresRetainedRequest && !_timeline.hasRequest(session) ||
        _ignores(session, uri)) {
      return;
    }

    final (event, size) = _captures.traffic(
      id: ++_sequence,
      session: session,
      source: source,
      phase: phase,
      time: time,
      label: label,
      protocol: protocol,
      trace: trace ?? _timeline.traceFor(session),
      uri: uri,
      statusCode: statusCode,
      elapsed: elapsed,
      headersElapsed: headersElapsed,
      streamElapsed: streamElapsed,
      client: client,
      bodyBytes: bodyBytes,
      headers: headers,
      details: details,
      payload: payload,
      contentType: contentType,
      socketEventFields: socketEventFields,
      mocked: mocked,
      // A result can arrive after the user left the screen that asked for it.
      screen: switch (phase) {
        NetworkPhase.response ||
        NetworkPhase.error ||
        NetworkPhase.cancelled =>
          null,
        _ => currentScreen,
      },
    );
    _append(event, size);
    if (printToConsole) {
      printConsoleEvent(event, start: _timeline.rowStart(event));
    }
  }

  /// Removes captured entries and their stored session associations.
  ///
  /// Pinned entries stay. Call [unpin] to let one go.
  void clear() {
    if (_disposed) return;
    _sequence++; // Invalidate a history read that started before this clear.
    if (!_timeline.hasPins) _captures.clearPreviews();
    if (_timeline.clear(keepPinned: true)) _scheduleNotification();
    _history?.saveLater(events);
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
    _captures.clearPreviews();
    _timeline.clear();
    mocks.dispose();
    breakpoints.dispose();
    sockets.dispose();
    super.dispose();
  }
}
