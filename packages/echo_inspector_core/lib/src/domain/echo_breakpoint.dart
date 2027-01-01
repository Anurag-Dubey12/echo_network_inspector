import 'endpoint_pattern.dart';
import 'enums/echo_pause_stage.dart';

/// Holds matching Dart HTTP calls so they can be reviewed and edited.
final class EchoBreakpoint {
  EchoBreakpoint({
    required String url,
    String? method,
    this.onRequest = true,
    this.onResponse = false,
    this.enabled = true,
  }) : _endpoint = EndpointPattern(url, method) {
    if (!onRequest && !onResponse) {
      throw ArgumentError('Pause on the request, the response, or both.');
    }
  }

  final EndpointPattern _endpoint;

  /// The endpoint to match, with the same rules as a mock URL.
  String get url => _endpoint.url;

  /// The HTTP method to match, or null for every method.
  String? get method => _endpoint.method;
  final bool onRequest;
  final bool onResponse;
  final bool enabled;

  bool matches(EchoPauseStage stage, String method, Uri uri) =>
      enabled &&
      (stage == EchoPauseStage.request ? onRequest : onResponse) &&
      _endpoint.matches(method, uri);

  EchoBreakpoint withEnabled(bool enabled) => EchoBreakpoint(
        url: url,
        method: method,
        onRequest: onRequest,
        onResponse: onResponse,
        enabled: enabled,
      );
}
