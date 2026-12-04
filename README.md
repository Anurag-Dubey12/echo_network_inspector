# ECHO Inspector

Inspect HTTP requests, WebSocket messages, and embedded WebView activity inside your Flutter app. ECHO brings the traffic you instrument into one searchable timeline with request and response details, a waterfall, and tools to share or compare captures.

## Screenshots

| Traffic | Waterfall | Statistics |
| --- | --- | --- |
| ![HTTP, GraphQL, and WebSocket traffic with request outcomes](screenshots/activity.png) | ![Waterfall with request durations and WebSocket event markers](screenshots/waterfall.png) | ![Request counts, success rate, latency, and HTTP outcomes](screenshots/statistics.png) |

See [GraphQL and WebSocket screenshots](#capture-walkthrough) for request details and message payloads.

## Quick start

Use Flutter 3.44 or newer with Dart 3.12 or newer. The install commands use the hosted packages. To try the source checkout, see [Run the sample](#run-the-sample).

### 1. Install ECHO and the adapter you need

For Dio with the in-app viewer, run this from your Flutter app.

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio echo_inspector_ui
```

### 2. Attach ECHO and make a request

```dart
import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

final inspector = EchoNetworkInspector();
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));

Future<void> sendTestRequest() async {
  await dio.get<Object?>('https://jsonplaceholder.typicode.com/posts/1');
}

Future<void> openInspector(BuildContext context) =>
    showEchoNetworkInspector(context, inspector);
```

Call `sendTestRequest()` from a button or another app action. Then call `openInspector(context)` with a context below your app's navigator. In **Traffic**, open **GET /posts/1** to inspect its request headers, response body, and timing.

Keep the inspector and the instrumented client alive for the app or feature that owns them. Close the client and dispose the inspector when that owner is finished.

### 3. Add the floating counter

Mount the overlay in `MaterialApp.builder` and pass the same navigator key to both the app and the overlay.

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

Tap the draggable counter to open ECHO. Press and hold it to reveal circular shortcuts for **Statistics** and **Clear traffic**. Tap **×** at the counter's position to close them. The clear action asks for confirmation. The counter shows the number of retained Traffic entries. Each HTTP exchange counts once, and individual socket messages and WebView console events count separately. Use `showWhenEmpty: false` to reveal it on the first capture. To embed the viewer in a screen, use `EchoNetworkInspectorView(inspector: inspector)`.

See the [runnable quick start](example/example.md) for a complete Flutter app.

## Choose your integrations

| Package | Use it for |
| --- | --- |
| [echo_inspector_core](https://pub.dev/packages/echo_inspector_core) | Shared capture, redaction, traces, and exports |
| [echo_inspector_ui](https://pub.dev/packages/echo_inspector_ui) | Flutter viewer, floating counter, file import, and sharing |
| [echo_inspector_dio](https://pub.dev/packages/echo_inspector_dio) | Traffic from configured Dio instances |
| [echo_inspector_http](https://pub.dev/packages/echo_inspector_http) | Traffic through a wrapped `package:http` client |
| [echo_inspector_websocket](https://pub.dev/packages/echo_inspector_websocket) | Messages and lifecycle events from a WebSocket channel |
| [echo_inspector_webview](https://pub.dev/packages/echo_inspector_webview) | Fetch, XHR, WebSockets, and console events from instrumented WebViews |

Use the same `EchoNetworkInspector` across adapters to see their traffic together. For a headless integration, install the core and your adapter without the viewer. For a single dependency, `flutter pub add echo_network_inspector` installs the umbrella package with all six modules. Its public library is `package:echo_network_inspector/echo_network_inspector.dart`.

### Use an existing HTTP client

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_http/echo_inspector_http.dart';
import 'package:http/http.dart' as http;

http.Client inspectClient(EchoNetworkInspector inspector, http.Client inner) =>
    InspectorHttpClient(inspector, inner);
```

