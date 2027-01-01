import 'dart:async';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:grpc/service_api.dart';

import 'grpc_message.dart';

/// Records streamed messages as the app consumes them.
class InspectedResponseStream<R> extends StreamView<R>
    implements ResponseStream<R> {
  InspectedResponseStream(
    ResponseStream<R> inner,
    NetworkRecorder call,
    Stopwatch stopwatch,
  ) : this._(inner, call, stopwatch, _Ending());

  InspectedResponseStream._(
    this._inner,
    this._call,
    this._stopwatch,
    this._ending,
  ) : super(_observe(_inner, _call, _stopwatch, _ending));

  final ResponseStream<R> _inner;
  final NetworkRecorder _call;
  final Stopwatch _stopwatch;
  final _Ending _ending;

  static Stream<R> _observe<R>(
    Stream<R> stream,
    NetworkRecorder call,
    Stopwatch stopwatch,
    _Ending ending,
  ) =>
      stream.transform(
        StreamTransformer.fromHandlers(
          handleData: (message, sink) {
            call.record(NetworkPhase.received, payload: grpcMessage(message));
            sink.add(message);
          },
          handleError: (error, stack, sink) {
            if (ending.mark()) recordGrpcError(call, error, stopwatch);
            sink.addError(error, stack);
          },
          handleDone: (sink) {
            if (ending.mark()) {
              call.record(NetworkPhase.closed, elapsed: stopwatch.elapsed);
            }
            sink.close();
          },
        ),
      );

  /// Client streaming calls read one reply through this instead of the stream.
  @override
  ResponseFuture<R> get single {
    final response = _inner.single;
    unawaited(response.then<void>(
      (message) {
        if (!_ending.mark()) return;
        _call
          ..record(NetworkPhase.received, payload: grpcMessage(message))
          ..record(NetworkPhase.closed, elapsed: _stopwatch.elapsed);
      },
      onError: (Object error) {
        if (_ending.mark()) recordGrpcError(_call, error, _stopwatch);
      },
    ));
    return response;
  }

  @override
  Future<Map<String, String>> get headers => _inner.headers;

  @override
  Future<Map<String, String>> get trailers => _inner.trailers;

  @override
  Future<void> cancel() {
    if (_ending.mark()) {
      _call.record(NetworkPhase.cancelled, elapsed: _stopwatch.elapsed);
    }
    return _inner.cancel();
  }
}

final class _Ending {
  bool _reached = false;

  /// Returns true for the first ending only.
  bool mark() {
    if (_reached) return false;
    return _reached = true;
  }
}
