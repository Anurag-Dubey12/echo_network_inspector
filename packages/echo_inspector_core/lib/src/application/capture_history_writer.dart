import 'dart:async';

import '../domain/echo_history_store.dart';
import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';
import '../infrastructure/background.dart';
import '../infrastructure/trace_export.dart';
import '../infrastructure/trace_limits.dart';

/// Serializes writes and coalesces recurring traffic into one snapshot.
final class CaptureHistoryWriter {
  CaptureHistoryWriter(this.store, this.onError);

  final EchoHistoryStore store;
  final void Function(Object, StackTrace)? onError;
  static const _shortestDelay = Duration(milliseconds: 350);
  static const _longestDelay = Duration(seconds: 10);
  Duration _delay = _shortestDelay;
  Timer? _timer;
  List<NetworkEvent>? _pending;
  Future<void>? _worker;
  var _waiters = <Completer<void>>[];

  void schedule(List<NetworkEvent> Function() read) {
    // Throttle rather than debounce so a busy connection still gets saved.
    _timer ??= Timer(
      _delay,
      () => saveLater(read()),
    );
  }

  void finish(List<NetworkEvent> events) {
    if (_timer != null) saveLater(events);
  }

  Future<void> save(List<NetworkEvent> events) {
    final waiter = Completer<void>();
    _waiters.add(waiter);
    saveLater(events);
    return waiter.future;
  }

  void saveLater(List<NetworkEvent> events) {
    _timer?.cancel();
    _timer = null;
    _pending = events;
    // Keep at most one pending snapshot while storage is busy.
    _worker ??= Future<void>.microtask(_drain);
  }

  Future<void> _drain() async {
    try {
      while (_pending != null) {
        final events = _pending!;
        _pending = null;
        final waiters = _waiters;
        _waiters = [];
        try {
          final stopwatch = Stopwatch()..start();
          await store.write(await runOnEvents(_encode, events));
          _delay = _delayAfter(stopwatch.elapsed);
          for (final waiter in waiters) {
            waiter.complete();
          }
        } on Object catch (error, stack) {
          for (final waiter in waiters) {
            waiter.completeError(error, stack);
          }
          if (waiters.isEmpty) onError?.call(error, stack);
        }
      }
    } finally {
      _worker = null;
      if (_pending != null) _worker = Future<void>.microtask(_drain);
    }
  }

  /// Spends at most about a twentieth of the time saving, since large captures
  /// would otherwise keep the device's storage busy.
  static Duration _delayAfter(Duration save) {
    final delay = save * 20;
    if (delay < _shortestDelay) return _shortestDelay;
    return delay > _longestDelay ? _longestDelay : delay;
  }

  // Pending calls from a previous app process cannot complete after restore.
  // Keep whole exchanges when the file budget requires dropping older rows.
  static String _encode(List<NetworkEvent> events) {
    final groups = <int, List<NetworkEvent>>{};
    for (final event in events) {
      if (event.isHttpExchange) {
        groups.putIfAbsent(event.session, () => []).add(event);
      }
    }
    final pending = {
      for (final entry in groups.entries)
        if (entry.value.last.phase == NetworkPhase.request) entry.key,
    };
    final retained = events
        .where(
          (event) => !event.isHttpExchange || !pending.contains(event.session),
        )
        .toList();
    var start = (retained.length - maxEchoCaptureEvents).clamp(
      0,
      retained.length,
    );
    while (true) {
      final dropped = {
        for (final event in retained.take(start))
          if (event.isHttpExchange) event.session,
      };
      try {
        return encodeEchoTrace(
          retained.skip(start).where(
                (event) =>
                    !event.isHttpExchange || !dropped.contains(event.session),
              ),
        );
      } on FormatException {
        if (start == retained.length) rethrow;
        start += ((retained.length - start + 1) ~/ 2);
      }
    }
  }
}
