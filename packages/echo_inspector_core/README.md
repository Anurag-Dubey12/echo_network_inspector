# ECHO Inspector Core

Share one capture buffer, redaction policy, and trace context across your Flutter app.

## Install

```sh
flutter pub add echo_inspector_core
```

Requires Dart 3.12 and Flutter 3.44 or newer.

## Quick start

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';

final inspector = EchoNetworkInspector(sensitiveKeys: {'session_id'});
void recordOrderUpdate(int orderId) {
  final recorder = inspector.recorder(
    label: 'Orders/Watch',
    protocol: NetworkProtocol.grpc,
  );
  recorder.record(NetworkPhase.received, payload: {'orderId': orderId});
}
```

Capture defaults to debug builds. Pass the same inspector to your adapters or record protocol events from your own callbacks. Dispose the inspector after its clients and listeners are finished. Import `package:echo_inspector_core/diagnostics.dart` for capture export, import, and the debug VM Service integration.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
