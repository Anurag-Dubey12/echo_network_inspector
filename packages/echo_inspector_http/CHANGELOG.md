## 0.3.2

- Keep calls from appearing twice when automatic capture is on.

## 0.3.1

- Apply ECHO mock responses, connection errors, and delays.
- Hold calls at ECHO breakpoints and apply edits to the request or response.

## 0.3.0

- Depend on ECHO Core 0.3 for the default full-payload capture policy.

## 0.2.1

- Lower the declared SDK minimums to Dart 3.3 and Flutter 3.19.
- Support full payload capture for consumed response streams and capture cancellation with older compatible `package:http` versions.

## 0.2.0

- Support Dart 3.5 and Flutter 3.24.

## 0.1.0

- Keep request and response history together and ignore late results after their requests are removed.
- HTTP client wrapper with redacted previews, GraphQL recognition, and incremental SSE capture.
