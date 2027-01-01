import 'dart:async';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:grpc/service_api.dart';

import 'grpc_message.dart';
import 'inspected_response_stream.dart';

/// Records unary and streaming gRPC calls.
///
/// Pass it to the generated client: `GreeterClient(channel, interceptors:
/// [InspectorGrpcInterceptor(inspector)])`. Calls and errors reach the app
/// unchanged.
class InspectorGrpcInterceptor extends ClientInterceptor {
  InspectorGrpcInterceptor(this.inspector);

  final EchoNetworkInspector inspector;

  @override
  ResponseFuture<R> interceptUnary<Q, R>(
    ClientMethod<Q, R> method,
    Q request,
    CallOptions options,
    ClientUnaryInvoker<Q, R> invoker,
  ) {
    if (!inspector.isCapturing) return invoker(method, request, options);
    final stopwatch = Stopwatch()..start();
    final call = _recorder(method)
      ..record(
        NetworkPhase.request,
        headers: options.metadata,
        payload: grpcMessage(request),
      );
    final response = invoker(method, request, options);
    unawaited(response.then<void>(
      (message) => call.record(
        NetworkPhase.response,
        payload: grpcMessage(message),
        elapsed: stopwatch.elapsed,
      ),
      // The app receives the same error from the response it holds.
      onError: (Object error) => recordGrpcError(call, error, stopwatch),
    ));
    return response;
  }

  @override
  ResponseStream<R> interceptStreaming<Q, R>(
    ClientMethod<Q, R> method,
    Stream<Q> requests,
    CallOptions options,
    ClientStreamingInvoker<Q, R> invoker,
  ) {
    if (!inspector.isCapturing) return invoker(method, requests, options);
    final stopwatch = Stopwatch()..start();
    final call = _recorder(method)
      ..record(NetworkPhase.opened, headers: options.metadata);
    final sent = requests.map((message) {
      call.record(NetworkPhase.sent, payload: grpcMessage(message));
      return message;
    });
    return InspectedResponseStream(
      invoker(method, sent, options),
      call,
      stopwatch,
    );
  }

  NetworkRecorder _recorder(ClientMethod<dynamic, dynamic> method) =>
      inspector.recorder(protocol: NetworkProtocol.grpc, label: method.path);
}
