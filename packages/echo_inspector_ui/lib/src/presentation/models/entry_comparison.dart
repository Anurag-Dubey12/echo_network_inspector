import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'activity_query.dart';
import 'inspection_entry.dart';

typedef FieldChange = ({String label, String? before, String? after});

/// Compares sanitized values, including events with no request/response pair.
Map<String, List<FieldChange>> compareEntries(
  InspectionEntry before,
  InspectionEntry after,
) {
  final left = _fields(before);
  final right = _fields(after);
  return {
    for (final section in {...left.keys, ...right.keys})
      section: _diff(left[section] ?? const {}, right[section] ?? const {}),
  }..removeWhere((_, changes) => changes.isEmpty);
}

List<FieldChange> _diff(Map<String, String> left, Map<String, String> right) =>
    [
      for (final label in {...left.keys, ...right.keys})
        if (left[label] != right[label])
          (label: label, before: left[label], after: right[label]),
    ];

Map<String, Map<String, String>> _fields(InspectionEntry entry) {
  final event = entry.event;
  return {
    'Overview': {
      'Operation': event.label,
      'Source': event.source.name,
      'Protocol': event.protocol.displayName,
      'Outcome': entry.isHttp ? phaseLabel(event.phase) : statusLabel(entry),
      if (event.statusCode case final code? when entry.isHttp)
        'HTTP status': '$code',
      if (event.protocol == NetworkProtocol.graphQl)
        'GraphQL outcome': graphQlOutcomeLabel(event.graphQlOutcome),
      'URL': ?event.url,
      'Client': ?(entry.sent?.client ?? event.client),
      if (entry.duration case final duration?)
        'Duration': durationLabel(duration),
      'Sent': ?capturedBodySize(entry.sent),
      'Received': ?capturedBodySize(entry.result),
      'Details': ?event.details,
    },
    if (entry.isHttp) ...{
      'Request headers': _headers(entry.sent),
      'Response headers': _headers(entry.result),
      'Body previews': {
        'Request body': ?entry.sent?.payload,
        'Response body': ?entry.result?.payload,
      },
    } else ...{
      'Event headers': _headers(event),
      'Payload': {'Captured value': ?event.payload},
    },
  };
}

Map<String, String> _headers(NetworkEvent? event) => {
  for (final header
      in event?.headers.entries ?? const <MapEntry<String, String>>[])
    header.key.toLowerCase(): header.value,
};
