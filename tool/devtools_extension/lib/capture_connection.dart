import 'dart:async';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_ui/devtools.dart';
import 'package:flutter/foundation.dart';

/// Calls one of ECHO's service extensions in the connected app.
typedef CallApp =
    Future<Map<String, dynamic>?> Function(
      String method,
      Map<String, String> args,
    );

/// Copies the connected app's capture once a second.
class CaptureConnection {
  CaptureConnection(this._call);

  static const _interval = Duration(seconds: 1);

  final CallApp _call;
  late final RemoteCapture capture = RemoteCapture(onClear: _clear);

  /// Why no traffic can be shown, or null while connected.
  final problem = ValueNotifier<String?>('Connecting to the app…');

  Timer? _timer;
  String? _source;
  int _since = -1;
  bool _stopped = false;

  void start() => unawaited(_poll());

  Future<void> _poll() async {
    await sync();
    if (!_stopped) _timer = Timer(_interval, _poll);
  }

  /// Fetches changes since the last call, in as many parts as needed.
  @visibleForTesting
  Future<void> sync() async {
    try {
      while (!_stopped) {
        final reply = await _call('ext.echoNetworkInspector.sync', {
          'since': '$_since',
          if (_source case final source?) 'source': source,
        });
        if (_stopped) return;
        if (reply == null || reply['attached'] != true) {
          problem.value = 'This app has no active ECHO inspector.';
          return;
        }
        final source = reply['source'] as String;
        final ids = (reply['ids'] as List).cast<int>();
        final added = decodeEchoTrace(reply['capture'] as String);
        // A restarted app begins a new capture with its own event numbers.
        final replace = source != _source;
        _source = source;
        _since = added.lastOrNull?.id ?? (replace ? -1 : _since);
        capture.update(
          added: added,
          retained: ids.toSet(),
          dropped: reply['dropped'] as int,
          replace: replace,
        );
        problem.value = null;
        if (added.isEmpty || ids.isEmpty || ids.last <= _since) return;
      }
    } on FormatException catch (error) {
      if (!_stopped) problem.value = error.message;
    } on Object {
      // The app may be paused, reloading, or older than this extension.
      if (!_stopped) {
        problem.value =
            'Waiting for ECHO. The app needs a debug build that '
            'uses EchoInspector from echo_network_inspector 0.7.0 or newer.';
      }
    }
  }

  Future<void> _clear() async {
    try {
      await _call('ext.echoNetworkInspector.clear', const {});
    } on Object {
      return; // The next sync reports the lost connection.
    }
    await sync();
  }

  void dispose() {
    _stopped = true;
    _timer?.cancel();
    capture.dispose();
    problem.dispose();
  }
}
