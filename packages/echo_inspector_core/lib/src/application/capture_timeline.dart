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
    if (event.isAppLog || event.isWebConsole) {
      if (++_logs > capacity) {
        for (final entry in _groups.entries) {
          if (!_isLog(entry.value) || _isPinned(entry.value)) continue;
          _drop(entry.key);
          break;
        }
      }
    } else if (entryCount > capacity) {
      // Prefer keeping pending requests through bursts of standalone events.
      int? oldest;
      for (final entry in _groups.entries) {
        if (_isLog(entry.value) || _isPinned(entry.value)) continue;
        oldest ??= entry.key;
        if (!_isPending(entry.value)) {
          oldest = entry.key;
          break;
        }
      }
      // Pins can fill the timeline, and new rows must still show up.
      if (oldest != null && (oldest != key || !hasPins)) _drop(oldest);
    }
    if (maxBytes > 0 && _bytes > maxBytes) _dropToBudget(newest: key);
  }

  void _dropToBudget({required int newest}) {
    var remaining = _bytes;
    final dropped = <int>[];
    for (final entry in _groups.entries) {
      if (remaining <= maxBytes) break;
      if (entry.key == newest ||
          _isPending(entry.value) ||
          _isPinned(entry.value)) {
        continue;
      }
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

  /// The first event of the row that [event] belongs to, if it is retained.
  NetworkEvent? rowStart(NetworkEvent event) =>
      (_groups[event.id] ?? _groups[_httpGroups[event.session]])?.first;

  /// Swaps an event for a copy with the same ID.
  void replace(NetworkEvent current, NetworkEvent copy) {
    for (final key in [current.id, _httpGroups[current.session]]) {
      final group = _groups[key];
      final index = group?.indexWhere((event) => event.id == copy.id) ?? -1;
      if (index < 0) continue;
      group![index] = copy;
      _events[copy.id] = copy;
      _snapshot = null;
      return;
    }
  }

  /// Removes a finished exchange that is not worth keeping.
  void discard(int session) {
    final key = _httpGroups[session];
    if (key == null || !_groups.containsKey(key)) return;
    _drop(key);
    droppedEntries--;
    _snapshot = null;
  }

  bool get hasPins => _groups.values.any(_isPinned);

  bool _isPinned(List<NetworkEvent> group) => group.first.isPinned;

  bool _isLog(List<NetworkEvent> group) =>
      group.first.isAppLog || group.first.isWebConsole;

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

  /// Pinned rows stay unless [keepPinned] is false.
  bool clear({bool keepPinned = false}) {
    if (keepPinned && hasPins) {
      for (final entry in [..._groups.entries]) {
        if (!_isPinned(entry.value)) _drop(entry.key);
      }
      _snapshot = null;
      droppedEntries = 0;
      return true;
    }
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
