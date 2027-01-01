import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// Tracks whether something failed since the inspector was last open.
final class UnseenFailures {
  int _checkedThrough = -1;
  int? _failure;

  static final _trackers = Expando<UnseenFailures>();

  /// The shared state for [inspector], so any way of opening it counts.
  static UnseenFailures of(EchoNetworkInspector inspector) =>
      _trackers[inspector] ??= UnseenFailures();

  bool check(EchoNetworkInspector inspector) {
    final events = inspector.events;
    if (events.isEmpty) {
      _failure = null;
      return false;
    }
    // Only new events need checking, so this stays cheap during busy traffic.
    for (final event in events.reversed) {
      if (event.id <= _checkedThrough) break;
      if (!inspector.isRestored(event) && InspectionEntry(event).failed) {
        _failure = event.id;
        break;
      }
    }
    _checkedThrough = events.last.id;
    return _failure != null;
  }

  void markSeen(EchoNetworkInspector inspector) {
    _failure = null;
    if (inspector.events.lastOrNull case final event?) {
      _checkedThrough = event.id;
    }
  }
}
