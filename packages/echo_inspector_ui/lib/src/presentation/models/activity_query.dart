import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'inspection_entry.dart';

/// Compiles words and structured filters once per search change.
bool Function(InspectionEntry) compileActivityQuery(String input) {
  final terms = RegExp(r'[^\s"]*"[^"]*"|\S+')
      .allMatches(input.toLowerCase())
      .map((match) => match[0]!.replaceAll('"', ''))
      .toList();
  return (entry) => terms.every((term) {
        final event = entry.event;
        final split = term.indexOf(':');
        final field = split < 0 ? '' : term.substring(0, split);
        final value = split < 0 ? term : term.substring(split + 1);
        if (value.isEmpty) return true;
        return switch (field) {
          'status' => matchesStatus(entry, value),
          'method' => entry.isHttp && event.label.toLowerCase() == value,
          'phase' => event.phase.name.toLowerCase() == value,
          'event' =>
            entry.socketEventName?.toLowerCase().contains(value) ?? false,
          'host' => entry.origin.toLowerCase().contains(value),
          'path' => entry.path.toLowerCase().contains(value),
          'flow' ||
          'trace' =>
            (entry.trace?.label.toLowerCase() ?? '').contains(value),
          'source' => value == 'native'
              ? event.isNative
              : event.source.name.toLowerCase() == value,
          'client' =>
            (entry.sent?.client ?? event.client)?.toLowerCase() == value,
          'platform' => entry.platform?.name == value,
          'protocol' => event.protocol.name.toLowerCase() == value ||
              event.protocol.displayName.toLowerCase() == value,
          _ => [
              event.label,
              entry.socketEventName,
              phaseLabel(event.phase),
              event.url,
              event.statusCode,
              event.protocol.displayName,
              entry.trace?.label,
              event.details,
              if (event.phase == NetworkPhase.console) event.payload,
              event.source.name,
              entry.request?.url,
            ].join(' ').toLowerCase().contains(term),
        };
      });
}

bool matchesStatus(InspectionEntry entry, String value) {
  if (value == 'error') return entry.failed;
  if (value == 'pending') return entry.pending;
  if (value == 'cancelled') return entry.cancelled;
  if (value == 'partial') return entry.partial && !entry.failed;
  final status = entry.event.statusCode;
  if (status == null) return false;
  if (RegExp(r'^[1-5]xx$').hasMatch(value)) {
    return (status ~/ 100).toString() == value[0];
  }
  return status.toString() == value;
}

String statusLabel(InspectionEntry entry) {
  final event = entry.event;
  if (entry.cancelled) return 'Cancelled';
  if (entry.failed && (event.statusCode ?? 0) < 400) {
    return 'Error';
  }
  if (entry.partial && !entry.failed) return 'Partial';
  if (event.statusCode case final code?) return '$code';
  if (entry.pending) return 'Pending';
  return phaseLabel(event.phase);
}

String graphQlOutcomeLabel(GraphQlOutcome? outcome) => switch (outcome) {
      GraphQlOutcome.success => 'Success',
      GraphQlOutcome.partial => 'Partial',
      GraphQlOutcome.failure => 'Failed',
      null => 'Unavailable',
    };
