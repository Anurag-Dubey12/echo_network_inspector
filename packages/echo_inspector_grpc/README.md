# ECHO Inspector for gRPC

See unary and streaming gRPC calls in the ECHO timeline, with messages, metadata, timing, and errors.

## Install

```sh
flutter pub add echo_network_inspector echo_inspector_grpc grpc
```

Requires Dart 3.3 and Flutter 3.19 or newer.

## Quick start

```dart
import 'package:echo_inspector_grpc/echo_inspector_grpc.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';

final inspector = EchoInspector();

// GreeterClient is the class protoc generated for your service.
final client = GreeterClient(
  channel,
  interceptors: [InspectorGrpcInterceptor(inspector)],
);
```

Use the client as usual. Calls, messages, and errors reach your app unchanged.

- Protobuf messages are stored as JSON, and fields such as `token` and `password` are masked in shared data. Add your own fields with `sensitiveKeys`.
- Metadata set in `CallOptions` is recorded. Metadata from a provider is added later and is not shown.
- A streamed message is recorded when your app reads it.
- Messages that are not protobuf, maps, or lists are recorded without their content.

Mocks and breakpoints do not apply to gRPC.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for search, sharing, and the other integrations.
