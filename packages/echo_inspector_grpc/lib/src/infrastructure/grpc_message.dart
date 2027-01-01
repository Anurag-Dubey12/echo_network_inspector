import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:grpc/grpc_or_grpcweb.dart';

/// Turns a protobuf message into keyed data, so ECHO can hide its secrets.
Object? grpcMessage(Object? message) {
  try {
    // Generated messages share this method across protobuf versions.
    return (message as dynamic).toProto3Json() as Object?;
  } on Object {
    // Custom codecs can use any type. Text cannot be redacted by key.
    return switch (message) {
      Map() || List() => message,
      _ => null,
    };
  }
}

void recordGrpcError(
  NetworkRecorder call,
  Object error,
  Stopwatch stopwatch,
) {
  final status = error is GrpcError ? error : null;
  call.record(
    status?.code == StatusCode.cancelled
        ? NetworkPhase.cancelled
        : NetworkPhase.error,
    details: status == null
        ? error.runtimeType.toString()
        : 'Code ${status.code} ${status.codeName}',
    elapsed: stopwatch.elapsed,
  );
}