Pass the wrapped client wherever you would use an `http.Client`. Closing it closes the inner client. On native Dart, an existing `dart:io HttpClient` can be adapted with `IOClient` before wrapping it. [HTTP adapter setup](https://pub.dev/packages/echo_inspector_http)

### Capture WebSocket traffic

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';

InspectorWebSocketChannel openChannel(
  EchoNetworkInspector inspector,
  Uri endpoint,
) =>
    InspectorWebSocketChannel.connect(inspector, endpoint);
```

Use the channel's `stream` and `sink` as usual, and close the sink when finished. JSON messages with a top-level string named `event`, `type`, or `action` show the event name next to **Sent** or **Received**. [WebSocket adapter setup](https://pub.dev/packages/echo_inspector_websocket)

### Embedded WebView setup

Attach `InspectorWebViewBridge` to the WebView you want to observe. Register its JavaScript channel, restrict navigation to your trusted origins, and inject the initialization script once for each loaded document. A bridge installed after the page loads starts observing from that point. Use document-start injection when your WebView plugin supports it and you need early page activity. [Complete WebView controller recipe](https://pub.dev/packages/echo_inspector_webview#attach-to-a-webview-controller)

### Protocol coverage

| Traffic | How to capture it |
| --- | --- |
| HTTP and HTTPS | Attach Dio or wrap a `package:http` client. ECHO can observe any method the underlying client sends. Retrofit, Chopper, and other integrations can share an instrumented client. |
| GraphQL over HTTP | Use either HTTP adapter. ECHO recognizes supported GraphQL envelopes and captures operation metadata, variables, and response previews. |
| Server-Sent Events | Consume the stream from the instrumented `package:http` client or use `ResponseType.stream` with Dio. |
| WebSocket and embedded WebView | Attach the corresponding adapter. WebView capture covers instrumented page activity, with browser resource and service worker traffic outside that bridge. |
| gRPC-Web | Recognized over the HTTP adapters with HTTP metadata. |
| Native gRPC, MQTT, webhooks, and other protocols | Use `inspector.recorder(...)` from your client's or server integration's callbacks. |

## Use the inspector

- **Traffic** groups each HTTP exchange so its request, response, and error are easy to open. Structured bodies offer **Formatted** and **Tree** views.
- **Waterfall** shows how calls overlap. **Statistics** summarizes the filtered traffic and separates SSE timings from ordinary HTTP latency.
- **Compare call** or **Compare event** lets you pick a second entry and review changed fields.
- **Search** accepts text and can combine filters. Use quotes around values with spaces.

| Search query | Finds |
| --- | --- |
| `status:4xx method:POST` | Failed HTTP POST requests with a 4xx response |
| `source:webview phase:console` | JavaScript console events |
| `event:order.updated phase:received` | Incoming socket messages whose names match, including WebView sockets |
| `protocol:sse` | Server-Sent Events traffic |
| `trace:"Checkout"` | Traffic associated with an app action named Checkout |

Group an action across adapters with a trace. Requests and connections started inside `runInTrace` inherit the trace. Pass it explicitly when a callback runs in a separate execution context, such as a WebView bridge.

```dart
final checkout = inspector.createTrace('Checkout');
await inspector.runInTrace(checkout, () => dio.post('/orders'));
```

## Capture walkthrough

### GraphQL

Open a GraphQL call to check its outcome, inspect the outgoing operation and variables, and review the response headers and JSON body.

| Overview | Request | Response |
| --- | --- | --- |
| ![GraphQL call overview with HTTP status and GraphQL outcome](screenshots/graphql-overview.png) | ![GraphQL request headers, operation name, and variables](screenshots/graphql-request.png) | ![GraphQL response status, headers, and formatted JSON body](screenshots/graphql-response.png) |

### WebSocket

Search traffic by event name, then open a message to see the connection details or inspect its payload. The sent example shows a redacted token in nested JSON.

| Named events | Event overview |
| --- | --- |
| ![Named WebSocket events with Sent and Received labels](screenshots/websocket-traffic.png) | ![WebSocket event overview with URL, source, and transport](screenshots/websocket-overview.png) |

| Sent payload | Received payload |
| --- | --- |
| ![Sent WebSocket JSON payload with a redacted token](screenshots/websocket-sent.png) | ![Received WebSocket event with a formatted JSON payload](screenshots/websocket-received.png) |

Also see an [HTTP request with a redacted body](screenshots/request-details.png) and a [comparison of two HTTP calls](screenshots/comparison.png).

## Configure capture and redaction

```dart
final inspector = EchoNetworkInspector(
  maxEvents: 500,
  maxPayloadBytes: 8192,
  sensitiveKeys: {'privateField'},
  capturePlainText: false,
);
```

- Capture defaults to debug builds. Set `enabled` when you need an explicit policy.
- `maxEvents` bounds the in-memory history. `maxPayloadBytes` bounds each payload preview.
- Header, query, form, and structured payload keys covered by the redaction policy are masked before storage. Add your app's own sensitive field names with `sensitiveKeys`.
- Set `capturePlainText: true` in a trusted debug session to see free-text bodies and console messages. Use `capturePayloads: false` for metadata-only capture.

## Share or reopen a capture

Use **Share capture** for the whole timeline or **Share session** from an entry. Text reports include request and response details and sanitized cURL where applicable. Use **Share JSON file**, then **Open capture** to inspect the file in a separate read-only view.

ECHO capture JSON supports up to 32 MiB and 20,000 events. For larger captures, share an individual session or a text report. On macOS, enable the [file selector entitlement](https://pub.dev/packages/file_selector#setup) to open files. For programmatic JSON export, import, and debug VM Service access, use `package:echo_inspector_core/diagnostics.dart`.

## Run the sample

From the repository root, run `flutter pub get`. Then run `flutter run` in `example/`. The sample includes HTTP and GraphQL actions, a live Flutter socket, and a local WebView storefront with mock sign-in, token refresh, and console output. Use the Android launch target for the embedded WebView demo.

[Sample and local fixture instructions](example/README.md) · [API reference](https://pub.dev/documentation/echo_network_inspector/latest/)
