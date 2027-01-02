## 0.3.2

- Add `auto_capture.dart` to record dart:io HTTP calls that no adapter records.
- Add `EchoMocks.attachStore`, `import`, and the `encodeEchoMocks` and `decodeEchoMocks` codec.
- Add `encodeEchoFlowTest` to write a Flutter test from a capture.
- Add `inspector.track` for any SDK call, and `inspector.sockets` for simulated WebSocket messages.
- Store the current screen with each call, and add a Firestore protocol.
- Apply mocks, presets, capture servers, and breakpoints to calls recorded by automatic capture.
- Add `pin`, `unpin`, and `NetworkEvent.note`. `clear` keeps pinned entries.
- Add `safeMode` and `onFailure` for apps in real use.
- Add `startNetworkCheck` to verify network use in tests.
- Add `encodeEchoPostman`.
- Add `isolates.dart` with `shareEchoWithIsolates` and `echoForIsolate`.
- Add `EchoCaptureFilter`, `onLog`, and `printToConsole`.
- Move event building out of `EchoNetworkInspector` into its own class.

## 0.3.1

- Add `EchoMock` and `inspector.mocks` for the HTTP adapters, and mark mocked events in captures.
- Add `EchoCaptureServer`, `EchoNetworkPreset`, and GraphQL operation matching to `inspector.mocks`.
- Add `inspector.breakpoints` to hold calls for editing.
- Format XML bodies with redaction by element and attribute name, and keep image bodies for live preview only.
- Add an incremental VM Service sync for the DevTools tab.
- Add `log` and `captureAppLogs`, with a retention limit separate from traffic.
- Add `maxRetainedBytes`, which drops the oldest completed rows once retained bodies pass about 64 MiB.
- Format and redact JSON in one pass, and build unmasked previews only when a call is opened.
- Encode large history snapshots off the UI isolate, and save them less often when each save is slow.
- Add `buildEchoCurl` and `entryCount`, and share one events snapshot until traffic changes.

## 0.3.0

- Default to full supported payload capture. A positive `maxPayloadBytes` retains the configured cap.

## 0.2.3

- Lower the declared SDK minimums to Dart 3.3 and Flutter 3.19.
- Record the Web platform on browser events and preserve it in capture JSON and history.
- Allow `maxPayloadBytes: 0` for full supported live payloads while applying redaction.

## 0.2.2

- Add showSensitiveValues for live details while keeping captured events redacted.

## 0.2.1

- Add the `showOverlayBubble` setting for mounted ECHO overlays.

## 0.2.0

- Support Dart 3.5 and Flutter 3.24.
- Add opt-in replay, sanitized history persistence, and capture metadata for the native adapter.

## 0.1.0

- Retain HTTP exchanges as one history row and report evicted rows.
- Capture and serialize socket event names independently of their payload previews.
- Export sanitized HTTP and GraphQL exchanges as HAR 1.2.
- Bounded capture, redaction, action tracing, protocol recorders, and JSON and text diagnostics.
