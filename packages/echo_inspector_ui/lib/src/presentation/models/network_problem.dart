import 'package:echo_inspector_core/echo_inspector_core.dart';

import '../enums/problem_kind.dart';
import 'api_change.dart';
import 'inspection_entry.dart';
import 'login_flow.dart';
import 'traffic_insight.dart';

/// Calls to one endpoint that share a pattern worth fixing.
final class NetworkProblem {
  NetworkProblem({
    required this.kind,
    required this.endpoint,
    required this.summary,
    required List<InspectionEntry> calls,
  }) : calls = List.unmodifiable(calls);

  final ProblemKind kind;
  final String endpoint;
  final String summary;
  final List<InspectionEntry> calls;
}

const _slowCall = Duration(seconds: 1);
const _largeBody = 1024 * 1024;

/// Finds slow, oversized, failing, and repeated calls in a capture.
///
/// Calls changed by an ECHO simulation are left out, because their result says
/// nothing about the real server.
List<NetworkProblem> findNetworkProblems(List<InspectionEntry> entries) {
  final calls =
      entries.where((entry) => entry.isHttp && !entry.mocked).toList();
  final endpoints = <String, List<InspectionEntry>>{};
  for (final call in calls) {
    if (call.pending || call.cancelled || call.origin.isEmpty) continue;
    endpoints.putIfAbsent(_endpoint(call), () => []).add(call);
  }
  final problems = <NetworkProblem>[];
  for (final MapEntry(key: endpoint, value: matches) in endpoints.entries) {
    void report(
      ProblemKind kind,
      List<InspectionEntry> calls,
      String summary,
    ) =>
        problems.add(NetworkProblem(
          kind: kind,
          endpoint: endpoint,
          summary: summary,
          calls: calls,
        ));

    final failed = matches.where((call) => call.failed).toList();
    if (failed.length >= 2) {
      report(ProblemKind.failing, failed,
          '${failed.length} of ${matches.length} calls failed');
    }
    final slow = matches
        .where((call) =>
            call.event.protocol != NetworkProtocol.serverSentEvents &&
            (call.duration ?? Duration.zero) >= _slowCall)
        .toList();
    if (slow.isNotEmpty) {
      final slowest =
          slow.map((call) => call.duration!).reduce((a, b) => a > b ? a : b);
      report(ProblemKind.slow, slow,
          '${_calls(slow.length)} · slowest ${durationLabel(slowest)}');
    }
    final large =
        matches.where((call) => _responseSize(call) >= _largeBody).toList();
    if (large.isNotEmpty) {
      final largest = large.map(_responseSize).reduce((a, b) => a > b ? a : b);
      report(ProblemKind.large, large,
          '${_calls(large.length)} · largest ${byteLabel(largest)}');
    }
  }
  for (final insight in findTrafficInsights(calls)) {
    problems.add(NetworkProblem(
      kind:
          insight.possibleNPlusOne ? ProblemKind.fanOut : ProblemKind.duplicate,
      endpoint: insight.endpoint,
      summary: _calls(insight.calls.length),
      calls: insight.calls,
    ));
  }
  for (final change in findApiChanges(entries)) {
    problems.add(NetworkProblem(
      kind: ProblemKind.changed,
      endpoint: change.endpoint,
      summary: _changes(change.changes),
      calls: [change.call],
    ));
  }
  final loop = findRefreshLoop(entries);
  if (loop.isNotEmpty) {
    problems.add(NetworkProblem(
      kind: ProblemKind.refreshLoop,
      endpoint: _endpoint(loop.first),
      summary: '${loop.length} refreshes',
      calls: loop,
    ));
  }
  return problems
    ..sort((a, b) {
      final urgency = a.kind.index.compareTo(b.kind.index);
      return urgency != 0 ? urgency : b.calls.length.compareTo(a.calls.length);
    });
}

String _endpoint(InspectionEntry call) {
  return '${call.event.label} ${call.origin}${endpointPath(call.path)}';
}

// Dio hands over decoded JSON without its size, so use the captured text then.
int _responseSize(InspectionEntry call) =>
    capturedBodyBytes(call.result) ?? call.result?.payload?.length ?? 0;

String _changes(List<String> changes) => changes.length <= 3
    ? changes.join(', ')
    : '${changes.take(3).join(', ')} and ${changes.length - 3} more';

String _calls(int count) => '$count ${count == 1 ? 'call' : 'calls'}';
