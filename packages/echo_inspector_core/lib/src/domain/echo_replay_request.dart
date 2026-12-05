/// A reconstructed request built from ECHO's redacted capture.
final class EchoReplayRequest {
  EchoReplayRequest({
    required this.method,
    required this.uri,
    required Map<String, String> headers,
    this.jsonBody,
  }) : headers = Map.unmodifiable(headers);

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? jsonBody;

  bool get canHaveSideEffects => !safeMethods.contains(method);

  static const safeMethods = {'GET', 'HEAD', 'OPTIONS'};
}

/// Sends through transport and current authentication supplied by the app.
typedef EchoReplayHandler = Future<void> Function(EchoReplayRequest request);
