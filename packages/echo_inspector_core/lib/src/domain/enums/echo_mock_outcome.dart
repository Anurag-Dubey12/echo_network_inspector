/// What happens when a call matches a mock.
enum EchoMockOutcome {
  /// Return the configured response.
  response,

  /// Fail before any response arrives.
  connectionError,

  /// Wait, then send the real request.
  latency,
}
