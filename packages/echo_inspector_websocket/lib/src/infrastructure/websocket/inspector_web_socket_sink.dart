import 'package:web_socket_channel/web_socket_channel.dart';

/// Records messages written to the wrapped WebSocket sink.
class InspectorWebSocketSink implements WebSocketSink {
  InspectorWebSocketSink(this._sink, this._record);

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
