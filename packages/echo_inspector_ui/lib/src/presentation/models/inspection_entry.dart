import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';

/// An HTTP exchange or a single stream and console event in the inspector.
final class InspectionEntry {
  InspectionEntry(this.event, {this.request});

  final NetworkEvent event;
  final NetworkEvent? request;

  /// The application event name in a captured WebSocket message, if present.
  late final String? socketEventName =
      event.socketEventName ?? _socketEventName(event);

  bool get mocked => event.mocked || (request?.mocked ?? false);
  bool get isLog => event.isAppLog;

  /// An app log or a WebView console message.
  bool get isConsole => isLog || event.isWebConsole;
  bool get isHttp => event.isHttpExchange;
  bool get pending => isHttp && event.phase == NetworkPhase.request;
  bool get cancelled => event.phase == NetworkPhase.cancelled;
  bool get partial => event.graphQlOutcome == GraphQlOutcome.partial;
  bool get graphQlOutcomeUnavailable =>
      event.protocol == NetworkProtocol.graphQl &&
      event.phase == NetworkPhase.response &&
      event.graphQlOutcome == null &&
      (event.statusCode ?? 0) ~/ 100 == 2;
  bool get failed =>
      event.isFailure ||
      isLog && event.label == EchoLogLevel.error.label ||
      event.isWebConsole && event.label == 'error';
  String? get note => request?.note ?? event.note;
  bool get pinned => note != null;
  String? get isolate => request?.isolate ?? event.isolate;
  NetworkEvent? get result => isHttp && !pending ? event : null;
  NetworkEvent? get sent => request ?? (pending ? event : null);
  DateTime get start =>
      request?.time ??
      (event.elapsed == null
          ? event.time
          : event.time.subtract(event.elapsed!));
  Duration? get duration => event.elapsed;
  int get session => event.session;
  NetworkPlatform? get platform => event.platform ?? request?.platform;
  NetworkTrace? get trace => event.trace ?? request?.trace;
  String? get screen => request?.screen ?? event.screen;
  late final Uri? uri = Uri.tryParse(event.url ?? request?.url ?? '');
  String get path {
    final value = uri?.path;
    if (value == null || value.isEmpty) {
      return uri?.hasAuthority == true ? '/' : '';
    }
    return value;
  }

  String get title => path.isEmpty ? event.label : path;
  String get origin => uri?.host ?? '';

  bool? get usesTls => switch (uri?.scheme) {
        'https' || 'wss' => true,
        'http' || 'ws' => false,
        _ => null,
      };
}

String? _socketEventName(NetworkEvent event) {
  final payload = event.payload;
  if (event.protocol != NetworkProtocol.webSocket ||
      (event.phase != NetworkPhase.sent &&
          event.phase != NetworkPhase.received) ||
      payload == null ||
      !payload.trimLeft().startsWith('{')) {
    return null;
  }

  // Use the retained preview so names follow the same redaction and limits.
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) return null;
    for (final key in const ['event', 'type', 'action']) {
      final value = decoded[key];
      if (value is! String) continue;
      final name = value.trim();
      if (name.isNotEmpty && name != '[REDACTED]' && name != '[Truncated]') {
        return name;
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

String? capturedHeader(NetworkEvent? event, String name) {
  for (final header
      in event?.headers.entries ?? const <MapEntry<String, String>>[]) {
    if (header.key.toLowerCase() == name) return header.value;
  }
  return null;
}

/// Uses the observed body length, or the declared length when available.
String? capturedBodySize(NetworkEvent? event) {
  final size = capturedBodyBytes(event);
  return size == null ? null : byteLabel(size);
}

int? capturedBodyBytes(NetworkEvent? event) {
  final size = event?.bodyBytes ??
      int.tryParse(capturedHeader(event, 'content-length') ?? '');
  return size == null || size < 0 ? null : size;
}

String byteLabel(int size) {
  if (size < 1024) return '$size B';
  if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KiB';
  return '${(size / (1024 * 1024)).toStringAsFixed(1)} MiB';
}

/// Pairs HTTP starts with their results while keeping stream events separate.
///
/// Live and imported timelines share this projection and retain the original
/// request position when a result arrives. Streaming responses can publish
/// headers first, followed by a later cancellation or failure for that call.
/// Rows are reused until their events change, so socket names, parsed URLs, and
/// search results are computed once instead of on every live update.
List<InspectionEntry> buildInspectionEntries(List<NetworkEvent> events) {
  final entries = <InspectionEntry>[];
  final exchanges = <int, int>{};
  for (final event in events) {
    if (event.isHttpExchange) {
      if (event.phase != NetworkPhase.request) {
        if (exchanges[event.session] case final index?) {
          entries[index] = _entryFor(event, request: entries[index].sent);
          continue;
        }
      }
      exchanges[event.session] = entries.length;
    }
    entries.add(_entryFor(event));
  }
  return entries;
}

final _entries = Expando<InspectionEntry>();

InspectionEntry _entryFor(NetworkEvent event, {NetworkEvent? request}) {
  final existing = _entries[event];
  if (existing != null && identical(existing.request, request)) return existing;
  return _entries[event] = InspectionEntry(event, request: request);
}

String phaseLabel(NetworkPhase phase) => switch (phase) {
      NetworkPhase.request => 'Request',
      NetworkPhase.response => 'Response',
      NetworkPhase.connecting => 'Connecting',
      NetworkPhase.opened => 'Opened',
      NetworkPhase.sent => 'Sent',
      NetworkPhase.received => 'Received',
      NetworkPhase.closed => 'Closed',
      NetworkPhase.error => 'Error',
      NetworkPhase.console => 'Console',
      NetworkPhase.cancelled => 'Cancelled',
    };

/// Advances an open entry without changing the selected request.
/// A later request sharing the session starts a different exchange.
InspectionEntry refreshDetails(
  InspectionEntry current,
  Iterable<NetworkEvent> sessionEvents,
) {
  var latest = current;
  for (final event in sessionEvents) {
    // Pinning replaces an event with a copy that carries the note.
    if (event.id == latest.request?.id || event.id == latest.event.id) {
      final sent = event.id == latest.request?.id;
      latest = InspectionEntry(
        sent ? latest.event : event,
        request: sent ? event : latest.request,
      );
      continue;
    }
    if (!event.isHttpExchange || event.id <= current.event.id) continue;
    if (event.phase == NetworkPhase.request) break;
    latest = InspectionEntry(event, request: latest.sent);
  }
  return latest;
}

String eventTime(DateTime time) {
  final local = time.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  final fraction = local.millisecond.toString().padLeft(3, '0');
  return '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}.$fraction';
}

String durationLabel(Duration value) => value.inMilliseconds < 1000
    ? '${value.inMilliseconds} ms'
    : '${(value.inMilliseconds / 1000).toStringAsFixed(2)} s';
