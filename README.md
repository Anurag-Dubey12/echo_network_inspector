# ECHO Inspector

Inspect an entire Flutter app action from the first HTTP request to the final WebSocket message. Echo brings Dart HTTP clients, embedded WebViews, and streaming protocols into one in-app workspace.

## Screenshots

| Activity | Request details | Waterfall | Statistics | Comparison |
| --- | --- | --- | --- | --- |
| ![Grouped network activity](doc/screenshots/activity.png) | ![Dark request details with a JSON tree](doc/screenshots/request-details.png) | ![Request timing waterfall](doc/screenshots/waterfall.png) | ![Dark capture statistics](doc/screenshots/statistics.png) | ![HTTP call comparison](doc/screenshots/comparison.png) |

The screenshots use sample data. ECHO Inspector uses a dark theme.

## What you can do

- Scan one row per HTTP exchange, with status, duration, source, and trace context. WebSocket messages, SSE events, and WebView console entries stay individually inspectable.
- Search with terms such as `status:4xx method:POST`, `protocol:sse`, `phase:console`, or `trace:"Sample order"`. Use a source query such as `source:webview` to narrow the view.
- Open a request to inspect captured headers and query parameters. The body preview appears below the headers. JSON previews offer **Formatted** and **Tree** tabs.
- Use **Waterfall** to see overlap and **Statistics** to see request counts, errors, response times, and method and status distributions. These views use the filtered, retained capture history.
- Choose **Compare call** for HTTP or **Compare event** for socket messages and other traffic. Pick a second entry to see changed fields by section, and use **Swap entries** to reverse the comparison. Use the share menu to export the redacted capture or a single session as a text report or formatted JSON. The text report includes request and response sections, with a sanitized cURL example when a request is available.

## Quick start

Requires Dart 3.12 and Flutter 3.44 or newer. The commands below use hosted
packages once version 0.1.0 is available. To try a local checkout, see
[Run the example](#run-the-example).

### 1. Install the modules you use

For a Dio app with the in-app viewer:

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio echo_inspector_ui
```

| Package | Provides |
| --- | --- |
| [echo_inspector_core](https://pub.dev/packages/echo_inspector_core) | Share one capture buffer, redaction policy, and trace context across your Flutter app. |
| [echo_inspector_ui](https://pub.dev/packages/echo_inspector_ui) | Browse captured traffic in a dark, in-app Flutter inspector with search, details, comparison, a waterfall, and statistics. |
| [echo_inspector_dio](https://pub.dev/packages/echo_inspector_dio) | Capture HTTP requests made by an existing Dio client. |
| [echo_inspector_http](https://pub.dev/packages/echo_inspector_http) | Capture HTTP traffic through a standard `package:http` client. |
| [echo_inspector_websocket](https://pub.dev/packages/echo_inspector_websocket) | Record WebSocket connection events and messages in both directions. |
| [echo_inspector_webview](https://pub.dev/packages/echo_inspector_webview) | Capture fetch and XHR metadata, WebSocket activity, and console events from embedded WebView pages you instrument. |

Use `flutter pub add echo_network_inspector` for the all-in-one package.
It exports the core, viewer, and all four adapters. For capture without
the viewer, install the core and the adapter your app uses.

### 2. Attach a client and open the inspector

```dart
import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

final inspector = EchoNetworkInspector();
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));

Future<void> openNetworkInspector(BuildContext context) =>
    showEchoNetworkInspector(context, inspector);
```

Use the same inspector for the clients you want to correlate. Open it from a debug button or menu, or embed `EchoNetworkInspectorView(inspector: inspector)`. Close your clients and dispose of the inspector from their owner.

### 3. Add a floating launcher

Mount the overlay in your app builder and share the navigator key with it. The draggable badge stays visible across screens and shows the total number of retained HTTP calls as traffic arrives. This includes GraphQL and WebView HTTP calls. Set `showWhenEmpty: false` to reveal it on the first HTTP call.

```dart
final navigatorKey = GlobalKey<NavigatorState>();

