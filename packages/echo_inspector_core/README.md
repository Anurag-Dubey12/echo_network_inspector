# ECHO Inspector Core

Share one capture buffer, redaction policy, and trace context across your Flutter app.

## Install

```sh
flutter pub add echo_inspector_core
```

Requires Dart 3.3 and Flutter 3.19 or newer.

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

Capture defaults to debug builds. Pass the same inspector to your adapters or record protocol events from your own callbacks. Dispose the inspector after its clients and listeners are finished. Import `package:echo_inspector_core/diagnostics.dart` for JSON snapshot export and import, sanitized HAR and Postman export with `encodeEchoHar` and `encodeEchoPostman`, and the debug VM Service integration. `maxEvents` limits retained traffic rows, and each HTTP exchange counts as one row. Read `droppedEntries` to see how many rows were evicted. Supported payloads have no per-body byte limit by default. Set `maxPayloadBytes` to a positive value to cap retained bodies.

## Floating counter

Set `EchoNetworkInspector(showOverlayBubble: false)` to hide a mounted ECHO counter while capture continues. The setting defaults to `true`. Add `EchoInspectorOverlay` from `echo_inspector_ui` 0.2.1 or newer to display it.

## Tests, live apps, and isolates

Call `inspector.startNetworkCheck()` in a test and `verify` the number, speed, and result of the calls that follow. Use `safeMode: true` with `onFailure` to report failed calls from a released app without storing private data. Import `package:echo_inspector_core/isolates.dart` to see calls made in background isolates. [Guide](https://pub.dev/packages/echo_network_inspector#find-your-scenario)

## Replay and history

Supply an app-owned `replayHandler` to enable replay with your current transport and authentication. Call `attachHistory` before starting capture to restore and save sanitized history. Native and desktop apps can use `FileEchoHistoryStore` from `package:echo_inspector_core/history_io.dart`. [Replay setup](https://pub.dev/packages/echo_network_inspector#replay-an-http-request) · [History setup](https://pub.dev/packages/echo_network_inspector#persist-history-on-the-device)

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
