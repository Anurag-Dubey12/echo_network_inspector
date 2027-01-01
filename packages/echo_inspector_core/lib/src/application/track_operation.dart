import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import 'inspector.dart';

extension EchoOperations on EchoNetworkInspector {
  /// Records any asynchronous SDK call beside the app's network traffic.
  ///
  /// Use this for SDKs without an adapter, such as Firebase Storage or a
  /// payment plugin. The result and any error pass through unchanged.
  /// [describe] turns the result into data worth showing. Without it, only a
  /// result that is already JSON-like is recorded.
  Future<T> track<T>(
    String label,
    Future<T> Function() action, {
    NetworkProtocol protocol = NetworkProtocol.custom,
    Uri? uri,
    Object? request,
    Object? Function(T result)? describe,
  }) async {
    if (!isCapturing) return action();
    final call = recorder(protocol: protocol, label: label, uri: uri)
      ..record(NetworkPhase.request, payload: request);
    final stopwatch = Stopwatch()..start();
    final T result;
    try {
      result = await action();
    } catch (error) {
      call.record(
        NetworkPhase.error,
        details: error.runtimeType.toString(),
        elapsed: stopwatch.elapsed,
      );
      rethrow;
    }
    call.record(
      NetworkPhase.response,
      payload: _describe(result, describe),
      elapsed: stopwatch.elapsed,
    );
    return result;
  }
}

// A failing description must not turn a successful call into an error.
Object? _describe<T>(T result, Object? Function(T)? describe) {
  if (describe == null) {
    return switch (result) {
      Map() || List() || String() || num() || bool() => result,
      _ => null,
    };
  }
  try {
    return describe(result);
  } on Object {
    return null;
  }
}
