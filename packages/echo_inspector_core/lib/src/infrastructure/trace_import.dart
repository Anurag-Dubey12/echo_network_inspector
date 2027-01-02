import 'dart:convert';

import '../application/graphql_outcome_classifier.dart';
import '../application/socket_event_fields.dart';
import '../domain/enums/graphql_outcome.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_platform.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';
import 'trace_limits.dart';

/// Reads a version 1 ECHO snapshot in its original event order.
///
/// This restores captured values as stored in the file. The returned events
/// are independent of any live recorder. Invalid or unsupported captures
/// throw [FormatException] without returning a partial history.
List<NetworkEvent> decodeEchoTrace(String json) {
  checkEchoCaptureSize(json);
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    // Avoid printing decoder errors that can quote captured data.
    throw const FormatException('The capture contains invalid JSON.');
  }
  if (decoded is! Map<String, Object?> || decoded['version'] is! int) {
    throw const FormatException('Choose an ECHO capture JSON file.');
  }
  if (decoded['version'] != 1) {
    throw const FormatException('This ECHO capture version is unsupported.');
  }
  final events = decoded['events'];
  if (events is! List) {
    throw const FormatException('The capture is missing its event list.');
  }
  if (events.length > maxEchoCaptureEvents) throw echoCaptureEventLimitError;

  final restored = <NetworkEvent>[];
  final ids = <int>{};
  for (var index = 0; index < events.length; index++) {
    try {
      final event = decodeTraceEvent(events[index]);
      if (!ids.add(event.id)) throw const FormatException();
      restored.add(event);
    } on FormatException {
      throw FormatException('Invalid event at position ${index + 1}.');
    }
  }
  return List.unmodifiable(restored);
}

/// Reads one event written by the exporter.
NetworkEvent decodeTraceEvent(Object? value) {
  if (value is! Map<String, Object?>) throw const FormatException();
  final time = DateTime.tryParse(_required<String>(value, 'time'));
  if (time == null) throw const FormatException();

  final trace = _optional<Map<String, Object?>>(value, 'trace');
  final headers = _optional<Map<String, Object?>>(value, 'headers');
  final elapsedUs = _optional<int>(value, 'elapsedUs');
  final headersElapsedUs = _optional<int>(value, 'headersElapsedUs');
  final streamElapsedUs = _optional<int>(value, 'streamElapsedUs');
  final bodyBytes = _optional<int>(value, 'bodyBytes');
  final protocol = _readEnum(NetworkProtocol.values, value, 'protocol');
  final phase = _readEnum(NetworkPhase.values, value, 'phase');
  final payload = _optional<String>(value, 'payload');
  final outcome = value['graphQlOutcome'] != null
      ? _readEnum(GraphQlOutcome.values, value, 'graphQlOutcome')
      : protocol == NetworkProtocol.graphQl &&
              (phase == NetworkPhase.response || phase == NetworkPhase.error)
          ? classifyGraphQlResponse(payload, 32768)
          : null;
  if ((bodyBytes ?? 0) < 0 ||
      (headersElapsedUs ?? 0) < 0 ||
      (streamElapsedUs ?? 0) < 0) {
    throw const FormatException();
  }

  return NetworkEvent(
    id: _required<int>(value, 'id'),
    session: _required<int>(value, 'session'),
    time: time,
    source: _readEnum(NetworkSource.values, value, 'source'),
    platform: switch (_optional<String>(value, 'platform')) {
      'web' => NetworkPlatform.web,
      _ => null,
    },
    protocol: protocol,
    phase: phase,
    label: _required<String>(value, 'label'),
    socketEventName: switch (_optional<String>(value, 'socketEventName')) {
      final name? => validatedSocketEventName(name),
      null => null,
    },
    trace: trace == null
        ? null
        : NetworkTrace(
            _required<int>(trace, 'id'),
            _required<String>(trace, 'label'),
          ),
    url: _optional<String>(value, 'url'),
    statusCode: _optional<int>(value, 'statusCode'),
    graphQlOutcome: outcome,
    elapsed: elapsedUs == null ? null : Duration(microseconds: elapsedUs),
    headersElapsed: headersElapsedUs == null
        ? null
        : Duration(microseconds: headersElapsedUs),
    streamElapsed: streamElapsedUs == null
        ? null
        : Duration(microseconds: streamElapsedUs),
    client: _optional<String>(value, 'client'),
    screen: _optional<String>(value, 'screen'),
    isolate: _optional<String>(value, 'isolate'),
    bodyBytes: bodyBytes,
    headers: {
      if (headers != null)
        for (final key in headers.keys) key: _required<String>(headers, key),
    },
    details: _optional<String>(value, 'details'),
    payload: payload,
    payloadIncomplete: _optional<bool>(value, 'payloadIncomplete'),
    mocked: _optional<bool>(value, 'mocked') ?? false,
    note: _optional<String>(value, 'note'),
  );
}

T _required<T>(Map<String, Object?> object, String field) =>
    _optional<T>(object, field) ?? (throw const FormatException());

T? _optional<T>(Map<String, Object?> object, String field) {
  final value = object[field];
  if (value == null || value is T) return value as T?;
  throw const FormatException();
}

T _readEnum<T extends Enum>(
  List<T> values,
  Map<String, Object?> object,
  String field,
) {
  final name = _required<String>(object, field);
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw const FormatException();
}
