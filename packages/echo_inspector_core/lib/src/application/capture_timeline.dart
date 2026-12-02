import 'dart:collection';

import '../domain/network_event.dart';
import '../domain/network_trace.dart';

/// Retains the newest events in insertion order with a fixed memory budget.
final class CaptureTimeline {
  CaptureTimeline(this.capacity);

  final int capacity;
  final _events = ListQueue<NetworkEvent>();
  final _sessionTraces = <int, NetworkTrace>{};

  List<NetworkEvent> get events => List.unmodifiable(_events);

  NetworkTrace? traceFor(int session) => _sessionTraces[session];

  void linkTrace(int session, NetworkTrace trace) {
    _sessionTraces[session] = trace;
    if (_sessionTraces.length > capacity) {
      _sessionTraces.remove(_sessionTraces.keys.first);
    }
  }

  void add(NetworkEvent event) {
    if (_events.length == capacity) _events.removeFirst();
    _events.add(event);
  }

  bool clear() {
    final hadEvents = _events.isNotEmpty;
    _events.clear();
    _sessionTraces.clear();
    return hadEvents;
  }
}
