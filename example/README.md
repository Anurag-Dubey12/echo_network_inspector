# ECHO Store example

Run live requests through the same adapters used by the package. The example uses one `EchoInspector` for capture and supplies its `navigatorKey` to attach the floating counter. The sample follows the device theme and needs an internet connection for the public endpoints.

The source example targets Flutter 3.19 and Dart 3.3 or newer.

## Run the live sample

In a Git checkout, run `dart tool/bootstrap.dart` from the repository root to link local packages. When using the published archive, the example resolves its dependencies from pub.dev. Run `flutter pub get` from `example/` before launching the app.

Open the package root in VS Code and launch **Echo sample · selected device** on Android, or select **Echo sample · Chrome**. From this directory you can also use:

```powershell
flutter run -d chrome
```

The app starts on the Fake Store API product catalog. Open a product for an inspected detail request. Use **Socket** in the app bar for support chat and on-demand sample events, or **WebView** on Android, iOS, and macOS for the bundled account page. Its login, bearer requests, refresh, HttpOnly cookie check, expired-token response, console logs, and WebSocket messages use synthetic account data. Open **Network checks** from the overflow menu to run the individual adapter demos. The store uses the default full capture for supported payloads.

In Chrome, search `platform:web` to find browser captures. The Web label travels with shared capture JSON. With `DEMO_SERVER` set, the catalog and socket use that local server for reproducible tests. The standalone account page can also be opened at the fixture URL in a browser. Embedded WebView capture runs through the native app.

| Check | What it sends |
| --- | --- |
| package:http GET, POST, PUT, PATCH, DELETE | Reads, creates, replaces, updates, and deletes simulated JSONPlaceholder posts. |
| package:http HEAD and OPTIONS | Inspects response headers through HTTPBingo and OPTIONS through JSONPlaceholder. Fixture mode serves both locally. Public-mode Chrome omits the explicit OPTIONS request. |
| package:http GET 404 | Requests a missing post through the plain HTTP client. |
| Dio POST and PATCH | Creates and updates simulated JSONPlaceholder posts. |
| Dio 404 | Requests a missing JSONPlaceholder post. |
| GraphQL query | Reads a post through GraphQLZero. |
| SpaceX launches | Requests the name of one past launch through the SpaceX public graph in live mode. |
| Live socket | Connects when you open the Socket screen and sends events when you use its controls. The local fixture replies with `server.<event name>`. |
| Embedded WebView | On Android, runs mock authentication, fetch, XHR, GraphQL, and a WebSocket echo from a bundled page served on device loopback. |

The **Live socket** section shows the connection status and latest sent and received names. Open **Socket** to connect. Tap **Send sample event** or send a chat message to generate traffic. In ECHO, search `source:websocket event:order.updated` or `source:websocket phase:received`. Socket names appear for top-level JSON string fields named `event`, `type`, or `action` in the stored payload.

Tap **Run all**, use **Run HTTP** for the plain HTTP checks, or expand **HTTP requests** to run one at a time. Drag the floating **ECHO** counter to move it, or tap it to open the inspector. The counter stays available across screens and shows the total number of retained Traffic entries, including socket messages and WebView activity. Tapping it from a call detail returns to the activity list.

Search from the top of the inspector using a query such as `status:4xx` or `source:webview`. Switch between **Traffic**, **Problems**, **Login**, **Waterfall**, and **Statistics**. Product images appear too, because the sample turns on `captureAllHttp`. Request rows show the method, endpoint, host, response status, timing, and declared body sizes when available. Open a call to view its overview, headers, body, or error. Use **Share report** or **Share report file (.txt)** for a readable summary with headers, bodies, and sanitized cURL. The share menu also offers JSON.

In **Embedded WebView**, sign in with the prefilled demo account. **Load orders** uses bearer authorization, **Refresh session** sends a dummy refresh token and receives a new access token, **Try expired token** returns 401, and **Sign out** clears the fixture's HttpOnly session cookie. Search `source:webview` in ECHO and open the request. Use **Copy ECHO report** to check that the exported headers and body are redacted.

On the bundled WebView page, enter an event name such as `order.updated` and tap **Send event**, or tap **Send random events** to send three different names over one connection. The page lists **Sent** and **Received** names, including the server's `server.ready` event and a `server.<event name>` reply for each message. In ECHO, look for rows such as **Sent · order.updated** and **Received · server.order.updated**. Search `source:webview event:order.updated phase:received` to find replies. Open **Payload** to inspect the full captured message.

