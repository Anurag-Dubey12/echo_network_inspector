import 'enums/graphql_outcome.dart';
import 'enums/network_phase.dart';
import 'enums/network_platform.dart';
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
    this.socketEventName,
    this.platform,
    this.trace,
    this.url,
    this.statusCode,
    this.graphQlOutcome,
    this.elapsed,
    this.headersElapsed,
    this.streamElapsed,
    this.client,
    this.screen,
    this.isolate,
    this.bodyBytes,
    Map<String, String> headers = const {},
    this.details,
    this.payload,
    this.payloadIncomplete,
    this.mocked = false,
    this.note,
  }) : headers = Map.unmodifiable(headers);

  final int id;
  final int session;
  final DateTime time;
  final NetworkSource source;

  /// Capture runtime, when recorded. Older snapshots may omit this field.
  final NetworkPlatform? platform;
  final NetworkProtocol protocol;
  final NetworkPhase phase;
  final String label;

  /// A named WebSocket message, independent of the body preview.
  final String? socketEventName;
  final NetworkTrace? trace;
  final String? url;
  final int? statusCode;

  /// The operation result, when a GraphQL response envelope was available.
  final GraphQlOutcome? graphQlOutcome;
  final Duration? elapsed;

  /// Time from request start to response headers, when measured separately.
  final Duration? headersElapsed;

  /// Time from response headers to an observed stream termination.
  final Duration? streamElapsed;
  final String? client;

  /// The app screen that was open when the call started, when known.
  final String? screen;

  /// The background isolate that made the call. Null for the main isolate.
  final String? isolate;

  /// Body length observed by the adapter, when available.
  final int? bodyBytes;
  final Map<String, String> headers;
  final String? details;
  final String? payload;

  /// Whether the preview lost body data. Null means the capture predates this flag.
  final bool? payloadIncomplete;

  /// Whether an ECHO mock answered, failed, or delayed this call.
  final bool mocked;

  /// A person's note on a pinned entry. Empty when it is pinned without a note.
  ///
  /// A pinned HTTP call stores the note on its first event.
  final String? note;

  bool get isPinned => note != null;

  /// Whether the call or connection failed. A cancellation is not a failure.
  bool get isFailure =>
      phase != NetworkPhase.cancelled &&
      (phase == NetworkPhase.error ||
          graphQlOutcome == GraphQlOutcome.failure ||
          (statusCode ?? 0) >= 400);

  /// The same entry, pinned with [note] or unpinned with null.
  NetworkEvent withNote(String? note) => NetworkEvent(
        id: id,
        session: session,
        time: time,
        source: source,
        protocol: protocol,
        phase: phase,
        label: label,
        socketEventName: socketEventName,
        platform: platform,
        trace: trace,
        url: url,
        statusCode: statusCode,
        graphQlOutcome: graphQlOutcome,
        elapsed: elapsed,
        headersElapsed: headersElapsed,
        streamElapsed: streamElapsed,
        client: client,
        screen: screen,
        isolate: isolate,
        bodyBytes: bodyBytes,
        headers: headers,
        details: details,
        payload: payload,
        payloadIncomplete: payloadIncomplete,
        mocked: mocked,
        note: note,
      );

  /// Whether the event came from the optional native client bridge.
  bool get isNative =>
      source == NetworkSource.http &&
      const {'OkHttp', 'URLSession'}.contains(client);

  static const appLogClient = 'App log';

  /// Whether this is an application log instead of network traffic.
  bool get isAppLog =>
      client == appLogClient &&
      source == NetworkSource.protocol &&
      phase == NetworkPhase.console;

  /// Whether a WebView page wrote this to its JavaScript console.
  bool get isWebConsole =>
      source == NetworkSource.webView && phase == NetworkPhase.console;

  bool get isHttpExchange =>
      (source == NetworkSource.http || source == NetworkSource.webView) &&
      switch (phase) {
        NetworkPhase.request ||
        NetworkPhase.response ||
        NetworkPhase.cancelled =>
          true,
        NetworkPhase.error => protocol != NetworkProtocol.webSocket,
        _ => false,
      };
}
