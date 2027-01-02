import '../enums/login_outcome.dart';
import 'inspection_entry.dart';

/// A rejected call, the token refresh it caused, and the next try.
final class LoginFlow {
  LoginFlow._();

  final List<InspectionEntry> rejected = [];
  final List<InspectionEntry> refreshes = [];
  final List<InspectionEntry> retries = [];

  Iterable<InspectionEntry> get calls =>
      [...rejected, ...refreshes, ...retries];
  DateTime get start => calls.first.start;

  LoginOutcome get outcome {
    if (refreshes.isEmpty) return LoginOutcome.notRefreshed;
    if (calls.any((call) => call.pending)) return LoginOutcome.running;
    if (refreshes.every((call) => call.failed || call.cancelled)) {
      return LoginOutcome.refreshFailed;
    }
    if (retries.isEmpty) return LoginOutcome.refreshed;
    return retries.any(_isRejected)
        ? LoginOutcome.stillRejected
        : LoginOutcome.recovered;
  }
}

final _refreshPath = RegExp(
  r'(?:^|[/_.-])(?:refresh|re-?auth|renew|tokens?|oauth2?)(?:$|[/_.-])'
  r'|refresh[_-]?token',
  caseSensitive: false,
);
final _signInPath =
    RegExp(r'log-?in|sign-?in|log-?out|sign-?out', caseSensitive: false);
const _nearby = Duration(seconds: 30);
const _loopWindow = Duration(minutes: 1);
const _loopLength = 3;

bool _isRejected(InspectionEntry call) => call.event.statusCode == 401;

bool _isRefresh(InspectionEntry call) =>
    const {'POST', 'PUT'}.contains(call.event.label) &&
    !_signInPath.hasMatch(call.path) &&
    _refreshPath.hasMatch(call.path);

/// Groups 401 responses, token refreshes, and the calls sent again.
///
/// A refresh is a POST or PUT whose path mentions a token or refresh. Calls
/// answered by an ECHO mock count, since testing this flow is a common reason
/// to mock a 401.
List<LoginFlow> findLoginFlows(List<InspectionEntry> entries) {
  final calls = entries.where((entry) => entry.isHttp).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final flows = <LoginFlow>[];
  final waiting = <InspectionEntry>[];
  for (final call in calls) {
    if (_isRefresh(call)) {
      // A second refresh at the same moment belongs to the first one.
      final running = flows.lastOrNull;
      if (running != null &&
          running.refreshes.isNotEmpty &&
          call.start.isBefore(_end(running.refreshes.first))) {
        running.refreshes.add(call);
        continue;
      }
      final flow = LoginFlow._()..refreshes.add(call);
      waiting.removeWhere((rejected) {
        // A call sent before the refresh can still be rejected during it.
        final related = call.start.difference(_end(rejected)).abs() <= _nearby;
        if (related) flow.rejected.add(rejected);
        return related;
      });
      flows.add(flow);
      continue;
    }
    final flow = flows.lastOrNull;
    if (flow != null &&
        flow.rejected.any((rejected) => _sameCall(rejected, call)) &&
        !flow.retries.any((retry) => _sameCall(retry, call)) &&
        !call.start.isBefore(_end(flow.refreshes.first)) &&
        call.start.difference(_end(flow.refreshes.first)) <= _nearby) {
      flow.retries.add(call);
    }
    if (_isRejected(call) && !_signInPath.hasMatch(call.path)) {
      waiting.add(call);
    }
  }
  final retried = {for (final flow in flows) ...flow.retries};
  for (final call in waiting) {
    // The flow already shows that its retry was rejected.
    if (!retried.contains(call)) flows.add(LoginFlow._()..rejected.add(call));
  }
  return flows..sort((a, b) => a.start.compareTo(b.start));
}

/// Refreshes that repeat within a minute, which usually never ends.
List<InspectionEntry> findRefreshLoop(List<InspectionEntry> entries) {
  final flows = findLoginFlows(entries)
      .where((flow) => flow.refreshes.isNotEmpty)
      .toList();
  for (var last = _loopLength - 1; last < flows.length; last++) {
    final first = flows[last - _loopLength + 1];
    if (flows[last].start.difference(first.start) <= _loopWindow) {
      return [for (final flow in flows) ...flow.refreshes];
    }
  }
  return const [];
}

DateTime _end(InspectionEntry call) => call.event.time;

bool _sameCall(InspectionEntry a, InspectionEntry b) =>
    a.event.label == b.event.label && a.origin == b.origin && a.path == b.path;
