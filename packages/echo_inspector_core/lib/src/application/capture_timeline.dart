import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';

/// Retains a bounded number of HTTP exchanges and standalone events.
final class CaptureTimeline {
  CaptureTimeline(this.capacity);

  final int capacity;
  final _groups = <int, List<NetworkEvent>>{};
  final _httpGroups = <int, int>{};
  final _events = <int, NetworkEvent>{};
  final _sessionTraces = <int, NetworkTrace>{};
  int droppedEntries = 0;

  List<NetworkEvent> get events => List.unmodifiable(_events.values);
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

  void add(NetworkEvent event) {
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
      if (previous >= 0) _events.remove(group.removeAt(previous).id);
    }
    group.add(event);
    _events[event.id] = event;

    if (_groups.length > capacity) {
      // Prefer keeping pending requests through bursts of standalone events.
      var oldest = _groups.keys.first;
      for (final entry in _groups.entries) {
        if (entry.value.last.phase != NetworkPhase.request ||
            !entry.value.last.isHttpExchange) {
          oldest = entry.key;
          break;
        }
      }
      final dropped = _groups.remove(oldest)!;
      for (final item in dropped) {
        _events.remove(item.id);
      }
      final session = dropped.first.session;
      if (_httpGroups[session] == oldest) _httpGroups.remove(session);
      droppedEntries++;
    }
  }

  bool clear() {
    final hadEntries = _events.isNotEmpty || droppedEntries != 0;
    _groups.clear();
    _httpGroups.clear();
    _events.clear();
    _sessionTraces.clear();
    droppedEntries = 0;
    return hadEntries;
  }
}
