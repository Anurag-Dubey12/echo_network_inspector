import 'dart:async';

/// Observes incoming messages and lets ECHO add simulated ones.
final class InspectorWebSocketEvents implements EventSink<dynamic> {
  InspectorWebSocketEvents(
    this._target, {
    required void Function(void Function(Object message) deliver) connect,
    required this.onMessage,
    required this.onError,
    required this.onDone,
  }) {
    connect((message) => _target.add(message));
  }

  final EventSink<dynamic> _target;
  final void Function(Object? message) onMessage;
  final void Function(Object error) onError;
  final void Function() onDone;

  @override
  void add(dynamic message) {
    onMessage(message);
    _target.add(message);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    onError(error);
    _target.addError(error, stackTrace);
  }

  @override
  void close() {
    onDone();
    _target.close();
  }
}
