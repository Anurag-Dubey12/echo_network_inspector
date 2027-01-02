import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../application/inspector.dart';
import '../../domain/enums/network_phase.dart';
import '../../domain/network_event.dart';
import '../../domain/network_trace.dart';
import '../trace_export.dart';
import '../trace_import.dart';

const _portName = 'dev.echo.inspector.isolates';

/// Shows calls that background isolates record with [echoForIsolate].
///
/// Call this in the app's main isolate. One inspector receives them at a time,
/// and the newest one wins. The returned callback stops it.
void Function() shareEchoWithIsolates(EchoNetworkInspector inspector) {
  if (!inspector.isCapturing) return () {};
  final receiver = _IsolateReceiver(inspector);
  final port = ReceivePort()..listen(receiver.add);
  IsolateNameServer.removePortNameMapping(_portName);
  IsolateNameServer.registerPortWithName(port.sendPort, _portName);
  return () {
    if (IsolateNameServer.lookupPortByName(_portName) == port.sendPort) {
      IsolateNameServer.removePortNameMapping(_portName);
    }
    port.close();
  };
}

/// Creates an inspector for code that runs outside the main isolate.
///
/// Connect clients to it as usual. Its calls appear in the app's timeline under
/// [name] while the app is open and uses [shareEchoWithIsolates]. Otherwise
/// they are dropped. Mocks and breakpoints stay in the main isolate.
EchoNetworkInspector echoForIsolate(
  String name, {
  bool? enabled,
  int maxPayloadBytes = 0,
  bool capturePayloads = true,
  Set<String> sensitiveKeys = const {},
}) =>
    _IsolateInspector(
      name,
      enabled: enabled ?? kDebugMode,
      maxPayloadBytes: maxPayloadBytes,
      capturePayloads: capturePayloads,
      sensitiveKeys: sensitiveKeys,
    );

/// Sends each redacted event on, and keeps only enough to pair results.
final class _IsolateInspector extends EchoNetworkInspector {
  _IsolateInspector(
    this._name, {
    super.enabled,
    super.maxPayloadBytes,
    super.capturePayloads,
    super.sensitiveKeys,
  }) : super(maxEvents: 100, showSensitiveValues: false);

  final String _name;

  /// Tells apart isolates that share a name or restart their session numbers.
  final _source = '${Isolate.current.hashCode}-'
      '${DateTime.now().microsecondsSinceEpoch}';

  @override
  void onRecorded(NetworkEvent event) {
    // The app can start or restart later, so look its port up each time.
    IsolateNameServer.lookupPortByName(_portName)
        ?.send([_source, _name, encodeTraceEvent(event)]);
  }
}

final class _IsolateReceiver {
  _IsolateReceiver(this._inspector);

  /// Older numbers belong to calls that finished long ago.
  static const _remembered = 2000;

  final EchoNetworkInspector _inspector;
  final _numbers = <(String, int), int>{};

  void add(Object? message) {
    if (message case [final String source, final String name, final Object data]
        when _inspector.isCapturing) {
      final NetworkEvent event;
      try {
        event = decodeTraceEvent(data);
      } on FormatException {
        return;
      }
      final trace = event.trace;
      _inspector.recordFromIsolate(
        event,
        name: name,
        session: _number(source, event.session),
        trace: trace == null
            ? null
            : NetworkTrace(_number(source, trace.id), trace.label),
      );
      if (event.phase == NetworkPhase.cancelled ||
          event.phase == NetworkPhase.closed) {
        _numbers.remove((source, event.session));
      }
    }
  }

  int _number(String source, int id) {
    final known = _numbers.remove((source, id));
    final number = known ?? _inspector.beginCaptureSession().id;
    _numbers[(source, id)] = number;
    if (_numbers.length > _remembered) _numbers.remove(_numbers.keys.first);
    return number;
  }
}
