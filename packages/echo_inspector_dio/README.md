# ECHO Inspector for Dio

Capture HTTP requests made by an existing Dio client.

## Install

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio
```

Requires Dart 3.12 and Flutter 3.44 or newer.

## Quick start

```dart
import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';

final inspector = EchoNetworkInspector();
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));
```

Attach the interceptor to the Dio instance your app uses. GraphQL over HTTP is recognized automatically. To capture server-sent events, set Dio’s response type to `ResponseType.stream` and consume the stream. Close Dio and dispose of the inspector when their owner is finished.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
