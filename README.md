# ECHO Inspector

Inspect HTTP requests, WebSocket messages, and embedded WebView activity inside your Flutter app. ECHO brings the traffic you instrument into one searchable timeline with request and response details, a waterfall, and tools to share or compare captures.

## Screenshots

Tap any screenshot to view it full size.

| Traffic | Waterfall |
| --- | --- |
| [![HTTP, GraphQL, and WebSocket traffic with request outcomes](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/activity.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/activity.png) | [![Request durations and WebSocket event markers](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/waterfall.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/waterfall.png) |

| Statistics | GraphQL overview |
| --- | --- |
| [![Request counts, success rate, latency, and HTTP outcomes](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/statistics.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/statistics.png) | [![GraphQL call overview with HTTP status and GraphQL outcome](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/graphql-overview.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/graphql-overview.png) |

| GraphQL request | GraphQL response |
| --- | --- |
| [![GraphQL request headers, operation name, and variables](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/graphql-request.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/graphql-request.png) | [![GraphQL response status, headers, and formatted JSON](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/graphql-response.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/graphql-response.png) |

| WebSocket traffic | WebSocket overview |
| --- | --- |
| [![Named WebSocket events labeled Sent and Received](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/websocket-traffic.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/websocket-traffic.png) | [![WebSocket event overview with URL, source, and transport](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/websocket-overview.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/websocket-overview.png) |

| WebSocket sent | WebSocket received |
| --- | --- |
| [![Outgoing WebSocket payload with a redacted token](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/websocket-sent.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/websocket-sent.png) | [![Incoming WebSocket event with a formatted JSON payload](https://echo-flutter-site.vercel.app/screenshots/inspector/thumb/websocket-received.webp)](https://echo-flutter-site.vercel.app/screenshots/inspector/full/websocket-received.png) |


## Quick start

ECHO 0.6.1 targets Flutter 3.19 and Dart 3.3 or newer. Published releases through 0.4.3 in the 0.4 series require Flutter 3.24 and Dart 3.5. To try the source checkout, see [Run the sample](#run-the-sample).

On older Android projects, match the Gradle, Android Gradle Plugin, and Java requirements of the sharing plugin selected by Pub. If your existing toolchain needs the older compatible lines, add `share_plus: 10.0.0` and `package_info_plus: 8.0.2` to the app's dependencies. [Share Plus requirements](https://pub.dev/packages/share_plus/versions/10.0.0#requirements) · [Package Info Plus requirements](https://pub.dev/packages/package_info_plus/versions/8.0.2#requirements)

### 1. Install ECHO and the adapter you need

For Dio with the in-app viewer, run this from your Flutter app. The single-instance setup below requires ECHO UI 0.2.4 or newer.

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio echo_inspector_ui
```

### 2. Configure ECHO and attach Dio

Use one inspector for the clients you want to see together. Attach the interceptor to the Dio instance your app uses.

```dart
import 'package:dio/dio.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

final inspector = EchoInspector(showOverlayBubble: true);
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));
```

### 3. Pass the navigator key

ECHO attaches the counter when the app navigator mounts. Tap the counter to open Traffic after making a request through Dio.

```dart
Widget buildApp(Widget home) => MaterialApp(
  navigatorKey: inspector.navigatorKey,
  home: home,
);
```

Set `showOverlayBubble: false` to hide the counter while continuing to capture traffic. For a button or menu, call `showEchoNetworkInspector(context, inspector)` from a context below the navigator. Pass `showWhenEmpty: false` to `EchoInspector` to reveal the counter after the first capture.

The counter shows retained Traffic entries. Each HTTP exchange counts once, and socket messages and WebView console events count separately. Hold the counter for **Statistics** and **Clear traffic**. Tap **×** to close the shortcuts.

Keep the inspector and the instrumented client alive for the app or feature that owns them. When that owner is finished, close the client and dispose the inspector.

See the [runnable Dio checkout example](https://pub.dev/packages/echo_network_inspector/example) for a complete Flutter app.

### Use an existing GoRouter navigator key

Pass the same root `GlobalKey<NavigatorState>` to both `EchoInspector(navigatorKey: key)` and `GoRouter(navigatorKey: key)`. Use that router in `MaterialApp.router(routerConfig: router)`. Register `InspectorDioInterceptor(inspector)` before an auth interceptor that calls `handler.reject(error)`, so ECHO records the response before the logout handler ends the chain.

Run the [offline GoRouter and Dio 401 example](example/README.md#try-gorouter-and-dio-401-capture).

## Choose your integrations

| Package | Use it for |
| --- | --- |
| [echo_inspector_core](https://pub.dev/packages/echo_inspector_core) | Shared capture, redaction, traces, replay configuration, and saved history |
| [echo_inspector_ui](https://pub.dev/packages/echo_inspector_ui) | Flutter viewer, floating counter, repeated-traffic insights, file import, and sharing |
| [echo_inspector_dio](https://pub.dev/packages/echo_inspector_dio) | Traffic from configured Dio instances |
| [echo_inspector_http](https://pub.dev/packages/echo_inspector_http) | Traffic through a wrapped `package:http` client |
| [echo_inspector_websocket](https://pub.dev/packages/echo_inspector_websocket) | Messages and lifecycle events from a WebSocket channel |
| [echo_inspector_webview](https://pub.dev/packages/echo_inspector_webview) | Fetch, XHR, WebSockets, and console events from instrumented WebViews |
| [echo_inspector_native](https://pub.dev/packages/echo_inspector_native) | Optional Android OkHttp and iOS URLSession metadata |

Use the same `EchoNetworkInspector` across adapters to see their traffic together. For a headless integration, install the core and your adapter without the viewer. For a single dependency, `flutter pub add echo_network_inspector` installs the umbrella package with core, the UI, and the Dart and WebView adapters. Add `echo_inspector_native` separately for app-owned Android or iOS clients. Its public library is `package:echo_network_inspector/echo_network_inspector.dart`.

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

Use the channel's `stream` and `sink` as usual, and close the sink when finished. For Flutter and WebView sockets, JSON messages up to 65,536 characters with a top-level `event`, `type`, or `action` identifier show the name next to **Sent** or **Received**, including when payload capture is off. Search by name with `event:order.updated`. Event identifiers are limited to 128 characters and should never contain secrets. Add a field to `sensitiveKeys` to suppress names from that field. [WebSocket adapter setup](https://pub.dev/packages/echo_inspector_websocket)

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

- **Traffic** groups each HTTP exchange so its request, response, and error are easy to open. JSON bodies are shown as formatted, selectable text.
- **Waterfall** shows how calls overlap. **Statistics** summarizes the filtered traffic and separates SSE timings from ordinary HTTP latency.
- **Compare call** or **Compare event** lets you pick a second entry and review changed fields.
- Request and response details scroll through headers and the full retained body in a single view.
- Traffic labels browser and WebView requests **[WEB]** and WebSocket events **[SOCKET]**.
- **Search** accepts text and can combine filters. Use quotes around values with spaces.

| Search query | Finds |
| --- | --- |
| `status:4xx method:POST` | Failed HTTP POST requests with a 4xx response |
| `source:webview phase:console` | JavaScript console events |
| `platform:web client:dio` | Dio calls recorded in a browser, including reopened capture JSON |
| `event:order.updated phase:received` | Incoming socket messages whose names match, including WebView sockets |
| `protocol:sse` | Server-Sent Events traffic |
| `body:ORD-1042` | Calls whose captured request or response body contains the text |
| `duration:>500 -host:cdn` | Calls of 500 ms or longer, excluding hosts that contain cdn |
| `is:mocked` | Calls shaped by an ECHO mock |
| `is:log level:error` | App logs recorded as errors. Use `-is:log` to hide logs |
| `flow:"Checkout"` | Traffic associated with an app action named Checkout |

### Capture and share a flow

Group an action across adapters using ECHO’s trace API. Create a new trace for each run, even when the label stays the same. Use a static feature label that contains no secrets or personal data. Requests and connections started inside `runInTrace` inherit the flow. Pass the trace explicitly across execution contexts, such as a WebView bridge.

```dart
final checkout = inspector.createTrace('Checkout');
await inspector.runInTrace(checkout, () async {
  await dio.get('/cart');
  await dio.post('/orders');
});
```

Search `flow:checkout` to find matching runs. Open a captured entry and tap **View this flow** to scope Traffic, Waterfall, and Statistics to its run. You can also open a specific run with `showEchoNetworkInspector(context, inspector, flow: checkout)`.

Use **Share this flow → Share this flow (.json)** to export that run, including retained request and response events. Other search filters narrow what you see. The export includes the whole selected run. Use **Open capture** in the share menu to reopen the file in a read-only inspector. Existing `trace:` searches still work.

### Compare two flows

Flow comparison requires `echo_inspector_ui` 0.2.2 or newer. Select **Compare flows** in a flow's banner. The current run is **Before**. Choose another captured run or **Open JSON capture** to use a saved flow as **After**. You can also start from a reopened flow and choose a live run. Use **Swap flows** to reverse the comparison.

The result counts added, removed, failed, and slower HTTP requests. ECHO matches by method, scheme, host, port, and path, then pairs repeated requests in capture order. Query values are ignored for matching. Durations are compared when both results have measured timings, and cancelled calls are excluded from timing comparisons. Tap a matched row to open the existing request and response diff.

## Diagnose repeated requests

Open **Statistics → Repeated traffic** and tap a finding to see its calls. Duplicate findings use repeated successful GET or HEAD requests to the same endpoint. **Possible N+1** flags at least three distinct resource IDs in the same two-second burst. ECHO groups calls by client and trace, skips redacted query values, and analyzes the current filtered view. The heuristic shows a pattern to investigate.

## Replay an HTTP request

Configure a `replayHandler` to send a reconstructed request through your app's normal client. This lets the client attach current authentication. The inspector shows **Send again** on eligible completed calls.

```dart
final inspector = EchoNetworkInspector(
  replayHandler: (request) async {
    await dio.requestUri<void>(
      request.uri,
      data: request.jsonBody,
      options: Options(method: request.method, headers: request.headers),
    );
  },
);
dio.interceptors.add(InspectorDioInterceptor(inspector));
```

GET, HEAD, and OPTIONS are eligible by default. Set `allowReplayMutations: true` to enable POST, PUT, PATCH, and DELETE, which ask for confirmation in the inspector. ECHO reconstructs bodyless or complete JSON requests and skips incomplete or redacted URLs and bodies. Imported and restored calls are read-only for replay.

## Show app logs beside traffic

See what the app was doing when a request failed. Turn on automatic logs to record `debugPrint` output, Flutter errors, and uncaught errors:

```dart
final inspector = EchoInspector(captureLogs: true);
```

Or write your own entries:

```dart
inspector.log('Cart loaded', tag: 'Checkout');
inspector.log('Payment failed', level: EchoLogLevel.error, error: error);
```

Tap the floating counter, then **Logs**. Logs written inside `runInTrace` join that flow. They have their own retention limit, so a chatty app does not push out its requests, and the counter shows network traffic only.

Existing error handlers keep running. If your crash reporter replaces them, set it up before ECHO. Plain `print` output is not captured.

ECHO masks bearer tokens and values written as `key: value` or `key=value` with a sensitive key in copies, exports, and saved history. It cannot recognize other secrets in free text, so keep them out of logs.

## Mock an HTTP response

Test empty states, expired sessions, and slow networks without changing the server. Open a captured Dio or `package:http` call, tap **Mock this call**, edit the response, and save. The next matching call receives it. Use the **Simulate** button in Traffic to switch rules on and off.

Rules can also be added in code:

```dart
inspector.mocks
  ..add(EchoMock(url: '/orders', body: {'orders': []}))
  ..add(EchoMock(url: '/login', method: 'POST', statusCode: 401))
  ..add(EchoMock.connectionError(url: 'api.example.com/offline'))
  ..add(EchoMock.latency(url: '/feed/*', delay: Duration(seconds: 3)));
```

`*` is a wildcard. Start with `/` to match a path on every host. Scheme and query are ignored, and the newest matching rule wins. Mocked calls show `[MOCK]` in Traffic and stay marked in exports.

Mocks work only while capture is active, so they are off in release builds by default. They last until the app restarts. WebView, WebSocket, and native traffic is not mocked. On a GraphQL endpoint, a mock made from a captured call answers only that named operation. Pass `operation: 'Orders'` to do the same in code. In Dio, a mocked response skips request interceptors added after ECHO.

## Simulate the network or a whole server

Open **Simulate** from Traffic. These tools apply to Dio and `package:http` calls until the app restarts.

**Network:** choose **Offline**, **Slow** (two extra seconds per call), or **Unstable** (varying delays, and about one call in three fails). Mocks still answer first.

**Saved capture as server:** choose an ECHO JSON file, or open one and tap **Use as server**. The app then receives the saved responses without a backend. Repeated calls get their responses in the order they were captured, and the last one keeps repeating. Calls missing from the capture fail unless you allow them to reach the real server.

```dart
import 'package:echo_inspector_core/diagnostics.dart';

inspector.mocks.network = EchoNetworkPreset.offline;
inspector.mocks.serve(EchoCaptureServer(decodeEchoTrace(json)));
```

Calls match on method, host, path, query, and GraphQL operation name. Capture files hold redacted data, so a served sign-in response contains `[REDACTED]` in place of its token. Add a mock for calls that need a real-looking value. Streams, images, and incomplete bodies are not served.

## Pause and edit a call

Open a captured call and tap **Pause next time**, or add a breakpoint in **Simulate**. The next matching call waits, and the floating counter shows a pause symbol. Tap it to edit the headers, body, or status, then continue or fail the call.

```dart
inspector.breakpoints.add(
  EchoBreakpoint(url: '/orders', method: 'POST', onResponse: true),
);
```

A paused call continues unchanged after five minutes. Set `inspector.breakpoints.timeout` to change that. Client timeouts set outside ECHO, such as `Future.timeout`, keep running while a call waits. With `showSensitiveValues: false`, sensitive headers are masked and bodies that contain sensitive fields cannot be edited. Streams and binary bodies are never editable, and a paused `package:http` response is read fully before the app receives it.

## Inspect from Flutter DevTools

Run a native debug build that uses `EchoInspector`, open DevTools, and enable the **echo_inspector_ui** tab. It shows the same traffic on your desktop with search, details, and comparison. If you create `EchoNetworkInspector` yourself, call `attachEchoInspectorVmService(inspector)` from `package:echo_inspector_core/diagnostics.dart`. DevTools receives redacted data, and the tab is not available for apps running on the web.

## Choose a theme

ECHO is dark by default. Pass `themeMode: ThemeMode.light` or `ThemeMode.system` to `EchoInspector`, or set `echoInspectorThemeMode.value` at any time.

## Persist history on the device

Pass a private application file and attach history before starting capture. On the web, supply your own `EchoHistoryStore` implementation.

```dart
import 'dart:io';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/history_io.dart';

Future<EchoNetworkInspector> openInspector(File privateFile) async {
  final inspector = EchoNetworkInspector();
  await inspector.attachHistory(FileEchoHistoryStore(privateFile));
  return inspector;
}
```

ECHO saves sanitized snapshots and reapplies your current redaction and retention settings when restoring. Pending HTTP calls are excluded from saved history. Clear Traffic also clears the saved snapshot. Saves happen in the background, up to ten seconds apart for very large captures. Call `await inspector.flushHistory()` when you need to confirm a write has completed or handle file errors directly.

## Native Android and iOS capture

```sh
flutter pub add "echo_inspector_native:^0.3.0"
```

The optional `echo_inspector_native` package captures metadata from app-owned OkHttp clients and URLSession data tasks. Attach it to the same inspector and use `source:native` to view its traffic. The bridge sends method, endpoint, status, timing, and available byte counts. Setup requires configuration in the host app's native code. [Native setup](https://pub.dev/packages/echo_inspector_native)

## Capture walkthrough

### GraphQL

Open a GraphQL call to check its outcome, inspect the outgoing operation and variables, and review the response headers and JSON body.

### WebSocket

Search traffic by event name, then open a message to see the connection details or inspect its payload. The sent example shows a redacted token in nested JSON.

Use **Compare call** to review differences between two HTTP requests or responses.

## Configure capture and redaction

```dart
final inspector = EchoNetworkInspector(
  maxEvents: 500,
  maxRetainedBytes: 64 * 1024 * 1024,
  sensitiveKeys: {'privateField'},
  showSensitiveValues: false,
  capturePlainText: false,
);
```

- Capture defaults to debug builds. Set `enabled` when you need an explicit policy.
- `maxEvents` limits the number of retained traffic rows. An HTTP request and its result occupy one row and are evicted together. The Traffic header shows how many rows have been dropped. Supported payloads have no per-body byte limit by default. Set a positive `maxPayloadBytes` value, such as `8 * 1024`, to limit how much the inspector retains per body. `maxRetainedBytes` keeps all bodies together within about 64 MiB by default and drops the oldest completed rows first. Set it to `0` for no budget. JSON capture files have a separate 32 MiB limit.
- Header, query, form, and structured payload keys covered by the redaction policy are masked as `[REDACTED]` before storage. For example, ECHO masks `Authorization`, `Cookie`, `Set-Cookie`, and `X-API-Key` values regardless of header name casing. Add your app's own sensitive field names with `sensitiveKeys`.
- `showSensitiveValues` defaults to `true` for live detail screens. Set it to `false` to mask sensitive headers and body fields on screen. ECHO’s report buttons, exports, saved history, and replay use redacted capture data.
- Set `capturePlainText: true` in a trusted debug session to see free-text bodies and console messages. Use `capturePayloads: false` for metadata-only capture.

## Share or reopen a capture

Use **Share capture** for the whole timeline or **Share session** from an entry. Text reports include request and response details and sanitized cURL where applicable. Use **Copy ECHO report** on a detail screen to copy its branded report. Use **Share JSON file**, then choose **Open capture** from the share menu to inspect the file in a separate read-only view.

Use **Share HTTP archive (.har)** to export HTTP and GraphQL exchanges for HAR-compatible tools. HAR applies ECHO’s redaction rules, includes structured JSON body previews where available, and omits free-text or incomplete bodies. Use ECHO JSON to include individual socket messages and console events. Programmatic HAR export is available as `encodeEchoHar` in `package:echo_inspector_core/diagnostics.dart`.

ECHO capture JSON supports up to 32 MiB and 20,000 events. For larger captures, share an individual session or a text report. On macOS, enable the [file selector entitlement](https://pub.dev/packages/file_selector#setup) to open files. For programmatic JSON export, import, and debug VM Service access, use `package:echo_inspector_core/diagnostics.dart`.

On Web, including Wasm builds, text can be copied to the clipboard. Attachment actions use the browser share sheet when available and download the file when sharing is unavailable.

## Release checks

GitHub Actions checks the minimum supported Flutter SDK and current stable on pushes and pull requests. A version tag beginning with `v` or a manual workflow run also validates every publishable package with `flutter pub publish --dry-run`. Release the core first, then the UI and adapters, and finally the umbrella package.

## Run the sample

From the repository root, run `dart tool/bootstrap.dart` to generate local package overrides. Then run `flutter pub get` and `flutter run` in `example/`. Local overrides are ignored by Git and hosted dependency declarations stay in each package's pubspec. The sample includes HTTP and GraphQL actions, a live Flutter socket, and a local WebView storefront with mock sign-in, token refresh, and console output. Use the Android launch target for the embedded WebView demo.

[Runnable quick start](https://pub.dev/packages/echo_network_inspector/example) · [API reference](https://pub.dev/documentation/echo_network_inspector/latest/)
