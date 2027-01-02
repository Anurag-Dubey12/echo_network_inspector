# ECHO Inspector

**See your app's network calls right inside your Flutter app. Find out what is wrong, then fake, pause, or replay calls to test any situation.**

| Inspect | Find problems | Mock | Simulate |
| :---: | :---: | :---: | :---: |
| [![List of captured HTTP and WebSocket calls with status and timing](screenshots/activity.png)](screenshots/activity.png) | [![Problems tab with failing, slow, and repeated calls and advice for each](screenshots/problems.png)](screenshots/problems.png) | [![Editor that turns a captured call into a mock response](screenshots/mock.png)](screenshots/mock.png) | [![Screen with offline, slow, and unstable networks, breakpoints, and mocks](screenshots/simulate.png)](screenshots/simulate.png) |

## What is ECHO?

When a screen shows the wrong data or an API call fails, you need to know what the app sent and what came back. ECHO shows you on the device itself. There is no proxy to configure, no certificate to install, and no cable needed.

Add it once, and a small floating circle appears over your app. Tap it to see your calls, search them, and test how your app behaves when things go wrong.

It is made for **developers** who debug APIs, **testers** who report bugs, and **teams** who need to build before the backend is ready.

## What you can do

| Feature | What it does |
| --- | --- |
| **Inspect** | Read headers, bodies, status, and timing for HTTP, GraphQL, WebSocket, Server-Sent Events, and WebView traffic |
| **See everything** | Record Dart HTTP calls you did not connect, such as images and many SDKs, with one setting |
| **Search** | Find a call by any text in its address, headers, or body, or filter by screen, errors, speed, and more |
| **Find problems** | Get a list of failing, slow, large, duplicate, and N+1 calls, changed API responses, and login loops, with advice for each |
| **Mock** | Replace a real response with your own, such as an empty list, a 401, or a failed connection |
| **Simulate** | Switch to an offline, slow, or unstable network with one tap |
| **Work offline** | Use a saved capture as a server, so the app runs without a backend |
| **Pause and edit** | Stop a call, change its request or response, then continue |
| **Diagnose** | See which screen made a call, read app logs beside it, decode a JWT, and compare two runs |
| **Report a bug** | Share one file with your notes, a screenshot, the calls, logs, and device details |
| **Pin** | Keep an important call when traffic is cleared, and add a note for your team |
| **Share** | Send a readable report, cURL, HAR, Postman collection, JSON file, or a ready-made Flutter test, with sensitive fields masked |
| **Guard** | Fail a test when a screen makes too many, slow, or broken calls, and report failed calls from a live app |
| **View on desktop** | Open the same traffic in Flutter DevTools |

## Will it work in my app?

| Question | Answer |
| --- | --- |
| Which platforms? | Android, iOS, web, macOS, Windows, and Linux |
| Which clients? | Dio and `package:http`, plus anything built on them, such as Retrofit and Chopper. Other Dart HTTP calls with `captureAllHttp`. WebSocket, WebView, gRPC, MQTT, Cloud Firestore, and native Android and iOS have their own setup |
| Which Flutter version? | Flutter 3.19 and Dart 3.3 or newer. The optional Firestore package needs Flutter 3.24 |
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

The circle shows how many calls were captured. It turns red after a failure and shows a pause symbol when a call is waiting at a breakpoint. Drag it anywhere, or hold it for **Statistics**, **Report a bug**, and **Clear traffic**.

