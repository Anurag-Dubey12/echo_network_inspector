import 'package:echo_inspector_core/echo_inspector_core.dart';

import '../enums/echo_alerts.dart';
import 'inspection_entry.dart';

/// Collects the events that one pop-up reports.
final class PendingAlert {
  PendingAlert(this.alerts);

  EchoAlerts alerts;
  int _checkedThrough = -1;

  /// The newest matching event, or null when there is nothing to show.
  InspectionEntry? get entry => _entry;
  InspectionEntry? _entry;

  /// Other matching events since the pop-up appeared.
  int get more => _more;
  int _more = 0;

  /// Returns whether a new event needs attention.
  bool check(EchoNetworkInspector inspector) {
    final events = inspector.events;
    NetworkEvent? newest;
    var matches = 0;
    // Only new events need checking, so this stays cheap during busy traffic.
    for (final event in events.reversed) {
      if (event.id <= _checkedThrough) break;
      if (inspector.isRestored(event) || !_matches(InspectionEntry(event))) {
        continue;
      }
      newest ??= event;
      matches++;
    }
    skip(inspector);
    if (newest == null) return false;
    _more = _entry == null ? matches - 1 : _more + matches;
    _entry = InspectionEntry(newest, request: _requestFor(newest, events));
    return true;
  }

  /// Treats everything captured so far as seen.
  void skip(EchoNetworkInspector inspector) =>
      _checkedThrough = inspector.events.lastOrNull?.id ?? _checkedThrough;

  void clear() {
    _entry = null;
    _more = 0;
  }

  bool _matches(InspectionEntry entry) =>
      entry.failed ||
      alerts == EchoAlerts.all && entry.isHttp && !entry.pending;

  NetworkEvent? _requestFor(NetworkEvent result, List<NetworkEvent> events) =>
      !result.isHttpExchange
          ? null
          : events.reversed
              .where((event) =>
                  event.session == result.session &&
                  event.phase == NetworkPhase.request)
              .firstOrNull;
}
