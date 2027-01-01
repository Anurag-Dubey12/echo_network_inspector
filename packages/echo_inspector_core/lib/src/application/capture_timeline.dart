import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';

/// Retains a bounded number of HTTP exchanges and standalone events.
final class CaptureTimeline {
  CaptureTimeline(this.capacity, [this.maxBytes = 0]);

  final int capacity;

  /// Budget for retained body text. Zero means unlimited.
  final int maxBytes;
  final _groups = <int, List<NetworkEvent>>{};
  final _httpGroups = <int, int>{};
  final _events = <int, NetworkEvent>{};
  final _sessionTraces = <int, NetworkTrace>{};
  final _sizes = <int, int>{};
  List<NetworkEvent>? _snapshot;
  int _bytes = 0;
  int _logs = 0;
  int droppedEntries = 0;

  /// Returns the same snapshot until the timeline changes.
  List<NetworkEvent> get events =>
      _snapshot ??= List.unmodifiable(_events.values);
  int get entryCount => _groups.length - _logs;
  NetworkEvent? eventWithId(int id) => _events[id];

  bool hasCompletedRequest(int session) {
    final group = _groups[_httpGroups[session]];
    return group != null &&
        group.first.phase == NetworkPhase.request &&
        group.last.phase != NetworkPhase.request;
  }

  bool hasRequest(int session) =>
      _groups[_httpGroups[session]]?.first.phase == NetworkPhase.request;

  NetworkTrace? traceFor(int session) => _sessionTraces[session];

  void linkTrace(int session, NetworkTrace trace) {
    _sessionTraces[session] = trace;
    if (_sessionTraces.length > capacity) {
      _sessionTraces.remove(_sessionTraces.keys.first);
    }
  }

  void add(NetworkEvent event, {int size = 0}) {
    _snapshot = null;
    final isHttp = event.isHttpExchange;
    final key = isHttp && event.phase != NetworkPhase.request
        ? _httpGroups[event.session] ?? event.id
        : event.id;
    if (isHttp) _httpGroups[event.session] = key;
    // A newly completed exchange should stay visible even if it started
    // before all the other retained rows. The event order stays unchanged.
    final group = _groups.remove(key) ?? <NetworkEvent>[];
    _groups[key] = group;
    // Keep the start, response, and latest error or cancellation.
    if (isHttp && event.phase != NetworkPhase.request) {
      final isResponse = event.phase == NetworkPhase.response;
      final previous = group.indexWhere(
        (item) =>
            item.phase != NetworkPhase.request &&
            (item.phase == NetworkPhase.response) == isResponse,
      );
      if (previous >= 0) _forget(group.removeAt(previous));
    }
    group.add(event);
    _events[event.id] = event;
    if (size > 0) _sizes[event.id] = size;
    _bytes += size;

    // Logs have their own limit so a chatty app cannot push out its traffic.
    if (event.isAppLog) {
      if (++_logs > capacity) {
        _drop(_groups.entries.firstWhere((entry) => _isLog(entry.value)).key);
      }
    } else if (entryCount > capacity) {
      // Prefer keeping pending requests through bursts of standalone events.
      int? oldest;
      for (final entry in _groups.entries) {
        if (_isLog(entry.value)) continue;
        oldest ??= entry.key;
        if (!_isPending(entry.value)) {
          oldest = entry.key;
          break;
        }
      }
      _drop(oldest!);
    }
    if (maxBytes > 0 && _bytes > maxBytes) _dropToBudget(newest: key);
  }

  void _dropToBudget({required int newest}) {
    var remaining = _bytes;
    final dropped = <int>[];
    for (final entry in _groups.entries) {
      if (remaining <= maxBytes) break;
      if (entry.key == newest || _isPending(entry.value)) continue;
      final size = entry.value
          .fold(0, (total, event) => total + (_sizes[event.id] ?? 0));
      // Small rows stay useful and free nothing when a large body is the cause.
      if (size == 0) continue;
      remaining -= size;
      dropped.add(entry.key);
    }
    dropped.forEach(_drop);
  }

  bool _isPending(List<NetworkEvent> group) =>
      group.last.phase == NetworkPhase.request && group.last.isHttpExchange;

  bool _isLog(List<NetworkEvent> group) => group.first.isAppLog;

  void _drop(int key) {
    final dropped = _groups.remove(key)!;
    if (_isLog(dropped)) _logs--;
    dropped.forEach(_forget);
    final session = dropped.first.session;
    if (_httpGroups[session] == key) _httpGroups.remove(session);
    droppedEntries++;
  }

  void _forget(NetworkEvent event) {
    _events.remove(event.id);
    _bytes -= _sizes.remove(event.id) ?? 0;
  }

  bool clear() {
    final hadEntries = _events.isNotEmpty || droppedEntries != 0;
    _groups.clear();
    _httpGroups.clear();
    _events.clear();
    _sizes.clear();
    _snapshot = null;
    _bytes = 0;
    _logs = 0;
    _sessionTraces.clear();
    droppedEntries = 0;
    return hadEntries;
  }
}
