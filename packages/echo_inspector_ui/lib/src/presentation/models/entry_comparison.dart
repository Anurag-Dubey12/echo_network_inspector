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
      if (event.url case final value?) 'URL': value,
      if ((entry.sent?.client ?? event.client) case final value?)
        'Client': value,
      if (entry.duration case final duration?)
        'Duration': durationLabel(duration),
      if (capturedBodySize(entry.sent) case final value?) 'Sent': value,
      if (capturedBodySize(entry.result) case final value?) 'Received': value,
      if (event.details case final value?) 'Details': value,
    },
    if (entry.isHttp) ...{
      'Request headers': _headers(entry.sent),
      'Response headers': _headers(entry.result),
      'Body previews': {
        if (entry.sent?.payload case final value?) 'Request body': value,
        if (entry.result?.payload case final value?) 'Response body': value,
      },
    } else ...{
      'Event headers': _headers(event),
      'Payload': {if (event.payload case final value?) 'Captured value': value},
    },
  };
}

Map<String, String> _headers(NetworkEvent? event) => {
      for (final header
          in event?.headers.entries ?? const <MapEntry<String, String>>[])
        header.key.toLowerCase(): header.value,
    };
