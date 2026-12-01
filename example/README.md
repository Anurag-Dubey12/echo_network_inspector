# ECHO Inspector sample

Run live requests through the same adapters used by the package. The sample follows the device theme and needs an internet connection for the public endpoints.

## Run the live sample

Open the package root in VS Code and launch **Echo sample · selected device** on Android, or select **Echo sample · Chrome**. From this directory you can also use:

```powershell
flutter run -d chrome
```

| Check | What it sends |
| --- | --- |
| package:http GET, POST, PUT, PATCH, DELETE | Reads, creates, replaces, updates, and deletes simulated JSONPlaceholder posts. |
| package:http GET 404 | Requests a missing post through the plain HTTP client. |
| Dio POST and PATCH | Creates and updates simulated JSONPlaceholder posts. |
| Dio 404 | Requests a missing JSONPlaceholder post. |
| GraphQL query | Reads a post through GraphQLZero. |
| SpaceX launches | Requests the name of one past launch through the SpaceX public graph in live mode. |
| WebSocket echo | Sends a JSON message to Postman Echo and waits for it back. |
| Embedded WebView | On Android, runs mock authentication, fetch, XHR, GraphQL, and a WebSocket echo from a bundled page served on device loopback. |

Tap **Run all**, use **Run HTTP** for the six plain HTTP checks, or expand **HTTP requests** to run one at a time. Drag the floating **ECHO** counter to move it, or tap it to open the inspector. The counter stays available across screens and shows the total number of retained HTTP calls. Tapping it from a call detail returns to the activity list.

Search from the top of the inspector using a query such as `status:4xx` or `source:webview`. Switch between **Traffic**, **Waterfall**, and **Statistics**. Request rows show the method, endpoint, host, response status, timing, and declared body sizes when available. Open a call to view its overview, headers, body, or error. Use **Share report** or **Share report file (.txt)** for a readable summary with headers, bodies, and sanitized cURL. The share menu also offers JSON.

The bundled WebView page starts when you open it. Tap **Run page checks** to try mock JSON sign-in, Bearer and Basic authorization, API keys, cookies, URL-encoded forms, query tokens, 401 and 404 responses, binary and event-stream responses, and structured console logs. Search for `source:webview` in Traffic to find them. HttpOnly cookies are verified on the fixture server. Chrome runs the Flutter-side checks.

## Open Alice

Tap **Run all**, then **Open Alice** to open the official Alice inspector. Both inspectors observe the same `package:http` GET and Dio requests, including the GraphQL query, from a single run. Use the floating **ECHO** button to inspect WebSocket and WebView traffic or the fixture's SSE stream.

The example uses Alice 1.7.1 with Dart 3.12. The example's Alice storage masks `authorization`, `cookie`, `set-cookie`, and `x-api-key` headers and `password`, `token`, and `secret` fields in JSON bodies before storing them. The upstream Alice bubble requires Alice 2.0 and Dart 3.13. [Alice versions](https://pub.dev/packages/alice/versions)

To see redaction, run **Dio POST** and open its request body in Alice. The sample sends a dummy `token` that Alice displays as `[REDACTED]`.

Android builds of this example require Android SDK Platform 37 for Alice's permission plugin.

To try Alice's optional system notifications on Android, use **Echo sample · Alice notifications** in VS Code or run the command below. Grant notification permission when prompted.

```powershell
flutter run -d <device-id> --dart-define=ALICE_NOTIFICATIONS=true
```

## Run the local fixture instead

For repeatable traffic without public APIs, start the fixture from the **Echo fixture server** launch profile or run:

```powershell
dart run tool/demo_server.dart
```

Then pass the fixture URL when launching the app. Fixture mode includes the two-event SSE check.

```powershell
flutter run -d chrome --dart-define=DEMO_SERVER=http://127.0.0.1:8765
```

Use `http://10.0.2.2:8765` for an Android emulator. For a USB-connected Android device, run `adb reverse tcp:8765 tcp:8765` and use `http://127.0.0.1:8765`.

[JSONPlaceholder](https://jsonplaceholder.typicode.com/) · [GraphQLZero](https://graphqlzero.almansi.me/) · [SpaceX Explorer](https://studio.apollographql.com/public/SpaceX-pxxbxen/variant/current/explorer) · [Postman Echo](https://learning.postman.com/docs/reference/developer-resources/echo-api)
