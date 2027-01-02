## 0.3.1

- Show plain console text. It is masked when saved or shared.
- Capture more console methods, full error stacks, nested objects, and `%s` formatting.
- Record uncaught errors, rejected promises, files that fail to load, server-sent events, beacons, POST forms, page load time, and address changes.
- List calls that finished before the script ran, and files that loaded with `captureResources: true`.
- Add `recordLoadError` for pages that cannot open.

## 0.3.0

- Depend on ECHO Core 0.3 for the default full-payload capture policy.

## 0.2.1

- Lower the declared SDK minimums to Dart 3.3 and Flutter 3.19.
- Transfer large supported WebView payloads in chunks when full capture is enabled.

## 0.2.0

- Support Dart 3.5 and Flutter 3.24.

## 0.1.0

- Keep socket event names searchable when payload previews are disabled.
- JavaScript bridge for fetch and XHR metadata, WebSockets, and console messages from trusted pages.
