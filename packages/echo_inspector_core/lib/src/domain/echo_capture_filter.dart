import 'endpoint_pattern.dart';
import 'enums/echo_log_level.dart';

/// Decides whether to leave out a log. Return true to ignore it.
typedef EchoLogFilter = bool Function(
  EchoLogLevel level,
  String message,
  String? tag,
);

/// Leaves noisy calls and logs out of the capture.
///
/// An ignored call still runs, and mocks still apply to it. ECHO does not list
/// it, count it, or report it as a failure.
final class EchoCaptureFilter {
  /// [ignoreUrls] uses the patterns of an `EchoMock`, such as `/health`,
  /// `*/analytics/*`, or `cdn.example.com`.
  EchoCaptureFilter({
    Iterable<String> ignoreUrls = const [],
    this.ignoreLog,
  }) : _endpoints = [
          for (final url in ignoreUrls) EndpointPattern(url, null),
        ];

  final List<EndpointPattern> _endpoints;
  final EchoLogFilter? ignoreLog;

  bool ignoresCall(Uri? uri) =>
      uri != null && _endpoints.any((endpoint) => endpoint.matches('', uri));

  bool ignoresLog(EchoLogLevel level, String message, String? tag) =>
      ignoreLog?.call(level, message, tag) ?? false;
}
