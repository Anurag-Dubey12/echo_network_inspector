import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/foundation.dart';

/// A capture held by another process, such as an app viewed from DevTools.
class RemoteCapture extends ChangeNotifier {
  RemoteCapture({required this.onClear});

  final Future<void> Function() onClear;

  List<NetworkEvent> _events = const [];
  List<NetworkEvent> get events => _events;
  int dropped = 0;

  /// Applies new events and removes those the app no longer keeps.
  void update({
    required List<NetworkEvent> added,
    required Set<int> retained,
    required int dropped,
    bool replace = false,
  }) {
    final next = [
      if (!replace)
        for (final event in _events)
          if (retained.contains(event.id)) event,
      ...added,
    ];
    if (!replace &&
        added.isEmpty &&
        next.length == _events.length &&
        dropped == this.dropped) {
      return;
    }
    _events = List.unmodifiable(next);
    this.dropped = dropped;
    notifyListeners();
  }
}
