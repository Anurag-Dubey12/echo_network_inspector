# ECHO Inspector

**See every network call your connected clients make, right inside your Flutter app. Then fake, pause, or replay those calls to test any situation.**

| Inspect | Details | Mock | Simulate |
| :---: | :---: | :---: | :---: |
| [![List of captured HTTP and WebSocket calls with status and timing](screenshots/activity.png)](screenshots/activity.png) | [![Formatted JSON response of one call](screenshots/response.png)](screenshots/response.png) | [![Editor that turns a captured call into a mock response](screenshots/mock.png)](screenshots/mock.png) | [![Screen with offline, slow, and unstable networks, breakpoints, and mocks](screenshots/simulate.png)](screenshots/simulate.png) |

## What is ECHO?

When a screen shows the wrong data or an API call fails, you need to know what the app sent and what came back. ECHO shows you on the device itself. There is no proxy to configure, no certificate to install, and no cable needed.

Add it once, and a small floating circle appears over your app. Tap it to see your calls, search them, and test how your app behaves when things go wrong.

It is made for **developers** who debug APIs, **testers** who report bugs, and **teams** who need to build before the backend is ready.

## What you can do

| Feature | What it does |
| --- | --- |
| **Inspect** | Read headers, bodies, status, and timing for HTTP, GraphQL, WebSocket, Server-Sent Events, and WebView traffic |
| **Search** | Find a call by any text in its address, headers, or body, or filter by errors, speed, and more |
| **Mock** | Replace a real response with your own, such as an empty list, a 401, or a failed connection |
| **Simulate** | Switch to an offline, slow, or unstable network with one tap |
| **Work offline** | Use a saved capture as a server, so the app runs without a backend |
| **Pause and edit** | Stop a call, change its request or response, then continue |
| **Diagnose** | Spot duplicate and N+1 calls, compare two runs, and see app logs beside each failure |
| **Share** | Send a readable report, cURL, HAR, or JSON file with sensitive fields masked |
| **View on desktop** | Open the same traffic in Flutter DevTools |

## Will it work in my app?

| Question | Answer |
| --- | --- |
| Which platforms? | Android, iOS, web, macOS, Windows, and Linux |
| Which clients? | Dio and `package:http`, plus anything built on them, such as Retrofit and Chopper. WebSocket, WebView, native Android and iOS, and custom protocols have their own setup |
| Which Flutter version? | Flutter 3.19 and Dart 3.3 or newer |
| How much code? | One inspector, one line per Dio or `package:http` client, and one navigator key |
| Does it run in my store app? | Capture is off in profile and release builds unless you turn it on |
| Is my data sent anywhere? | No. Traffic stays on the device unless you share it or open DevTools |
| Are passwords visible? | Common secrets are masked in everything you save, copy, or share. The live screen shows real values by default, and you can hide them there too |

WebView capture needs a platform that your WebView plugin supports. The DevTools tab does not support apps running in a browser.

## Quick start

**1. Install ECHO** next to your HTTP client. This example uses Dio.

```sh
flutter pub add echo_network_inspector dio
```

**2. Create one inspector, connect your client, and pass the navigator key.**

```dart
import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';

final inspector = EchoInspector();
final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));

void main() => runApp(
      MaterialApp(
        navigatorKey: inspector.navigatorKey,
        home: Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () =>
                  dio.get<Object?>('https://jsonplaceholder.typicode.com/posts/1'),
              child: const Text('Send request'),
            ),
          ),
        ),
      ),
    );
```

**3. Run the app and tap the floating circle.** Every call is listed there. Tap one to see its headers, body, status, and timing.

The circle shows how many calls were captured. It turns red after a failure and shows a pause symbol when a call is waiting at a breakpoint. Drag it anywhere, or hold it for **Statistics** and **Clear traffic**.