Widget buildApp(Widget home) => MaterialApp(
  navigatorKey: navigatorKey,
  builder: (_, child) => EchoInspectorOverlay(
    inspector: inspector,
    navigatorKey: navigatorKey,
    child: child!,
  ),
  home: home,
);
```


## Add package:http and WebSocket capture

```sh
flutter pub add http echo_inspector_core echo_inspector_http echo_inspector_websocket
```

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_http/echo_inspector_http.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';
import 'package:http/http.dart' as http;

final inspector = EchoNetworkInspector();
final client = InspectorHttpClient(inspector, http.Client());
final socket = InspectorWebSocketChannel.connect(
  inspector,
  Uri.parse('wss://api.example.com/updates'),
);
```

Use the wrapped client and channel through their normal APIs. Dio, `package:http`, and WebSocket integrations also work on Flutter Web.

## Embedded WebView setup

```sh
flutter pub add webview_flutter echo_inspector_core echo_inspector_webview
```

With `webview_flutter`, register the bridge channel and navigation policy before loading your page. The example below injects after the page finishes loading.

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_webview/echo_inspector_webview.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<WebViewController> createInspectedWebView(
  EchoNetworkInspector inspector,
) async {
  final page = Uri.parse('https://app.example.com');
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
        final trusted = uri != null &&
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

Use the returned controller with `WebViewWidget`. For earlier capture, use a WebView plugin that can install user scripts at document start. Expose the bridge only to trusted content. The origin in the bridge message comes from the page itself. Fetch and XHR report metadata. Browser service workers and resource loads fall outside the bridge.

## Redaction and capture limits

The inspector defaults to debug builds and keeps up to 500 events in memory. Common sensitive header, query, form, and JSON keys are masked before storage. Add app-specific keys with `sensitiveKeys`. Free-text previews are opt-in with `capturePlainText`, and you can turn off all payload previews with `capturePayloads: false`. Structured and binary previews are bounded. Streamed `package:http` bodies are observed as the caller consumes them. Secrets encoded in URL paths or stored under unrecognized keys may still be visible.

```dart
final inspector = EchoNetworkInspector(
  maxEvents: 500,
  sensitiveKeys: {'session_id', 'refreshToken'},
  capturePlainText: false,
);
```

## Supported integrations

Every HTTP method supported by the underlying client is captured. This includes GET, HEAD, POST, PUT, PATCH, DELETE, OPTIONS, CONNECT, TRACE, and extension methods such as PROPFIND. Browser and server restrictions still apply to actual requests.

| Protocol or source | Capture |
| --- | --- |
| Dio and `package:http` | Automatic after attaching the interceptor or client wrapper. Includes forwarded HTTP methods, headers, elapsed time, errors, and bounded payload previews. |
| Retrofit, Chopper, and platform-specific HTTP clients | Automatic when the integration uses an instrumented Dio or `package:http` client. On native Dart, an existing `dart:io HttpClient` can be passed to `IOClient` and wrapped with `InspectorHttpClient`. |
| GraphQL over HTTP | Recognizes GraphQL request envelopes, supported media types, and common GET queries. Captures permitted operation metadata, variables and responses. Document text and raw GET variables are omitted from reports. |
| SSE | Streams events as the consumer reads them. Use `InspectorHttpClient` or set Dio's response type to `ResponseType.stream`. |
| WebSockets | Automatic after wrapping a `WebSocketChannel`. Captures the lifecycle and messages in both directions. |
| Embedded WebViews | Injected JavaScript captures fetch and XHR metadata, WebSocket messages, and console events in instrumented documents. |
| gRPC-Web | Recognizes the media type through either HTTP adapter and captures HTTP metadata. Binary frame decoding requires a protocol-aware integration. |
| GraphQL subscriptions, native gRPC, MQTT, webhooks, TCP, UDP, and custom streams | Report from client, interceptor, or handler callbacks through `NetworkRecorder`. |
| Native SDKs and incoming backend webhooks | Report only events available through your SDK callbacks or backend integration. The package does not intercept all OkHttp or URLSession traffic, or observe server-to-server calls from Flutter. |

## Correlate an action across integrations

Create a trace once at the start of an action. Requests and connections started inside `runInTrace` inherit it. Pass the same trace explicitly to adapters that run in another execution context.

```dart
final checkout = inspector.createTrace('Checkout');
await inspector.runInTrace(checkout, () => dio.post('/orders'));

final bridge = InspectorWebViewBridge(
  inspector,
  allowedOrigins: {'https://app.example.com'},
  trace: checkout,
);

final updates = inspector.recorder(
  label: 'Orders/Watch',
  protocol: NetworkProtocol.grpc,
  trace: checkout,
);
updates.record(NetworkPhase.received, payload: {'orderId': 42});
```

Search for `trace:"Checkout"` to see related sessions. For connections shared across actions, pass the relevant trace to a recorder for each application operation.

Use `encodeEchoTrace(inspector.events)` to export a versioned JSON snapshot of the stored events. Call `attachEchoInspectorVmService(inspector)` to enable native debug VM Service commands for reading and clearing the timeline. Pass `null` when detaching the inspector.

## Open a saved capture

In **ECHO Inspector**, choose **Share capture**, then **Share JSON file**.
On the receiving device, tap **Open capture** and select the file. The capture
opens offline in its own read-only view with search, waterfall, statistics,
details, and entry comparison. Back returns to the live inspector.

ECHO version 1 JSON import and export support up to 32 MiB and 20,000 events.
If the full capture is over either limit, open an individual entry and share
its session instead, or export a text report.
Previously saved captures still open. New exports also retain the client name
and observed body size when the adapter provides them. Imports display the
values stored in the file, including the redaction applied by the original
recorder. Use the `diagnostics.dart` entry point for `decodeEchoTrace` in Dart
tools or tests.

On macOS, enable the `com.apple.security.files.user-selected.read-only`
entitlement in the host app to open files. See the [file selector setup](https://pub.dev/packages/file_selector#setup).

### Where to make changes

| Location | Responsibility |
| --- | --- |
| `packages/echo_inspector_core/lib/src/domain` | Events, traces, and protocol enums |
| `packages/echo_inspector_core/lib/src/application` | Live recording, retention, and redaction policy |
| `packages/echo_inspector_core/lib/src/infrastructure` | Versioned JSON import and export |
| `packages/echo_inspector_ui/lib/src/infrastructure` | Platform file picker and share sheet |
| `packages/echo_inspector_ui/lib/src/presentation` | Flutter navigation, screens, widgets, and view models for search and comparison |

The file picker passes JSON to the core decoder. The presentation layer receives
the resulting events and uses the same view models for live and imported traffic.
The root `lib` contains compatibility entry points. Start in the UI package to
change the inspector screens.

## Code layout

- `packages/echo_inspector_core` owns capture, redaction, diagnostics, and shared protocol helpers.
- `packages/echo_inspector_ui` owns the inspector, comparison, overlay, and sharing.
- Each client module depends on the core and owns its adapter. The WebView bridge works with your choice of WebView plugin.
- Root `lib/` exposes the compatibility imports. The example uses the modules directly.

Import `package:echo_inspector_core/diagnostics.dart` to use the export and Dart VM Service helpers from a modular installation.

## Run the example

Run `flutter pub get` at the repository root, then run the app from `example/`.

The [sample project](example/README.md) uses public HTTP, GraphQL, and WebSocket APIs by default. Android includes a bundled WebView page, and an optional local fixture provides repeatable traffic and SSE checks.

Maintainers can follow the [release guide](doc/release.md).
