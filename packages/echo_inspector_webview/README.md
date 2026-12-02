# ECHO Inspector for WebView

Capture fetch and XHR metadata, WebSocket activity, and console events from embedded WebView pages you instrument.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_webview
```

Requires Dart 3.12 and Flutter 3.44 or newer.

## Quick start

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_webview/echo_inspector_webview.dart';

final inspector = EchoNetworkInspector();
final bridge = InspectorWebViewBridge(
  inspector,
  allowedOrigins: {'https://app.example.com'},
);
```

Register a JavaScript message channel named `InspectorWebViewBridge.channelName` in your WebView plugin and pass each message string to `bridge.handleMessage`. Inject `bridge.initializationScript` in each trusted document. Use document-start injection if your plugin supports it and early page requests matter. Restrict navigation and bridge access to trusted content. Browser-managed resource loads and requests from service workers fall outside the bridge. [WebView controller example](https://pub.dev/packages/echo_network_inspector#embedded-webview-setup)

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
