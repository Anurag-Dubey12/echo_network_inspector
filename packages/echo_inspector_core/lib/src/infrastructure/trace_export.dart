import 'dart:convert';

import '../domain/network_event.dart';
import 'trace_limits.dart';

/// Serializes a sanitized history snapshot for sharing and offline inspection.
///
/// The format is versioned and retains all event sources, including WebSocket
/// messages and WebView console entries.
/// Snapshots outside the import budget throw [FormatException].
String encodeEchoTrace(Iterable<NetworkEvent> events, {bool pretty = false}) {
  final snapshot = events
      .take(maxEchoCaptureEvents + 1)
      .toList(growable: false);
  if (snapshot.length > maxEchoCaptureEvents) throw echoCaptureEventLimitError;
  final encoder = pretty
      ? const JsonEncoder.withIndent('  ')
      : const JsonEncoder();
  final json = encoder.convert({
    'version': 1,
    'events': [
      for (final event in snapshot)
        {
          'id': event.id,
          'session': event.session,
          'time': event.time.toUtc().toIso8601String(),
          'source': event.source.name,
          'protocol': event.protocol.name,
          'phase': event.phase.name,
          'label': event.label,
          if (event.trace case final trace?)
            'trace': {'id': trace.id, 'label': trace.label},
          'url': ?event.url,
          'statusCode': ?event.statusCode,
          'graphQlOutcome': ?event.graphQlOutcome?.name,
          if (event.elapsed case final elapsed?)
            'elapsedUs': elapsed.inMicroseconds,
          if (event.headersElapsed case final elapsed?)
            'headersElapsedUs': elapsed.inMicroseconds,
          if (event.streamElapsed case final elapsed?)
            'streamElapsedUs': elapsed.inMicroseconds,
          'client': ?event.client,
          'bodyBytes': ?event.bodyBytes,
          if (event.headers.isNotEmpty) 'headers': event.headers,
          'details': ?event.details,
          'payload': ?event.payload,
          'payloadIncomplete': ?event.payloadIncomplete,
        },
    ],
  });
  checkEchoCaptureSize(json);
  return json;
}