Tap **Run page checks** to try mock JSON sign-in, Bearer and Basic authorization, API keys, cookies, URL-encoded forms, query tokens, 401 and 404 responses, binary and event-stream responses, and structured console logs. Search for `source:webview` in Traffic to find them. HttpOnly cookies are verified on the fixture server. Chrome runs the Flutter-side checks.

## Try GoRouter and Dio 401 capture

Run the offline example from this directory after `flutter pub get`.

```sh
flutter run -d chrome -t lib/go_router_main.dart
```

Tap **Send expired-session request**. The demo Dio transport returns 401, and the auth interceptor redirects to **Session expired**. Tap the floating counter on that screen to inspect `GET /account` and its HTTP status and response body. **Try again** returns to the original screen.

The demo passes one existing root navigator key to both `GoRouter` and `EchoInspector`. The Dio client registers ECHO before the auth interceptor because the latter ends the error chain with `handler.reject(error)`.

## Try a Dio checkout flow

1. Tap **Run checkout** in the **Dio checkout** row. It reads a simulated cart and submits a simulated order through one Dio client. Each tap starts a distinct flow labeled **Checkout**.
2. Tap **Inspect checkout flow** to open that run, or open ECHO from its bubble and search `flow:checkout`. From a result’s **Overview**, tap **View this flow** to select just that run.
3. Tap **Share this flow → Share this flow (.json)** and save the file. The order body contains a dummy `token` you can check for redaction.
4. In ECHO, choose **Open capture** in the share menu and choose the saved JSON. The imported view shows just the selected checkout’s retained calls. Run checkout twice to confirm the file excludes the other run.

The public demo uses JSONPlaceholder. The local fixture uses `/orders` for both calls.

To compare runs, run checkout again and open **Inspect checkout flow**. Tap **Compare flows** and select the earlier run or open its saved JSON. You can also reopen the saved JSON from the share menu’s **Open capture** action and choose a live checkout run from its **Compare flows** button. Use **Swap flows** if you opened the newer run first.

## Check redaction

Run **Dio POST**, then open its request in the floating ECHO inspector. Tap **Copy ECHO report**. The report replaces the dummy `token` with `[REDACTED]`. Set `showSensitiveValues: false` to also hide it in live details.

## Run the local fixture instead

For repeatable traffic without public APIs, start the fixture from the **Echo fixture server** launch profile or run:

```powershell
dart run tool/demo_server.dart
```

Open `http://127.0.0.1:8765` in a browser to try the test page directly. To capture the page traffic in ECHO, open it from the sample's embedded WebView.

Then pass the fixture URL when launching the app. Fixture mode includes the two-event SSE check. **Live socket** uses the local fixture and keeps sending named Flutter socket messages while the app is running. Search `source:websocket` in ECHO to inspect them.

```powershell
flutter run -d chrome --dart-define=DEMO_SERVER=http://127.0.0.1:8765
```

Use `http://10.0.2.2:8765` for an Android emulator. For a USB-connected Android device, run `adb reverse tcp:8765 tcp:8765` and use `http://127.0.0.1:8765`.

[JSONPlaceholder](https://jsonplaceholder.typicode.com/) · [GraphQLZero](https://graphqlzero.almansi.me/) · [SpaceX Explorer](https://studio.apollographql.com/public/SpaceX-pxxbxen/variant/current/explorer) · [Postman Echo](https://learning.postman.com/docs/reference/developer-resources/echo-api)


## Free APIs for additional checks

| Service | Traffic to try |
| --- | --- |
| [JSONPlaceholder](https://jsonplaceholder.typicode.com/guide/) | HTTPS REST GET, POST, PUT, PATCH, and DELETE through package:http or Dio. Writes are simulated. |
| [HTTPBingo](https://httpbingo.org/) | HEAD, request echo, redirects, status codes, delays, compression, binary downloads, and streamed HTTP responses. |
| [GraphQLZero](https://graphqlzero.almansi.me/) | GraphQL queries and simulated mutations over HTTPS. |
| [Countries GraphQL](https://github.com/trevorblades/countries) | A public read-only GraphQL dataset for an additional query target. |
| [Postman WebSocket Echo](https://blog.postman.com/introducing-postman-websocket-echo-service/) | Public WSS echo used by Chrome when no local fixture URL is set. |
| Local fixture | Repeatable SSE, named socket replies, authentication and token redaction, and browser console scenarios. |
