# ECHO Inspector for WebView

See what a web page does inside your Flutter app: its API calls with full bodies, console, JavaScript errors, WebSockets, live event streams, forms, and files that fail to load.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_webview webview_flutter
```

Requires Flutter 3.19 and Dart 3.3 or newer. Use the same `EchoNetworkInspector` instance as your other adapters to see all traffic in one timeline.

## Attach to a WebView controller

Use a trusted HTTP or HTTPS page. Register the capture channel before you open the page. Run the script when the page starts, so early API calls are seen, and again when it finishes, in case the first try was too soon. Running it twice is safe.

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
  Future<void> capture() async {
    final script = bridge.initializationScript;
    if (script.isEmpty) return;
    try {
      await controller.runJavaScript(script);
    } catch (_) {
      // The page may not accept scripts yet.
    }
  }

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
      onPageStarted: (_) => capture(),
      onPageFinished: (_) => capture(),
      onWebResourceError: (error) {
        if (error.isForMainFrame ?? false) {
          bridge.recordLoadError(error.url, error.description);
        }
      },
    ),
  );
  await controller.loadRequest(page);
  return controller;
}
```

Use the returned controller in `WebViewWidget`. For another WebView plugin, register a handler named `InspectorWebViewBridge.channelName`, pass the message string to `bridge.handleMessage`, and inject `bridge.initializationScript` in each trusted document.

## What is captured

| In the page | What ECHO shows |
| --- | --- |
| `fetch` and `XMLHttpRequest` | Method, address, headers, status, timing, and complete readable bodies |
| Console | `log`, `info`, `warn`, `error`, `debug`, `table`, `dir`, `trace`, `assert`, `count`, `time`, and `group`, with objects and error stacks |
| JavaScript errors | Uncaught errors, unhandled promise rejections, and requests blocked by the page's security policy |
| WebSocket | Connection changes and every message |
| `EventSource` and event streams read with `fetch` | Each message with its event name |
| `sendBeacon` and POST forms | The data that was sent. Browsers do not show the page the response |
| The page itself | Status, load time, and address changes in single-page apps |
| Images, scripts, styles, and fonts | The ones that fail. Use `InspectorWebViewBridge(captureResources: true)` to list all of them |

Calls that finished before the script ran are listed with their address and timing only. Plain text in the console is always shown. `token: abc` and similar text is masked when you save or share, but ECHO cannot recognize every secret in a sentence. Plain-text and HTML responses need `capturePlainText: true` on the inspector.

## Check the capture

- Search `source:webview` for captured page activity.
- Search `source:webview protocol:websocket event:order.updated` for matching socket messages, or add `phase:received` to see incoming events.
- Search `source:webview phase:console` for the console, or add `level:error` to see only errors.

To catch every startup request with its body, use document-start injection when your WebView plugin supports it, such as `initialUserScripts` in `flutter_inappwebview`. Frames inside the page, web workers, and service workers are not captured. Restrict navigation and bridge access to trusted content.

[Viewer setup and sample](https://pub.dev/packages/echo_network_inspector)
