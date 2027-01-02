import 'dart:convert';

import '../domain/network_event.dart';
import 'trace_limits.dart';

/// Serializes a sanitized history snapshot for sharing and offline inspection.
///
/// The format is versioned and retains all event sources, including WebSocket
/// messages and WebView console entries.
/// Snapshots outside the import budget throw [FormatException].
String encodeEchoTrace(Iterable<NetworkEvent> events, {bool pretty = false}) {
  final snapshot =
      events.take(maxEchoCaptureEvents + 1).toList(growable: false);
  if (snapshot.length > maxEchoCaptureEvents) throw echoCaptureEventLimitError;
  final encoder =
      pretty ? const JsonEncoder.withIndent('  ') : const JsonEncoder();
  final json = encoder.convert({
    'version': 1,
    'events': [
      for (final event in snapshot) encodeTraceEvent(event),
    ],
  });
  checkEchoCaptureSize(json);
  return json;
}

/// One event as plain values, which can also cross isolates.
Map<String, Object?> encodeTraceEvent(NetworkEvent event) => {
      'id': event.id,
      'session': event.session,
      'time': event.time.toUtc().toIso8601String(),
      'source': event.source.name,
      if (event.platform case final platform?) 'platform': platform.name,
      'protocol': event.protocol.name,
      'phase': event.phase.name,
      'label': event.label,
      if (event.socketEventName case final value?) 'socketEventName': value,
      if (event.trace case final trace?)
        'trace': {'id': trace.id, 'label': trace.label},
      if (event.url case final value?) 'url': value,
      if (event.statusCode case final value?) 'statusCode': value,
      if (event.graphQlOutcome?.name case final value?) 'graphQlOutcome': value,
      if (event.elapsed case final elapsed?)
        'elapsedUs': elapsed.inMicroseconds,
      if (event.headersElapsed case final elapsed?)
        'headersElapsedUs': elapsed.inMicroseconds,
      if (event.streamElapsed case final elapsed?)
        'streamElapsedUs': elapsed.inMicroseconds,
      if (event.client case final value?) 'client': value,
      if (event.screen case final value?) 'screen': value,
      if (event.isolate case final value?) 'isolate': value,
      if (event.bodyBytes case final value?) 'bodyBytes': value,
      if (event.headers.isNotEmpty) 'headers': {...event.headers},
      if (event.details case final value?) 'details': value,
      if (event.payload case final value?) 'payload': value,
      if (event.payloadIncomplete case final value?) 'payloadIncomplete': value,
      if (event.mocked) 'mocked': true,
      if (event.note case final value?) 'note': value,
    };
