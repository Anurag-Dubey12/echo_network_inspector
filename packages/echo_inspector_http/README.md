# ECHO Inspector for package:http

Capture HTTP traffic through a standard `package:http` client.

## Install

```sh
flutter pub add http echo_inspector_core echo_inspector_http
```

Requires Dart 3.12 and Flutter 3.44 or newer.

## Quick start

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_http/echo_inspector_http.dart';
import 'package:http/http.dart' as http;

final inspector = EchoNetworkInspector();
final client = InspectorHttpClient(inspector, http.Client());
```

Use the wrapper wherever your app accepts an `http.Client`. It observes streamed responses as your app consumes them, including server-sent events. Closing the wrapper closes the wrapped client. On native platforms, an `IOClient` can wrap an existing `dart:io` client before you attach ECHO.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
