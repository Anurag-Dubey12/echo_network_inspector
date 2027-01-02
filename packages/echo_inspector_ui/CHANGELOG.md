## 0.3.3

- Add the **Problems** tab, bug reports, and a token viewer.
- Add a screen filter and `screen:` search.
- Add `EchoInspector(captureAllHttp: true)` and `screenName`.
- Import and share mocks, and send simulated WebSocket messages from **Simulate**.
- Share a capture as a Flutter test or a Postman collection.
- Add the **Login** tab, and report changed API responses and login refresh loops in **Problems**.
- Pin calls with a note, and filter them with `is:pinned`.
- Add pop-up `alerts`, `EchoRouteObserver`, tag colors, and `tag:` search.
- Add `EchoInspector(captureIsolates: true)`, `safeMode`, and `onFailure`.

## 0.3.2

- Create, edit, and switch mocks from a captured call or the Simulate screen.
- Choose network conditions, serve a saved capture, and manage breakpoints from Simulate.
- Review, edit, continue, or fail a paused call.
- Add an ECHO tab to Flutter DevTools.
- Show new failures and paused calls on the floating counter.
- Add light and system themes and an image preview.
- Show app logs with `EchoInspector(captureLogs: true)` and filter them with one tap.
- Search headers and bodies, exclude matches with `-`, and filter traffic with one tap.
- Copy a sanitized cURL command or body from call details.
- Prepare large shared reports and files without blocking the app.
- Reuse parsed rows and search results during live traffic.

## 0.3.1

- Replace payload page controls with lazy continuous scrolling across headers and the body.

## 0.3.0

- Depend on ECHO Core 0.3 for the default full-payload capture policy.

## 0.2.6

- Lower the declared SDK minimums to Dart 3.3 and Flutter 3.19.
- Mark `[WEB]` and `[SOCKET]` traffic and show the capture platform in call details. Add `platform:web` to search.
- Show formatted bodies with page controls for large payloads and center the floating counter along the trailing edge.

## 0.2.5

- Support the live sensitive-value toggle and copy a branded ECHO report from call details and payloads.

## 0.2.4

- Add EchoInspector with a navigator key that attaches and disposes the floating counter automatically.
- Support reusing an existing navigator key and hiding the counter until the first capture.

## 0.2.3

- Support Wasm builds with browser file sharing and download fallback.
- Read report metadata through the registered platform implementation.

## 0.2.2

- Compare live and reopened JSON flows, with counts for added, removed, failed, and slower requests.
- Show before-and-after status and duration, support swapping runs, and open matched requests in the detailed diff.

## 0.2.1

- Honor the core `showOverlayBubble` setting without disabling capture.
- Search by flow label with `flow:` and scope Traffic, Waterfall, and Statistics to a single run.
- Share a selected flow as an ECHO capture that can be reopened.

## 0.2.0

- Support Dart 3.5 and Flutter 3.24.
- Add repeated-traffic insights and opt-in replay from live call details.

## 0.1.0

- Show dropped traffic counts, support payload-independent socket name search, and share sanitized HAR files.
- Inspector screens, overlay, search, JSON payload viewer, comparison, waterfall, statistics, and sharing.
