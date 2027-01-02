import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'inspection_entry.dart';

/// Compiles words and structured filters once per search change.
bool Function(InspectionEntry) compileActivityQuery(String input) {
  final terms = [
    for (final match
        in RegExp(r'[^\s"]*"[^"]*"|\S+').allMatches(input.toLowerCase()))
      _QueryTerm(match[0]!),
  ];
  if (terms.isEmpty) return (_) => true;
  // Live updates reuse entries, so large bodies are scanned once per query.
  final results = Expando<bool>();
  return (entry) => results[entry] ??=
      terms.every((term) => term.negated != _matchesTerm(entry, term));
}

final class _QueryTerm {
  factory _QueryTerm(String source) {
    final negated = source.length > 1 && source.startsWith('-');
    final text = source.substring(negated ? 1 : 0).replaceAll('"', '');
    final split = text.indexOf(':');
    return _QueryTerm._(
      negated,
      text,
      split < 0 ? '' : text.substring(0, split),
      split < 0 ? text : text.substring(split + 1),
    );
  }

  _QueryTerm._(this.negated, this.text, this.field, this.value);

  final bool negated;
  final String text;
  final String field;
  final String value;

  // A case-insensitive match avoids a lowercase copy of every body.
  late final _textPattern = RegExp(RegExp.escape(text), caseSensitive: false);
  late final _valuePattern = RegExp(RegExp.escape(value), caseSensitive: false);

  bool inBody(InspectionEntry entry, {bool wholeTerm = false}) {
    final pattern = wholeTerm ? _textPattern : _valuePattern;
    return pattern.hasMatch(entry.event.payload ?? '') ||
        pattern.hasMatch(entry.request?.payload ?? '');
  }

  bool inHeaders(InspectionEntry entry, {bool wholeTerm = false}) {
    final pattern = wholeTerm ? _textPattern : _valuePattern;
    return [entry.event, if (entry.request case final sent?) sent].any(
      (event) => event.headers.entries.any(
        (header) => pattern.hasMatch('${header.key}: ${header.value}'),
      ),
    );
  }
}

bool _matchesTerm(InspectionEntry entry, _QueryTerm term) {
  final event = entry.event;
  final value = term.value;
  // An unfinished filter such as `-status:` should not hide every row.
  if (value.isEmpty) return !term.negated;
  return switch (term.field) {
    'status' => matchesStatus(entry, value),
    'body' => term.inBody(entry),
    'header' => term.inHeaders(entry),
    'duration' => _matchesDuration(entry.duration, value),
    'is' => switch (value) {
        'mocked' => entry.mocked,
        'log' => entry.isConsole,
        'pinned' => entry.pinned,
        _ => false,
      },
    'level' => entry.isConsole &&
        (event.label.toLowerCase().startsWith(value) ||
            // A browser calls this level "warn".
            event.isWebConsole && value == 'warning' && event.label == 'warn'),
    'tag' =>
      entry.isLog && (event.details?.toLowerCase().contains(value) ?? false),
    'method' => entry.isHttp && event.label.toLowerCase() == value,
    'phase' => event.phase.name.toLowerCase() == value,
    'event' => entry.socketEventName?.toLowerCase().contains(value) ?? false,
    'host' => entry.origin.toLowerCase().contains(value),
    'path' => entry.path.toLowerCase().contains(value),
    'flow' ||
    'trace' =>
      (entry.trace?.label.toLowerCase() ?? '').contains(value),
    'source' => value == 'native'
        ? event.isNative
        : event.source.name.toLowerCase() == value,
    'note' => entry.note?.toLowerCase().contains(value) ?? false,
    'isolate' => entry.isolate?.toLowerCase().contains(value) ?? false,
    'screen' => _matchesScreen(entry.screen, value),
    'client' => (entry.sent?.client ?? event.client)?.toLowerCase() == value,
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
          entry.screen,
          entry.note,
          entry.isolate,
          event.details,
          event.source.name,
          entry.request?.url,
        ].join(' ').toLowerCase().contains(term.text) ||
        term.inHeaders(entry, wholeTerm: true) ||
        term.inBody(entry, wholeTerm: true),
  };
}

/// A root screen named `/` must not match every other route.
bool _matchesScreen(String? screen, String value) {
  final name = screen?.toLowerCase();
  return name == value || value.length > 1 && (name?.contains(value) ?? false);
}

/// Accepts `>500`, `<500`, or a plain minimum, in milliseconds.
bool _matchesDuration(Duration? duration, String value) {
  final limit = int.tryParse(value.replaceFirst(RegExp('^[<>]'), ''));
  if (duration == null || limit == null) return false;
  return value.startsWith('<')
      ? duration.inMilliseconds < limit
      : duration.inMilliseconds >= limit;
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
