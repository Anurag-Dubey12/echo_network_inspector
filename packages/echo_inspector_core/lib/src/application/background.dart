import 'package:flutter/foundation.dart' show ComputeCallback, compute;

import '../domain/network_event.dart';

/// Work above this much text leaves the UI isolate. Smaller jobs finish faster
/// than an isolate starts.
const _threshold = 256 * 1024;

/// Runs [work] on captured events without blocking the app's frames.
///
/// Isolates share immutable strings, so bodies are not copied. The web has no
/// isolates and runs the work in place.
Future<T> runOnEvents<T>(
  ComputeCallback<List<NetworkEvent>, T> work,
  List<NetworkEvent> events,
) async {
  var size = 0;
  for (final event in events) {
    size += event.payload?.length ?? 0;
    if (size > _threshold) return compute(work, events);
  }
  return work(events);
}

/// Runs [work] on capture text without blocking the app's frames.
Future<T> runOnText<T>(ComputeCallback<String, T> work, String text) async =>
    text.length > _threshold ? compute(work, text) : work(text);
