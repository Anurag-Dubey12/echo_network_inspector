import 'dart:async';

import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';

/// Observes a WebSocket without consuming its single-subscription stream.
///
/// The wrapper also records messages sent with [WebSocketSink.addStream].
/// It works with the same client on mobile, desktop, and the browser.
class InspectorWebSocketChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  InspectorWebSocketChannel(
    EchoNetworkInspector inspector,
    Uri uri,
    WebSocketChannel channel,
  ) : _channel = channel {
    if (!inspector.isCapturing) {
      stream = channel.stream;
      sink = channel.sink;
      return;
    }

    final session = inspector.beginCaptureSession();
    var closed = false;
    void record(NetworkPhase phase, {Object? payload, String? details}) {
      inspector.record(
        session: session.id,
        trace: session.trace,
        source: NetworkSource.webSocket,
        phase: phase,
        label: 'WebSocket',
        uri: uri,
        payload: payload,
        details: details,
      );
    }

    void recordClose() {
      if (closed) return;
      closed = true;
      final code = channel.closeCode;
      record(NetworkPhase.closed, details: code == null ? null : 'Code $code');
    }

    void recordError(Object error) {
      record(NetworkPhase.error, details: error.runtimeType.toString());
    }

    record(NetworkPhase.connecting);
    unawaited(
      channel.ready.then<void>(
        (_) => record(NetworkPhase.opened),
        onError: (Object error, StackTrace _) => recordError(error),
      ),
    );
    unawaited(
      channel.sink.done.then<void>(
        (_) => recordClose(),
        onError: (Object error, StackTrace _) => recordError(error),
      ),
    );
    stream = channel.stream.transform(
      StreamTransformer.fromHandlers(
        handleData: (message, target) {
          record(NetworkPhase.received, payload: message);
          target.add(message);
        },
        handleError: (error, stack, target) {
          recordError(error);
          target.addError(error, stack);
        },
        handleDone: (target) {
          recordClose();
          target.close();
        },
      ),
    );
    sink = _InspectorWebSocketSink(
      channel.sink,
      (message) => record(NetworkPhase.sent, payload: message),
    );
  }

  factory InspectorWebSocketChannel.connect(
    EchoNetworkInspector inspector,
    Uri uri, {
    Iterable<String>? protocols,
  }) => InspectorWebSocketChannel(
    inspector,
    uri,
    WebSocketChannel.connect(uri, protocols: protocols),
  );

  final WebSocketChannel _channel;

  @override
  late final Stream<dynamic> stream;

  @override
  late final WebSocketSink sink;

  @override
  Future<void> get ready => _channel.ready;

  @override
  String? get protocol => _channel.protocol;

  @override
  int? get closeCode => _channel.closeCode;

  @override
  String? get closeReason => _channel.closeReason;
}

class _InspectorWebSocketSink implements WebSocketSink {
  _InspectorWebSocketSink(this._sink, this._record);

  final WebSocketSink _sink;
  final void Function(Object?) _record;

  @override
  void add(dynamic data) {
    _sink.add(data);
    _record(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _sink.addError(error, stackTrace);

  @override
  Future<void> addStream(Stream<dynamic> stream) async {
    await _sink.addStream(
      stream.map((message) {
        _record(message);
        return message;
      }),
    );
  }

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    await _sink.close(closeCode, closeReason);
  }

  @override
  Future<void> get done async {
    await _sink.done;
  }
}