See the [full example app](https://pub.dev/packages/echo_network_inspector/example).

## Find your scenario

| I want to | Go to |
| --- | --- |
| **Connect** Dio, `package:http`, GraphQL, WebSocket, WebView, gRPC, MQTT, Firestore, or native calls | [Connect your client](#connect-your-client) |
| See images and SDK calls too | [Capture every Dart HTTP call](#capture-every-dart-http-call) |
| Use GoRouter or my own navigator key | [GoRouter](#use-gorouter-or-your-own-navigator-key) |
| **Find** one call among hundreds | [Search](#search-and-filter) |
| See every call behind one action, such as checkout | [Flows](#capture-and-share-a-flow) |
| Learn why a screen got slower or started failing | [Compare two flows](#compare-two-flows) |
| Find slow, failing, and repeated calls | [Problems](#find-problems) |
| See why users get signed out | [Login flows](#follow-an-expired-login) |
| Notice when the backend changes a response | [Problems](#find-problems) |
| Keep one call and write a note on it | [Pins](#pin-a-call-and-add-a-note) |
| Know which screen made a call | [Screen names](#see-which-screen-made-a-call) |
| Check what is inside a token and when it expires | [Tokens](#read-a-token) |
| See what the app was doing when a call failed | [App logs](#show-app-logs-beside-traffic) |
| See BLoC, Riverpod, and screen changes beside calls | [State and screens](#see-state-and-screen-changes) |
| Get a pop-up when a call fails | [Alerts](#get-an-alert-when-a-call-fails) |
| Hide noisy calls, such as analytics | [Filters](#leave-out-noisy-calls-and-logs) |
| Send a call again | [Replay](#replay-an-http-request) |
| **Test** an empty list, a 500 error, or an expired session | [Mocks](#mock-an-http-response) |
| Test without internet or on a bad connection | [Network presets](#simulate-the-network) |
| Run the app without a backend, or reproduce a tester's bug | [Saved capture as a server](#use-a-saved-capture-as-a-server) |
| Change a request or response while it happens | [Breakpoints](#pause-and-edit-a-call) |
| Keep mocks after a restart, or share them | [Saved mocks](#keep-and-share-mocks) |
| Send the app a fake WebSocket message | [WebSocket messages](#send-a-fake-websocket-message) |
| Fail a test when a screen makes too many or slow calls | [Network checks](#check-network-use-in-a-test) |
| Turn a captured flow into a test | [Flutter test](#turn-a-capture-into-a-flutter-test) |
| **Report** a bug with everything a developer needs | [Bug report](#report-a-bug) |
| **Share** a bug with a teammate | [Share a capture](#share-or-reopen-a-capture) |
| Keep traffic after the app restarts | [History](#persist-history-on-the-device) |
| View traffic on my computer | [DevTools](#inspect-from-flutter-devtools) |
| See calls made by background work | [Background isolates](#see-calls-from-background-isolates) |
| Learn about failed calls in my released app | [Live apps](#report-failed-calls-from-a-live-app) |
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
| gRPC | Add [`echo_inspector_grpc`](#grpc-mqtt-and-firestore) |
| MQTT | Add [`echo_inspector_mqtt`](#grpc-mqtt-and-firestore) |
| Cloud Firestore | Add [`echo_inspector_firestore`](#grpc-mqtt-and-firestore) |
| Another SDK or protocol | Wrap the call with [`inspector.track`](#other-sdks-and-protocols) |
| Anything else built on Dart HTTP | Set [`captureAllHttp: true`](#capture-every-dart-http-call) |
| Android OkHttp or iOS URLSession | Add [`echo_inspector_native`](#native-android-and-ios-capture) |

### Capture every Dart HTTP call

```dart
final inspector = EchoInspector(captureAllHttp: true);
```

This also records calls you did not connect, such as `Image.network`, `http.get`, and SDKs written in Dart. Calls from a connected Dio or `package:http` client still appear once.

- Create the inspector **before** other HTTP clients. Clients that already exist are not seen.
- It does not work in browser apps or for plugins that use the phone's own networking. For other isolates, see [background isolates](#see-calls-from-background-isolates).
- If your app sets `HttpOverrides.global`, do that first. ECHO keeps your override working.
- Mocks, network presets, saved captures, and breakpoints work on these calls too. While one applies, ECHO holds the request body in memory until the app has finished writing it.

### Dio

Add ECHO to each Dio instance you want to see. Place it **before** any interceptor that can stop a call, such as an auth interceptor that calls `handler.reject`. Otherwise ECHO misses the result. Headers added by interceptors after ECHO are sent normally but are not shown.

### package:http

```dart
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:http/http.dart' as http;

final http.Client client = InspectorHttpClient(inspector, http.Client());
```

Use `client` wherever you called `http.get` or `http.post` before. Top-level functions such as `http.get` create their own client, so ECHO only sees them with `captureAllHttp`.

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

See everything a trusted page does: API calls with full bodies, console messages, JavaScript errors, WebSockets, live event streams, forms, and files that fail to load. Connect it to your `WebViewController`:

```dart
final bridge = InspectorWebViewBridge(
  inspector,
  allowedOrigins: {'https://example.com'},
);
await controller.addJavaScriptChannel(
  InspectorWebViewBridge.channelName,
  onMessageReceived: (message) => bridge.handleMessage(message.message),
);
Future<void> capture(String url) =>
    controller.runJavaScript(bridge.initializationScript);
await controller.setNavigationDelegate(
  NavigationDelegate(
    onPageStarted: capture, // Catches early API calls.
    onPageFinished: capture, // Running it twice is safe.
    onWebResourceError: (error) =>
        bridge.recordLoadError(error.url, error.description),
  ),
);
```

Do this before you open the page, and limit navigation to your own pages. Add `captureResources: true` to the bridge to list every image and script too. [Complete WebView setup](https://pub.dev/packages/echo_inspector_webview#attach-to-a-webview-controller)

### gRPC, MQTT, and Firestore

These are separate packages, so your app only installs what it uses.

| Package | Connect it with |
| --- | --- |
| [echo_inspector_grpc](https://pub.dev/packages/echo_inspector_grpc) | `GreeterClient(channel, interceptors: [InspectorGrpcInterceptor(inspector)])` |
| [echo_inspector_mqtt](https://pub.dev/packages/echo_inspector_mqtt) | `InspectorMqttClient(inspector, client)` after connecting |
| [echo_inspector_firestore](https://pub.dev/packages/echo_inspector_firestore) | `InspectorFirestore(inspector).getDocument(document)` in place of `document.get()` |

### Other SDKs and protocols

Wrap any call to show it in the timeline. The result and errors reach your app unchanged:

```dart
Future<String> uploadAvatar() => inspector.track(
      'Upload avatar',
      () async => 'avatars/7.png',
      request: {'size': 2048},
    );
```

For a connection that stays open, create a recorder and report what happens:

```dart
final recorder = inspector.recorder(
  protocol: NetworkProtocol.custom,
  label: 'Bluetooth sensor',
);
recorder.record(NetworkPhase.opened);
recorder.record(NetworkPhase.received, payload: {'temperature': 21});
recorder.record(NetworkPhase.closed);
```

For a stream, `recorder.observeIncoming(stream)` records each message and passes it on.

### Native Android and iOS capture

```sh
flutter pub add echo_inspector_native
```

This optional package shows the method, address, status, timing, and sizes of calls made by your own OkHttp clients and URLSession data tasks. Use `EchoNativeCapture(inspector, captureBodies: true)` to add headers and text bodies. It needs a few lines in the native project. [Native setup](https://pub.dev/packages/echo_inspector_native)

### See calls from background isolates

Code in another isolate, such as `Isolate.run`, a sync job, or a push message handler, cannot reach your inspector. Turn on sharing in the app:

```dart
final inspector = EchoInspector(captureIsolates: true);
```

Then create an inspector inside the isolate and connect clients to it as usual:

```dart
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:echo_network_inspector/isolates.dart';
import 'package:http/http.dart' as http;

Future<void> syncOrders() async {
  final inspector = echoForIsolate('Sync');
  final client = InspectorHttpClient(inspector, http.Client());
  await client.get(Uri.parse('https://example.com/orders'));
  client.close();
  inspector.dispose();
}
```

Its calls appear in the same timeline, marked with the name you chose. Type `isolate:sync` to find them. They are dropped while the app itself is closed, and mocks and breakpoints do not reach other isolates. The web has no isolates.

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
| `screen:/checkout` | Calls made while this screen was open |
| `body:expired` | Calls with this text in the request or response body |
| `flow:"Checkout"` | Calls made during one action |
| `event:order.updated phase:received` | Incoming socket messages with this name |
| `source:webview phase:console` | JavaScript console messages. Add `level:error` for errors only |
| `is:mocked` | Calls that ECHO faked or changed |
| `is:pinned` | Calls you pinned |
| `is:log level:error` | Errors from app logs |
| `tag:bloc` | Logs with this tag |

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

### Find problems

Open the **Problems** tab. Each finding comes with advice, and a tap opens the calls behind it.

| Finding | When it appears |
| --- | --- |
| **Keeps failing** | The same endpoint failed two or more times |
| **Login refresh loop** | The token was refreshed three or more times within a minute |
| **API response changed** | A field is missing, null, or has a new type compared with earlier responses |
| **Slow** | A call took one second or longer |
| **Large response** | A response was 1 MiB or larger |
| **Duplicate** | The same GET or HEAD call was made again |
| **Possible N+1** | One call per item, such as `/users/1`, `/users/2`, and `/users/3`, within two seconds |

These are hints to check, not proof of a bug. Mocked calls are left out, except in login loops.

Response changes are found by comparing successful JSON responses from the same endpoint in the current capture. A missing or null field needs at least two earlier responses. To compare across app starts, [keep history](#persist-history-on-the-device).

### Follow an expired login

Open the **Login** tab. ECHO groups each 401 response with the token refresh that followed and the call your app sent again, and tells you how it ended: recovered, still rejected, or refresh failed.

A refresh is a POST or PUT whose path mentions a token or refresh, such as `/auth/refresh` or `/oauth/token`. To test your own handling, [mock](#mock-an-http-response) a 401 and watch this tab.

### Pin a call and add a note

Open a call and tap **Pin**. It stays when older calls are dropped and when you tap **Clear traffic**. Your note appears in the list, in reports, and in files you share. It is shared exactly as you write it. In code, use `inspector.pin(event, note: 'Wrong total')`.

### See which screen made a call

Call details show the screen that was open when the call started. Tap **Screen** above the list to filter by it, or type `screen:/checkout`. ECHO uses the route name from `MaterialApp.routes`, `onGenerateRoute`, or `RouteSettings(name: 'Checkout')`.

With nested routers or tabs, name the screen yourself. For GoRouter:

```dart
router.routerDelegate.addListener(() {
  inspector.screenName =
      router.routerDelegate.currentConfiguration.uri.path;
});
```

### Read a token

When a call carries a JWT, its details show **View token**. ECHO decodes the contents and tells you if the token has expired. This happens only on the live screen. Tokens stay masked in saved and shared data, and ECHO does not check the signature.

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

Each tag gets its own color, so use tags such as `Checkout` or `Payments` as your own log types. To send logs to a crash reporter too:

```dart
final inspector = EchoInspector(
  captureLogs: true,
  onLog: (log) => myCrashReporter.log('${log.label}: ${log.payload}'),
);
```

Add `printToConsole: true` to also print your own logs and every finished call in your computer's console.

### See state and screen changes

Follow the whole story in one list: *button pressed → API call → new state → next screen*.

| To log | Do this |
| --- | --- |
| BLoC and Cubit | Add [echo_inspector_bloc](https://pub.dev/packages/echo_inspector_bloc) and set `Bloc.observer = EchoBlocObserver(inspector)` |
| Riverpod 3 | Add [echo_inspector_riverpod](https://pub.dev/packages/echo_inspector_riverpod) and pass `EchoProviderObserver(inspector)` to `ProviderScope(observers: [...])` |
| Screens | Pass `EchoRouteObserver(inspector)` to `MaterialApp(navigatorObservers: [...])` or `GoRouter(observers: [...])` |

Only type names are logged, because states often hold personal data. Set `includeValues: true` on the BLoC or Riverpod observer to add the values. Screens need a route name.

### Get an alert when a call fails

```dart
final inspector = EchoInspector(alerts: EchoAlerts.failures);
```

A small pop-up appears at the top of the app after a failed call or an error log, and closes after a few seconds. Tap it to open the details. Use `EchoAlerts.all` to see every finished call. Alerts are off by default.

### Leave out noisy calls and logs

```dart
final inspector = EchoInspector(
  filter: EchoCaptureFilter(
    ignoreUrls: ['/health', '*/analytics/*', 'cdn.example.com'],
    ignoreLog: (level, message, tag) => tag == 'Animation',
  ),
);
```

URLs follow the same rules as [mocks](#mock-an-http-response): `*` matches any text, and a path such as `/health` matches every host. Ignored calls still run, but ECHO does not list them, count them, or pass them to `onFailure`.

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

Open **Simulate** (the mask icon) in ECHO. Everything here resets when the app restarts, unless you [keep your mocks](#keep-and-share-mocks). Network tools work with Dio, `package:http`, and every Dart call seen by [`captureAllHttp`](#capture-every-dart-http-call).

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

### Keep and share mocks

Save mocks in a private file so they survive a restart. Add mocks written in code first:

```dart
import 'dart:io';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:echo_network_inspector/history_io.dart';

Future<void> keepMocks(EchoInspector inspector, File privateFile) =>
    inspector.mocks.attachStore(FileEchoHistoryStore(privateFile));
```

To share them with your team, tap **Simulate → Share mocks**. A teammate opens the file with **Import mocks**. The file holds mock bodies exactly as you wrote them, so leave real secrets out.

### Send a fake WebSocket message

Open **Simulate → WebSocket messages**, choose a connection, and write a message. Your app receives it as if the server had sent it, and the server never sees it. You can also open a captured message and tap **Edit and send to app**. In code:

```dart
inspector.sockets.connections.last.receive('{"event":"order.shipped"}');
```

This works for sockets opened with `InspectorWebSocketChannel` while your app is listening.

### Check network use in a test

Fail a widget or integration test when a screen uses the network badly:

```dart
testWidgets('checkout stays light', (tester) async {
  final check = inspector.startNetworkCheck();
  await tester.tap(find.text('Checkout'));
  await tester.pumpAndSettle();
  check.verify(maxCalls: 5, maxDuration: const Duration(seconds: 1));
});
```

The failure message lists the calls behind each broken limit. Failed and unfinished calls also fail the check, unless you pass `allowFailures: true` or `allowUnfinished: true`. Use `url`, `method`, or `screen` to check only some calls, and `minCalls` or `maxResponseBytes` for other limits. Create the inspector with `enabled: true` if the test runs in profile or release mode.

### Turn a capture into a Flutter test

Choose **Share capture → Share Flutter test (.dart)**. The file serves the captured responses in order and checks that your app makes the same calls. Put it in your `test` folder and replace the `TODO` with your own code. To cover one flow, share from **Share this flow**. Masked values such as tokens appear as `[REDACTED]`, so edit them if your code needs them.

## Share and keep captures

### Report a bug

Hold the floating circle and tap **Report a bug**. Write what happened, check the screenshot, and share. Your developer gets one HTML file that opens in any browser, with your notes, the screen, device details, problems, calls, and logs. In ECHO, **Open capture** loads the same file, so they can inspect the calls or use them as a server.

Known secrets are masked, but a screenshot shows whatever was on screen. Turn it off if that is private.

### Share or reopen a capture

Tap **Share capture** for everything, or **Share session** inside one call.

| Choose | When |
| --- | --- |
| Share report | Someone wants to read it in chat or email |
| Share JSON file | Someone will open it in ECHO or use it as a server |
| Share HTTP archive (.har) | Someone will open it in Charles, Proxyman, or browser tools |
| Share Postman collection (.json) | Someone will send the calls again from Postman. Masked headers and query values become variables to fill in |
| Report a bug (.html) | Someone needs the full story in one file |
| Share Flutter test (.dart) | You want a test that repeats this flow |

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

Saved history is masked, and **Clear traffic** deletes everything except pinned calls. Saves run in the background, up to ten seconds apart for very large captures. Call `await inspector.flushHistory()` to save at once. On the web, provide your own `EchoHistoryStore`.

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
| `captureAllHttp` | `false` | Records Dart HTTP calls from clients you did not connect |
| `captureIsolates` | `false` | Shows calls that background isolates record with `echoForIsolate` |
| `captureLogs` | `false` | Records `debugPrint` output and uncaught errors |
| `alerts` | `EchoAlerts.none` | Shows a pop-up after failures or after every call |
| `filter` | None | Leaves out the calls and logs you choose |
| `printToConsole` | `false` | Also prints finished calls and your own logs to the computer's console |
| `onFailure` | None | Runs your code after each failed call |
| `onLog` | None | Runs your code after each app log |
| `safeMode` | `false` | Keeps only failed calls, without private data. Made for live apps |
| `maxEvents` | `500` | Limits how many calls are kept |
| `maxRetainedBytes` | 64 MiB | Limits memory used by bodies and drops the oldest calls first. `0` removes the limit |
| `maxPayloadBytes` | `0` (no limit) | Limits the size of each body. By default, JSON and other readable bodies are shown in full, however large |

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

### Report failed calls from a live app

Learn which calls fail for real users without storing their data. ECHO keeps only failed calls and hands each one to your code:

```dart
final inspector = EchoInspector(
  enabled: true,
  safeMode: true,
  onFailure: (call) => myCrashReporter.log(
    '${call.label} ${call.url} ${call.statusCode ?? call.details}',
  ),
);
```

In safe mode, ECHO never stores headers, bodies, query values, or logs. Numbers, long codes, and email addresses in a path become `{id}`, for example `/users/{id}/orders`. The floating circle is hidden, and mocks and breakpoints do nothing.

ECHO itself sends nothing. What leaves the device depends on your own `onFailure` code. Short names in a path, such as `/users/anna`, are kept, so check your addresses first. `onFailure` also works without safe mode, and then the event includes headers and bodies with known secrets masked.

### Clean up

Most apps keep one inspector for their whole life. If a shorter-lived object owns it, close the client first, then call `inspector.dispose()`.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| The circle does not appear | Pass `inspector.navigatorKey` to `MaterialApp` or GoRouter. Check that this is a debug build, or set `enabled` |
| A call is missing | It matches your `filter`, or it used a client that is not connected. Try `captureAllHttp: true`, and create the inspector before other clients |
| A Dio error is missing | Add ECHO before the interceptor that rejects the call |
| The body says `Capture limit exceeded` | You set `maxPayloadBytes`, or the call moved a file over 5 MiB, such as a video |
| The body says `[Text payload omitted]` | Set `capturePlainText: true` |
| Older calls disappeared | Raise `maxEvents` or `maxRetainedBytes` |
| A mock does nothing | Check that the URL matches, the mock is switched on, and the call uses Dio, `package:http`, or `captureAllHttp` |
| Every call fails | Open **Simulate** and tap **Turn all off** |
| DevTools has no ECHO tab | Use a debug build that does not run in a browser, then enable the extension in DevTools |
| An older Android project does not build | Match the Gradle and Java versions of the sharing plugin, or add `share_plus: 10.0.0` and `package_info_plus: 8.0.2` to your app. [Requirements](https://pub.dev/packages/share_plus/versions/10.0.0#requirements) |

Still stuck? [Open an issue](https://github.com/Anurag-Dubey12/echo_network_inspector/issues) with your Flutter version and setup code.

## Install only what you need

`echo_network_inspector` includes everything except native, gRPC, MQTT, Firestore, BLoC, and Riverpod capture. To keep an app smaller, install the core and the parts you use instead:

| Package | Use it for |
| --- | --- |
| [echo_inspector_core](https://pub.dev/packages/echo_inspector_core) | Capture, masking, mocks, and history without screens |
| [echo_inspector_ui](https://pub.dev/packages/echo_inspector_ui) | `EchoInspector`, the floating circle, and all screens |
| [echo_inspector_dio](https://pub.dev/packages/echo_inspector_dio) | Dio |
| [echo_inspector_http](https://pub.dev/packages/echo_inspector_http) | `package:http` |
| [echo_inspector_websocket](https://pub.dev/packages/echo_inspector_websocket) | WebSocket channels |
| [echo_inspector_webview](https://pub.dev/packages/echo_inspector_webview) | Embedded WebViews |
| [echo_inspector_native](https://pub.dev/packages/echo_inspector_native) | Android OkHttp and iOS URLSession |
| [echo_inspector_grpc](https://pub.dev/packages/echo_inspector_grpc) | gRPC clients |
| [echo_inspector_mqtt](https://pub.dev/packages/echo_inspector_mqtt) | `mqtt_client` connections |
| [echo_inspector_firestore](https://pub.dev/packages/echo_inspector_firestore) | Cloud Firestore |
| [echo_inspector_bloc](https://pub.dev/packages/echo_inspector_bloc) | BLoC and Cubit logs |
| [echo_inspector_riverpod](https://pub.dev/packages/echo_inspector_riverpod) | Riverpod 3 logs |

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
