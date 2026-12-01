# ECHO Inspector

Inspect an entire Flutter app action from the first HTTP request to the final WebSocket message. Echo brings Dart HTTP clients, embedded WebViews, and streaming protocols into one in-app workspace.

## Screenshots

| Activity | Request details | Waterfall | Statistics | Comparison |
| --- | --- | --- | --- | --- |
| ![Grouped network activity](doc/screenshots/activity.png) | ![Dark request details with a JSON tree](doc/screenshots/request-details.png) | ![Request timing waterfall](doc/screenshots/waterfall.png) | ![Dark capture statistics](doc/screenshots/statistics.png) | ![HTTP call comparison](doc/screenshots/comparison.png) |

The screenshots use sample data. ECHO Inspector follows the device's light or dark appearance.

## What you can do

- Scan one row per HTTP exchange, with status, duration, source, and trace context. WebSocket messages, SSE events, and WebView console entries stay individually inspectable.
- Search with terms such as `status:4xx method:POST`, `protocol:sse`, `phase:console`, or `trace:"Sample order"`. Use a source query such as `source:webview` to narrow the view.
- Open a request to inspect captured headers and query parameters. The body preview appears below the headers. JSON previews offer **Formatted** and **Tree** tabs.
- Use **Waterfall** to see overlap and **Statistics** to see request counts, errors, response times, and method and status distributions. These views use the filtered, retained capture history.
- Select **Compare call** in an HTTP detail view, then select a second completed call to compare captured fields. Use the share menu to export the redacted capture or a single session as a text report or formatted JSON. The text report includes request and response sections, with a sanitized cURL example when a request is available.

## Quick start

### Add the package

For local development, point your Flutter application's `pubspec.yaml` at the checkout. Adjust the path to match your workspace.

```yaml
dependencies:
  echo_network_inspector:
    path: ../echo_network_inspector
```

Run `flutter pub get`. Declare the HTTP or WebSocket client your app uses directly in its own dependencies.

### Attach a client and open the inspector

```dart
import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/widgets.dart';

final inspector = EchoNetworkInspector();
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));

Future<void> openNetworkInspector(BuildContext context) =>
    showEchoNetworkInspector(context, inspector);
```

Use the same inspector for the clients you want to correlate. Open it from a debug button or menu, or embed `EchoNetworkInspectorView(inspector: inspector)`. Close your clients and dispose of the inspector from their owner.

### Add a floating launcher

Mount the overlay in your app builder and share the navigator key with it. The draggable badge stays visible across screens and shows the total number of retained HTTP calls as traffic arrives. This includes GraphQL and WebView HTTP calls. Set `showWhenEmpty: false` to reveal it on the first HTTP call.

```dart
final inspector = EchoNetworkInspector();
final navigatorKey = GlobalKey<NavigatorState>();

MaterialApp(
  navigatorKey: navigatorKey,
  builder: (_, child) => EchoInspectorOverlay(
    inspector: inspector,
    navigatorKey: navigatorKey,
    child: child!,
  ),
  home: const MyHomePage(),
);
```


### Add package:http and WebSocket capture

```dart
import 'package:echo_network_inspector/echo_network_inspector.dart';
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

With `webview_flutter`, register the bridge channel and navigation policy before loading your page. The example below injects after the page finishes loading.

```dart
import 'package:echo_network_inspector/echo_network_inspector.dart';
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

## Capture limits

The inspector defaults to debug builds and keeps up to 500 events in memory. Common sensitive header, query, form, and JSON keys are masked before storage. Add app-specific keys with `sensitiveKeys`. Free-text previews are opt-in with `capturePlainText`, and you can turn off all payload previews with `capturePayloads: false`. Structured and binary previews are bounded. Streamed `package:http` bodies are observed as the caller consumes them. Secrets encoded in URL paths or stored under unrecognized keys may still be visible.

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

Open an event and choose **Show trace** to see its related sessions. For connections shared across actions, pass the relevant trace to a recorder for each application operation.

Use `encodeEchoTrace(inspector.events)` to export a versioned JSON snapshot of the stored events. Call `attachEchoInspectorVmService(inspector)` to enable native debug VM Service commands for reading and clearing the timeline. Pass `null` when detaching the inspector.

## Code layout

- `lib/src/domain/` contains the event and trace models. Each domain enum lives in its own file under `lib/src/domain/enums/`.
- `lib/src/application/` owns capture policy, bounded history, trace context, and the recorder API.
- `lib/src/infrastructure/` contains HTTP, WebSocket, WebView, export, and VM Service adapters.
- `lib/src/presentation/` contains the Flutter inspector UI.

Import `echo_network_inspector.dart` for the complete API, or use the focused entry points `core.dart`, `dio.dart`, `http.dart`, `websocket.dart`, `webview.dart`, `inspector_ui.dart`, and `diagnostics.dart`. The entry points are part of the same pub package.

## Run the example

The [sample project](example/README.md) uses public HTTP, GraphQL, and WebSocket APIs by default. Android includes a bundled WebView page, and an optional local fixture provides repeatable traffic and SSE checks.
