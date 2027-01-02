## 0.8.0

- Record Dart HTTP calls from clients you did not connect, including `Image.network`, with `EchoInspector(captureAllHttp: true)`.
- Review failing, slow, large, duplicate, and N+1 calls with advice in the new **Problems** tab. It replaces **Repeated traffic** in Statistics.
- Show the screen that made each call and filter by it. Set `inspector.screenName` for nested routers and tabs.
- Share a bug report: one HTML file with notes, a screenshot, calls, logs, and device details that ECHO can open again.
- Keep mocks after a restart with `inspector.mocks.attachStore`, and share or import them as a file.
- Turn a capture or flow into a Flutter test.
- Decode JWTs and check their expiry in call details. Tokens stay masked in shared data.
- Send simulated WebSocket messages to the app.
- Record any SDK call with `inspector.track`.
- See much more of a WebView page: plain console text, JavaScript errors with stacks, failed files, event streams, beacons, forms, and page load time.
- Use mocks, network presets, saved captures, and breakpoints on every call that automatic capture sees.
- Get an alert in **Problems** when a response field disappears, changes type, or becomes null.
- Follow expired logins in the new **Login** tab, and find token refresh loops in **Problems**.
- Fail a test when a screen makes too many, slow, or broken calls with `inspector.startNetworkCheck`.
- Report failed calls from a live app with `safeMode` and `onFailure`. Headers, bodies, queries, and IDs are never stored.
- Share calls as a Postman collection.
- Pin calls and add notes. Pinned calls stay after **Clear traffic**.
- Show calls from background isolates with `EchoInspector(captureIsolates: true)` and `echoForIsolate`.
- Get a pop-up after a failed call, an error, or every call with `EchoInspector(alerts: EchoAlerts.failures)`.
- Log screens with `EchoRouteObserver`, and color logs by tag. Search them with `tag:`.
- Leave out noisy calls and logs with `EchoCaptureFilter`.
- Send app logs to a crash reporter with `onLog`, and print calls and logs to the console with `printToConsole`.
- Add separate `echo_inspector_grpc`, `echo_inspector_mqtt`, `echo_inspector_firestore`, `echo_inspector_bloc`, and `echo_inspector_riverpod` packages.

## 0.7.0

- Mock Dio and package:http calls with a response, a connection error, or extra delay. Open a captured call and choose **Mock this call**, or add an `EchoMock` in code.
- Use a saved capture as a server, so the app runs on its responses without a backend.
- Simulate offline, slow, and unstable networks with one tap.
- Pause matching calls to edit or fail the request or response.
- View traffic on the desktop in the new Flutter DevTools tab.
- Turn the floating counter red after a failure and show when a call is paused.
- Choose a light, dark, or system theme, and preview images and formatted XML.
- Show app logs and uncaught errors beside traffic with `inspector.log` or `EchoInspector(captureLogs: true)`.
- Search captured headers and bodies. Add `body:`, `header:`, `duration:`, and `is:mocked` filters, and exclude matches with `-`.
- Filter errors, pending and slow calls, GraphQL, sockets, WebViews, and mocks with one tap.
- Copy a sanitized cURL command or response body from call details.
- Keep retained bodies within about 64 MiB by default. Set `maxRetainedBytes` to change the budget or `0` to remove it.
- Capture large JSON bodies about four times faster, and save history and exports without freezing the app.
- Import `history_io.dart` from this package to keep history in a file.
- Rewrite the guide around common tasks, with troubleshooting and a one-package setup.
- Reuse parsed rows and search results during live traffic.

## 0.6.1

- Show headers and large payloads in one continuous scroll with lazy rendering.

## 0.6.0

- Capture supported payloads without a per-body byte limit by default. Set a positive `maxPayloadBytes` to cap body retention.

## 0.5.0

- Declare Flutter 3.19 and Dart 3.3 as the minimum SDKs across the package family.
- Label web calls and socket events in Traffic. Filter browser captures with `platform:web` and preserve the platform when sharing or reopening JSON.
- Allow full supported live payload capture with `maxPayloadBytes: 0` and browse large bodies by page.
- Center the floating counter along the trailing edge and show request and response bodies in a single formatted view.
- Add a Fake Store API example with WebView account flows and on-demand socket chat, plus a GoRouter example that captures a 401 before logout.

## 0.4.3

- Add a single sensitive-value display setting and branded copy reports.

## 0.4.2

- Use one EchoInspector instance for capture and the floating counter.
- Attach the counter through the app navigator key and update the Dio quick start and example.

## 0.4.1

- Enable WebAssembly compatibility for capture sharing and report metadata.
- On the web, share files through the browser when available or download them.

## 0.4.0

- Compare two checkout flows, including runs reopened from an ECHO JSON export.
- Highlight added, removed, failed, and slower HTTP requests with before-and-after timings.
- Document the flow comparison workflow in the Dio checkout example.

## 0.3.0

- Configure the floating counter with `EchoNetworkInspector(showOverlayBubble: true)`.
- Search with `flow:`, inspect one run, and share its redacted capture for offline review.
- Add a runnable Dio checkout example with steps for sharing and reopening one run.

## 0.2.4

- Host README thumbnails and full-size screenshots at stable ECHO website URLs.

## 0.2.3

- Use the screenshot assets generated for this release in the README.

## 0.2.2

- Use smaller README thumbnails that link to full-size screenshots.

## 0.2.1

- Display all ten inspector screenshots inline in the pub.dev README.

## 0.2.0

- Support Dart 3.5 and Flutter 3.24 through independent package manifests and compatible dependencies.
- Add repeated-request and possible N+1 insights, opt-in replay and persistent history, and an optional native capture adapter.

## 0.1.0

- Keep HTTP requests and responses together as history fills, preserve pending calls during socket bursts, and show dropped traffic counts.
- Search Flutter and WebView socket event names with payload capture disabled.
- Share sanitized HTTP and GraphQL exchanges as HAR 1.2.
- Split capture, the Flutter viewer, and transport adapters into independently installable packages.
- Inspect grouped HTTP exchanges, filter traffic, browse formatted or tree JSON, compare entries, and review waterfalls and statistics.
- Capture Dio, package:http, WebSocket, and instrumented WebView traffic. Recognize GraphQL over HTTP and capture SSE incrementally.
- Correlate events across integrations with action traces and record protocol events through callbacks.
- Share redacted reports and JSON captures, open JSON captures offline, and query the timeline through the debug VM Service.
- Show named WebSocket events with their direction and search them by event name. Count retained traffic in the floating launcher.
- Capture bounded WebView console arguments, including structured objects, with capture-time redaction.
- Include live and fixture-backed scenarios for HTTP, GraphQL, WebSocket, and a mock authenticated storefront in a WebView.

## 0.0.1

- Previewed the shared timeline, bounded capture, redaction, and local sample.
