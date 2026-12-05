import 'dart:collection';

import 'inspection_entry.dart';

typedef _Endpoint = (
  String method,
  String scheme,
  String host,
  int port,
  String path
);

final class FlowRequestComparison {
  const FlowRequestComparison({this.before, this.after});

  final InspectionEntry? before;
  final InspectionEntry? after;

  bool get added => before == null;
  bool get removed => after == null;
  bool get failed => after?.failed ?? false;

  Duration? get durationChange {
    final previous = before;
    final current = after;
    if (previous == null ||
        current == null ||
        previous.pending ||
        current.pending ||
        previous.cancelled ||
        current.cancelled) {
      return null;
    }
    final baseline = previous.duration;
    final candidate = current.duration;
    return baseline == null || candidate == null ? null : candidate - baseline;
  }

  bool get slower => (durationChange ?? Duration.zero) > Duration.zero;
  bool get highlighted => added || removed || failed || slower;
}

/// Matches each endpoint in occurrence order within its own run.
///
/// Query values often contain per-run state or cache busters. Request IDs and
/// session IDs also belong to the capture they came from.
List<FlowRequestComparison> compareFlowRequests(
  List<InspectionEntry> before,
  List<InspectionEntry> after,
) {
  final queues = <_Endpoint, Queue<InspectionEntry>>{};
  final unmatched = before.toSet();
  for (final entry in before) {
    queues.putIfAbsent(_endpoint(entry), Queue.new).addLast(entry);
  }

  final rows = <FlowRequestComparison>[];
  for (final entry in after) {
    final candidates = queues[_endpoint(entry)];
    final previous = candidates == null || candidates.isEmpty
        ? null
        : candidates.removeFirst();
    unmatched.remove(previous);
    rows.add(FlowRequestComparison(before: previous, after: entry));
  }
  rows.addAll(unmatched.map((entry) => FlowRequestComparison(before: entry)));
  return [
    ...rows.where((row) => row.highlighted),
    ...rows.where((row) => !row.highlighted),
  ];
}

_Endpoint _endpoint(InspectionEntry entry) {
  final uri = Uri.tryParse(entry.sent?.url ?? entry.event.url ?? '');
  final path = uri?.path ?? entry.path;
  return (
    (entry.sent?.label ?? entry.event.label).toUpperCase(),
    uri?.scheme ?? '',
    uri?.host ?? '',
    uri?.port ?? 0,
    path.isEmpty ? '/' : path,
  );
}
