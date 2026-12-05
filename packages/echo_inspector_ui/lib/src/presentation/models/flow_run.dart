import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// The retained HTTP requests of a single run, frozen when comparison starts.
final class FlowRun {
  FlowRun(this.trace, this.source, Iterable<InspectionEntry> requests)
      : requests = List.unmodifiable(requests);

  final NetworkTrace trace;
  final String source;
  final List<InspectionEntry> requests;

  String get title => '${trace.label} · run ${trace.id}';

  String get description {
    final count = requests.length;
    return '$source · $count ${count == 1 ? 'request' : 'requests'}';
  }
}

List<FlowRun> buildFlowRuns(Iterable<InspectionEntry> entries, String source) {
  final byRun = <int, List<InspectionEntry>>{};
  for (final entry in entries) {
    if (entry.trace case final flow? when entry.isHttp) {
      byRun.putIfAbsent(flow.id, () => []).add(entry);
    }
  }
  return [
    for (final requests in byRun.values.toList().reversed)
      FlowRun(requests.first.trace!, source, requests),
  ];
}
