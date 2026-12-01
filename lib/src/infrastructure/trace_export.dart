import 'dart:convert';

import '../domain/network_event.dart';

/// Serializes a sanitized history snapshot for sharing and offline inspection.
///
/// The format is versioned and retains all event sources, including WebSocket
/// messages and WebView console entries.
String encodeEchoTrace(Iterable<NetworkEvent> events, {bool pretty = false}) {
  final encoder = pretty
      ? const JsonEncoder.withIndent('  ')
      : const JsonEncoder();
  return encoder.convert({
    'version': 1,
    'events': [
      for (final event in events)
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
          if (event.elapsed case final elapsed?)
            'elapsedUs': elapsed.inMicroseconds,
          if (event.headers.isNotEmpty) 'headers': event.headers,
          'details': ?event.details,
          'payload': ?event.payload,
        },
    ],
  });
}
