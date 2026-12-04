# ECHO Inspector for WebView

Capture fetch and XHR, WebSocket activity, and console events from embedded WebView pages you instrument.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_webview webview_flutter
```

Requires Flutter 3.44 and Dart 3.12 or newer. Use the same `EchoNetworkInspector` instance as your other adapters to see all traffic in one timeline.

## Attach to a WebView controller

Use a trusted HTTP or HTTPS page. Register the capture channel before navigation and inject the script when the page finishes loading.

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_webview/echo_inspector_webview.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<WebViewController> createInspectedWebView(
  EchoNetworkInspector inspector, {
  required Uri page,
}) async {
  final bridge = InspectorWebViewBridge(
    inspector,
    allowedOrigins: {page.origin},
  );
  final controller = WebViewController();
  await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
  await controller.addJavaScriptChannel(
    InspectorWebViewBridge.channelName,
    onMessageReceived: (message) => bridge.handleMessage(message.message),
  );
  await controller.setNavigationDelegate(
    NavigationDelegate(
      onNavigationRequest: (request) {
        final uri = Uri.tryParse(request.url);
        final trusted =
            uri != null &&
            uri.scheme == page.scheme &&
            uri.host == page.host &&
            uri.port == page.port;
        return trusted
            ? NavigationDecision.navigate
            : NavigationDecision.prevent;
      },
      onPageFinished: (_) async {
        final script = bridge.initializationScript;
        if (script.isNotEmpty) await controller.runJavaScript(script);
      },
    ),
  );
  await controller.loadRequest(page);
  return controller;
}
```

Use the returned controller in `WebViewWidget`. For another WebView plugin, register a handler named `InspectorWebViewBridge.channelName`, pass the message string to `bridge.handleMessage`, and inject `bridge.initializationScript` in each trusted document.

## Check the capture

- Search `source:webview` for captured page activity.
- Search `source:webview protocol:websocket event:order.updated` for matching socket messages, or add `phase:received` to see incoming events.
- Search `source:webview phase:console`, open a log, and select **Payload**. Set `capturePlainText: true` on the inspector to include free-text console arguments. Structured and JSON-string arguments go through capture redaction.

For startup requests, use document-start injection when your WebView plugin supports it. The bridge observes instrumented page activity. Browser-managed resource loads and service worker requests fall outside its scope. Restrict navigation and bridge access to trusted content.

[Viewer setup and sample](https://pub.dev/packages/echo_network_inspector)
