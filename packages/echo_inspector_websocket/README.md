# ECHO Inspector for WebSocket

Record WebSocket connection events and messages in both directions.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_websocket
```

Requires Dart 3.3 and Flutter 3.19 or newer.

## Quick start

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';

final inspector = EchoNetworkInspector();
final socket = InspectorWebSocketChannel.connect(
  inspector,
  Uri.parse('wss://api.example.com/updates'),
);
```

Replace the URL with your WebSocket endpoint. Read from `socket.stream` and send through `socket.sink`. Close the sink when you finish. Use `InspectorWebSocketChannel` to wrap an existing channel. JSON messages with an `event`, `type`, or `action` identifier are searchable even when `capturePayloads` is false.

While the app listens to the stream, **Simulate → WebSocket messages** in ECHO can hand it a fake message. The server never sees it.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