See the [full example app](https://pub.dev/packages/echo_network_inspector/example).

## Find your scenario

| I want to | Go to |
| --- | --- |
| **Connect** Dio, `package:http`, GraphQL, WebSocket, WebView, gRPC, or native calls | [Connect your client](#connect-your-client) |
| Use GoRouter or my own navigator key | [GoRouter](#use-gorouter-or-your-own-navigator-key) |
| **Find** one call among hundreds | [Search](#search-and-filter) |
| See every call behind one action, such as checkout | [Flows](#capture-and-share-a-flow) |
| Learn why a screen got slower or started failing | [Compare two flows](#compare-two-flows) |
| Spot duplicate and N+1 calls | [Repeated requests](#diagnose-repeated-requests) |
| See what the app was doing when a call failed | [App logs](#show-app-logs-beside-traffic) |
| Send a call again | [Replay](#replay-an-http-request) |
| **Test** an empty list, a 500 error, or an expired session | [Mocks](#mock-an-http-response) |
| Test without internet or on a bad connection | [Network presets](#simulate-the-network) |
| Run the app without a backend, or reproduce a tester's bug | [Saved capture as a server](#use-a-saved-capture-as-a-server) |
| Change a request or response while it happens | [Breakpoints](#pause-and-edit-a-call) |
| **Share** a bug with a teammate | [Share a capture](#share-or-reopen-a-capture) |
| Keep traffic after the app restarts | [History](#persist-history-on-the-device) |
| View traffic on my computer | [DevTools](#inspect-from-flutter-devtools) |
| Give testers ECHO, or protect private data | [Settings and privacy](#configure-capture-and-redaction) |
| Fix a problem with ECHO | [Troubleshooting](#troubleshooting) |

## Connect your client

Use the **same inspector** for every client, so all traffic appears in one timeline. The examples below reuse `inspector` and `dio` from the quick start.

| Your app uses | What to do |
| --- | --- |
| Dio | `dio.interceptors.add(InspectorDioInterceptor(inspector))` |
| `package:http` | Wrap the client with [`InspectorHttpClient`](#packagehttp) |
| Retrofit or Chopper | Give it the connected Dio or `package:http` client |
| GraphQL over HTTP | Send it through a connected HTTP client. ECHO shows the operation, variables, and response |
| Server-Sent Events | Read the stream from a connected client. With Dio, use `ResponseType.stream` |
| WebSocket | Open it with [`InspectorWebSocketChannel`](#websocket) |
| Embedded WebView | Attach [`InspectorWebViewBridge`](#webview) |
| gRPC, MQTT, or another protocol | Report events with [`inspector.recorder`](#grpc-mqtt-and-other-protocols) |
| Android OkHttp or iOS URLSession | Add [`echo_inspector_native`](#native-android-and-ios-capture) |

### Dio

Add ECHO to each Dio instance you want to see. Place it **before** any interceptor that can stop a call, such as an auth interceptor that calls `handler.reject`. Otherwise ECHO misses the result. Headers added by interceptors after ECHO are sent normally but are not shown.

### package:http

```dart
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:http/http.dart' as http;

final http.Client client = InspectorHttpClient(inspector, http.Client());
```

Use `client` wherever you called `http.get` or `http.post` before. Top-level functions such as `http.get` create their own client, so ECHO cannot see them.

### WebSocket

```dart
final channel = InspectorWebSocketChannel.connect(
  inspector,
  Uri.parse('wss://example.com/live'),
);
channel.stream.listen((message) => debugPrint('$message'));
channel.sink.add('{"event":"order.watch","id":42}');
```

Use `stream` and `sink` as usual, and close the sink when you finish. If a JSON message has an `event`, `type`, or `action` field, its name appears in the list, so you can search `event:order.watch`. [WebSocket details](https://pub.dev/packages/echo_inspector_websocket)

### WebView

ECHO records fetch, XHR, WebSocket, and console activity from pages you trust. Three parts connect it to your `WebViewController`:

```dart
final bridge = InspectorWebViewBridge(
  inspector,
  allowedOrigins: {'https://example.com'},
);
await controller.addJavaScriptChannel(
  InspectorWebViewBridge.channelName,
  onMessageReceived: (message) => bridge.handleMessage(message.message),
);
// Run this from NavigationDelegate.onPageFinished.
await controller.runJavaScript(bridge.initializationScript);
```

Also limit navigation to your own pages. [Complete WebView setup](https://pub.dev/packages/echo_inspector_webview#attach-to-a-webview-controller)

### gRPC, MQTT, and other protocols

Create a recorder for an operation or connection, then report what happens in your client's callbacks:

```dart
final recorder = inspector.recorder(
  protocol: NetworkProtocol.mqtt,
  label: 'orders/updates',
);
recorder.record(NetworkPhase.opened);
recorder.record(NetworkPhase.received, payload: {'orderId': 42});
recorder.record(NetworkPhase.closed);
```

For a stream, `recorder.observeIncoming(stream)` records each message and passes it on.

### Native Android and iOS capture

```sh
flutter pub add echo_inspector_native
```

This optional package shows the method, address, status, timing, and sizes of calls made by your own OkHttp clients and URLSession data tasks. It does not capture headers or bodies, and it needs a few lines in the native project. [Native setup](https://pub.dev/packages/echo_inspector_native)

### Use GoRouter or your own navigator key

Give the same key to ECHO and your router:

```dart
final rootKey = GlobalKey<NavigatorState>();
final inspector = EchoInspector(navigatorKey: rootKey);
final router = GoRouter(navigatorKey: rootKey, routes: routes);
```

To open ECHO from your own button or debug menu instead, hide the circle with `EchoInspector(showOverlayBubble: false)` and call:

```dart
showEchoNetworkInspector(context, inspector);
```

## Find and understand calls

### Search and filter

Tap a chip such as **Errors**, **Slow**, or **Logs**, or type in the search box. Plain words match addresses, headers, and bodies. Combine filters with spaces, put `-` in front to exclude, and use quotes around values with spaces.

| Type this | To find |
| --- | --- |
| `ORD-1042` | Any call that mentions this text |
| `status:4xx method:POST` | POST calls that failed with a 4xx status |
| `duration:>500 -host:cdn` | Calls of 500 ms or longer, except from hosts containing `cdn` |
| `body:expired` | Calls with this text in the request or response body |
| `flow:"Checkout"` | Calls made during one action |
| `event:order.updated phase:received` | Incoming socket messages with this name |
| `source:webview phase:console` | JavaScript console messages |
| `is:mocked` | Calls that ECHO faked or changed |
| `is:log level:error` | Errors from app logs |

The **Waterfall** tab shows which calls overlap. **Statistics** summarizes success rate and speed. Open a call for **Copy cURL**, **Copy body**, **Mock this call**, and **Compare call**.

### Capture and share a flow

A flow groups every call made by one action, even across clients. Wrap the action:

```dart
final checkout = inspector.createTrace('Checkout');
await inspector.runInTrace(checkout, () async {
  await dio.get<Object?>('https://example.com/cart');
  await dio.post<Object?>('https://example.com/orders');
});
```

Open one of its calls and tap **View this flow** to see only that run, or **Share this flow** to send it to someone. Create a new trace for each run, and keep private data out of its name.

### Compare two flows

Record the same action twice, for example before and after a change. Open one run and tap **Compare flows**, then choose the other run or a saved capture. ECHO lists the added, removed, failed, and slower calls. Tap a call to see exactly what changed.

Calls are matched by method, host, and path. Query values are ignored.

### Diagnose repeated requests

Open **Statistics → Repeated traffic**. ECHO points out:

- **Duplicates:** the same GET or HEAD call made again.
- **Possible N+1:** one call per item, such as `/users/1`, `/users/2`, and `/users/3`, within two seconds.

These are hints to check, not proof of a bug.

### Show app logs beside traffic

See what the app was doing when a call failed. Turn on automatic logs for `debugPrint` output, Flutter errors, and uncaught errors:

```dart
final inspector = EchoInspector(captureLogs: true);
```

Or write your own:

```dart
inspector.log('Cart loaded', tag: 'Checkout');
inspector.log('Payment failed', level: EchoLogLevel.error, error: error);
```

If you use a crash reporter such as Crashlytics, set it up **before** ECHO so both keep working. Plain `print` is not recorded. ECHO masks text such as `token: abc` when you copy or share, but it cannot recognize every secret in a sentence, so keep secrets out of logs.

### Replay an HTTP request

Tell ECHO how to send a request through your client. Completed calls then show **Send again**.

```dart
final EchoInspector inspector = EchoInspector(
  replayHandler: (request) => dio.requestUri<void>(
    request.uri,
    data: request.jsonBody,
    options: Options(method: request.method, headers: request.headers),
  ),
);
```

Your client adds its current sign-in, since saved tokens are masked. Only GET, HEAD, and OPTIONS can be replayed by default. Set `allowReplayMutations: true` to allow POST, PUT, PATCH, and DELETE, which ask for confirmation.

## Test without changing the server

Open **Simulate** (the mask icon) in ECHO. Everything here works with Dio and `package:http`, and resets when the app restarts.

### Mock an HTTP response

Open a call, tap **Mock this call**, edit the response, and save. The next matching call gets your version. Or add mocks in code:

```dart
inspector.mocks
  // An empty list.
  ..add(EchoMock(url: '/orders', body: {'orders': <Object?>[]}))
  // An expired session.
  ..add(EchoMock(url: '/profile', statusCode: 401))
  // A failed connection.
  ..add(EchoMock.connectionError(url: '/payments'))
  // The real response, three seconds late.
  ..add(EchoMock.latency(url: '/feed/*', delay: const Duration(seconds: 3)));
```

| URL | Matches |
| --- | --- |
| `/orders` | This path on every host |
| `/orders/*` | Everything below this path |
| `api.example.com` | Every call to this host |
| `api.example.com/orders` | This path on this host |

Query values are ignored, and the newest matching mock wins. For GraphQL, add `operation: 'Orders'` to match one operation. Mocked calls are marked `[MOCK]`. In Dio, a mocked response skips request interceptors added after ECHO.

### Simulate the network

Choose **Offline**, **Slow** (two more seconds per call), or **Unstable** (random delays, and about one in three calls fails). In code:

```dart
inspector.mocks.network = EchoNetworkPreset.offline;
```

Mocks still answer first, so you can keep one call working while everything else is offline.

### Use a saved capture as a server

Run the app on recorded responses, with no backend or test account. This is the quickest way to reproduce a tester's bug:

1. The tester uses the app, then taps **Share → Share JSON file** in ECHO.
2. You open that file in ECHO with **Share → Open capture**.
3. Tap **Use as server**. The app now gets the tester's responses.

Repeated calls get their responses in the recorded order. Calls missing from the file fail, unless you let them reach the real server. Saved files hide tokens, so a replayed sign-in returns `[REDACTED]`. Add a mock for that call. Streams, images, and incomplete bodies are not served.

```dart
inspector.mocks.serve(EchoCaptureServer(decodeEchoTrace(json)));
```

### Pause and edit a call

Open a call and tap **Pause next time**. When the next matching call starts, the circle shows a pause symbol. Tap it, change the headers, body, or status, and choose **Continue** or **Fail call**.

```dart
inspector.breakpoints.add(
  EchoBreakpoint(url: '/orders', method: 'POST', onResponse: true),
);
```

`onRequest` pauses before sending and is on by default. `onResponse` pauses before your app gets the answer. A call left waiting continues unchanged after five minutes. Your own timeouts, such as `Future.timeout`, keep running. Streams and binary bodies cannot be edited.

## Share and keep captures

### Share or reopen a capture

Tap **Share capture** for everything, or **Share session** inside one call.

| Choose | When |
| --- | --- |
| Share report | Someone wants to read it in chat or email |
| Share JSON file | Someone will open it in ECHO or use it as a server |
| Share HTTP archive (.har) | Someone will open it in Charles, Proxyman, or browser tools |

Sensitive fields are masked in every format. JSON captures hold up to 32 MiB or 20,000 events. To open files on macOS, add the [file selector entitlement](https://pub.dev/packages/file_selector#setup).

### Persist history on the device

Keep traffic between app starts. Call this before the first request, with a private file from a package such as `path_provider`:

```dart
import 'dart:io';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:echo_network_inspector/history_io.dart';

Future<void> keepHistory(EchoInspector inspector, File privateFile) =>
    inspector.attachHistory(FileEchoHistoryStore(privateFile));
```

Saved history is masked, and **Clear traffic** deletes it too. Saves run in the background, up to ten seconds apart for very large captures. Call `await inspector.flushHistory()` to save at once. On the web, provide your own `EchoHistoryStore`.

### Inspect from Flutter DevTools

See the app's traffic on your computer. Run a debug build on a device, emulator, or desktop, open Flutter DevTools, and enable the **echo_inspector_ui** tab. It works automatically with `EchoInspector`. DevTools gets masked data only. Apps running in a browser are not supported.

## Configure capture and redaction

Every setting is optional:

```dart
final inspector = EchoInspector(
  sensitiveKeys: {'nationalId', 'iban'},
  showSensitiveValues: false,
  themeMode: ThemeMode.system,
);
```

| Setting | Default | What it does |
| --- | --- | --- |
| `enabled` | Debug builds | Turns capture on or off |
| `showOverlayBubble` | `true` | Shows the floating circle |
| `showWhenEmpty` | `true` | Shows the circle before the first call |
| `themeMode` | Dark | Uses a dark, light, or system theme |
| `sensitiveKeys` | None | Masks more field names, added to the built-in list |
| `showSensitiveValues` | `true` | Shows real values on the live screen. Shared and saved data is always masked |
| `capturePayloads` | `true` | Records bodies. Turn it off to keep only details such as status and timing |
| `capturePlainText` | `false` | Records text that is not JSON, XML, or a form |
| `captureLogs` | `false` | Records `debugPrint` output and uncaught errors |
| `maxEvents` | `500` | Limits how many calls are kept |
| `maxRetainedBytes` | 64 MiB | Limits memory used by bodies and drops the oldest calls first. `0` removes the limit |
| `maxPayloadBytes` | `0` (no limit) | Limits the size of each body |

ECHO masks common secrets such as `Authorization`, `Cookie`, `X-API-Key`, `password`, `token`, and `session` in headers, addresses, and structured bodies. Spelling style does not matter: `access_token` and `accessToken` are treated the same. Add your app's own private fields with `sensitiveKeys`.

### Give testers a build with ECHO

ECHO is off in profile and release builds. To include it in a test build only, add a build flag and hide real values on screen:

```dart
import 'package:flutter/foundation.dart';

final inspector = EchoInspector(
  enabled: kDebugMode || const bool.fromEnvironment('ECHO'),
  showSensitiveValues: false,
);
```

```sh
flutter build apk --dart-define=ECHO=true
```

Leave the flag out of store builds. Mocks and breakpoints also stop working when ECHO is off.

### Clean up

Most apps keep one inspector for their whole life. If a shorter-lived object owns it, close the client first, then call `inspector.dispose()`.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| The circle does not appear | Pass `inspector.navigatorKey` to `MaterialApp` or GoRouter. Check that this is a debug build, or set `enabled` |
| A call is missing | It used a client that is not connected. This includes `http.get`, `Image.network`, and most third-party SDKs |
| A Dio error is missing | Add ECHO before the interceptor that rejects the call |
| The body says `[Text payload omitted]` | Set `capturePlainText: true` |
| Older calls disappeared | Raise `maxEvents` or `maxRetainedBytes` |
| A mock does nothing | Check that the URL matches, the mock is switched on, and the call uses Dio or `package:http` |
| Every call fails | Open **Simulate** and tap **Turn all off** |
| DevTools has no ECHO tab | Use a debug build that does not run in a browser, then enable the extension in DevTools |
| An older Android project does not build | Match the Gradle and Java versions of the sharing plugin, or add `share_plus: 10.0.0` and `package_info_plus: 8.0.2` to your app. [Requirements](https://pub.dev/packages/share_plus/versions/10.0.0#requirements) |

Still stuck? [Open an issue](https://github.com/Anurag-Dubey12/echo_network_inspector/issues) with your Flutter version and setup code.

## Install only what you need

`echo_network_inspector` includes everything except native capture. To keep an app smaller, install the core and the parts you use instead:

| Package | Use it for |
| --- | --- |
| [echo_inspector_core](https://pub.dev/packages/echo_inspector_core) | Capture, masking, mocks, and history without screens |
| [echo_inspector_ui](https://pub.dev/packages/echo_inspector_ui) | `EchoInspector`, the floating circle, and all screens |
| [echo_inspector_dio](https://pub.dev/packages/echo_inspector_dio) | Dio |
| [echo_inspector_http](https://pub.dev/packages/echo_inspector_http) | `package:http` |
| [echo_inspector_websocket](https://pub.dev/packages/echo_inspector_websocket) | WebSocket channels |
| [echo_inspector_webview](https://pub.dev/packages/echo_inspector_webview) | Embedded WebViews |
| [echo_inspector_native](https://pub.dev/packages/echo_inspector_native) | Android OkHttp and iOS URLSession |

## Contribute

### Run the sample

```sh
dart tool/bootstrap.dart
cd example
flutter pub get
flutter run
```

The first command links the local packages. The sample includes a store, GraphQL, a live socket, and a WebView account page. [Sample guide](example/README.md)

### Release

GitHub Actions tests the packages on every push. Publish the core first, then the UI and adapters, and `echo_network_inspector` last. After changing the inspector screens, rebuild the DevTools tab with `dart tool/build_devtools_extension.dart`.

[Changelog](CHANGELOG.md) · [API reference](https://pub.dev/documentation/echo_network_inspector/latest/)
