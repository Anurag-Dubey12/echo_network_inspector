import '../domain/network_event.dart';
import '../domain/network_trace.dart';
import 'capture_sanitizer.dart';

/// Applies today's capture policy before a stored event reenters live history.
NetworkEvent restoreCaptureEvent(
  NetworkEvent event,
  CaptureSanitizer sanitizer, {
  required bool capturePayloads,
  int? id,
  int? session,
  NetworkTrace? trace,
  String? isolate,
}) {
  final url = Uri.tryParse(event.url ?? '');
  trace ??= event.trace;
  var incomplete = event.payloadIncomplete == true ||
      !capturePayloads && event.payload != null;
  String? mediaType;
  for (final field in event.headers.entries) {
    if (field.key.toLowerCase() == 'content-type') {
      mediaType = field.value;
      break;
    }
  }
  final preview = capturePayloads
      ? event.isAppLog && event.payload != null
          ? sanitizer.logText(
              event.payload!,
              onIncomplete: () => incomplete = true,
            )
          : event.isWebConsole && event.payload != null
              ? sanitizer.consoleText(
                  event.payload,
                  onIncomplete: () => incomplete = true,
                )
              : sanitizer.payload(
                  event.payload,
                  mediaType,
                  onIncomplete: () => incomplete = true,
                )
      : null;
  return NetworkEvent(
    id: id ?? event.id,
    session: session ?? event.session,
    time: event.time,
    source: event.source,
    platform: event.platform,
    protocol: event.protocol,
    phase: event.phase,
    label: sanitizer.label(event.label),
    url: event.url == null || url == null ? null : sanitizer.url(url),
    trace: trace == null
        ? null
        : NetworkTrace(trace.id, sanitizer.label(trace.label)),
    // Older snapshots lack the source field for a name. An app may now use
    // stricter rules for any name key, so carry only names safe under all three.
    socketEventName: event.socketEventName == null
        ? null
        : sanitizer.restoredSocketEventName(event.socketEventName!),
    statusCode: event.statusCode,
    graphQlOutcome: event.graphQlOutcome,
    elapsed: event.elapsed,
    headersElapsed: event.headersElapsed,
    streamElapsed: event.streamElapsed,
    client: event.client == null ? null : sanitizer.label(event.client!),
    screen: event.screen == null ? null : sanitizer.label(event.screen!),
    bodyBytes: event.bodyBytes,
    headers: sanitizer.headers(event.headers),
    details: event.details == null ? null : sanitizer.details(event.details!),
    payload: preview,
    payloadIncomplete: incomplete,
    isolate: isolate ?? event.isolate,
    mocked: event.mocked,
    note: event.note,
  );
}
