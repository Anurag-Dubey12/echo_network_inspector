import '../domain/endpoint_pattern.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/network_event.dart';
import 'http_exchange.dart';
import 'inspector.dart';

/// Starts a check in a test, and verifies the calls made after it.
extension EchoNetworkChecks on EchoNetworkInspector {
  /// ```dart
  /// final check = inspector.startNetworkCheck();
  /// await tester.tap(find.text('Checkout'));
  /// await tester.pumpAndSettle();
  /// check.verify(maxCalls: 5, maxDuration: const Duration(seconds: 1));
  /// ```
  EchoNetworkCheck startNetworkCheck() => EchoNetworkCheck._(this);
}

/// The HTTP calls made since the check started, compared with a budget.
final class EchoNetworkCheck {
  EchoNetworkCheck._(this._inspector)
      : _start = _inspector.newSession(),
        _dropped = _inspector.droppedEntries {
    if (!_inspector.isCapturing) {
      throw StateError(
        'ECHO is not capturing, so there is nothing to check. Create the '
        'inspector with enabled: true.',
      );
    }
  }

  final EchoNetworkInspector _inspector;
  final int _start;
  final int _dropped;

  /// Fails with every broken limit and the calls behind it.
  ///
  /// Failed and unfinished calls break the check unless they are allowed. Use
  /// [url], [method], and [screen] to check only some calls. [url] takes the
  /// same patterns as a mock, such as `/orders/*`. Streams that stay open are
  /// not timed.
  void verify({
    int? maxCalls,
    int? minCalls,
    Duration? maxDuration,
    int? maxResponseBytes,
    bool allowFailures = false,
    bool allowUnfinished = false,
    String url = '*',
    String? method,
    String? screen,
  }) {
    final pattern = EndpointPattern(url, method);
    final calls = [
      for (final call in pairHttpExchanges(
        _inspector.events.where((event) => event.session > _start),
      ))
        if (pattern.matches(
                call.event.label, Uri.tryParse(call.url ?? '') ?? Uri()) &&
            (screen == null || call.event.screen == screen))
          call,
    ];
    final problems = <String>[];
    void check(String problem, Iterable<HttpExchange> broken) {
      if (broken.isEmpty) return;
      problems.add([problem, ...broken.map(_describe)].join('\n    '));
    }

    final lost = _inspector.droppedEntries - _dropped;
    final earlierRemain =
        _inspector.events.any((event) => event.session < _start);
    if (lost > 0 && !earlierRemain) {
      problems.add('ECHO dropped $lost older calls. Raise maxEvents or '
          'maxRetainedBytes to check all of them.');
    }
    if (maxCalls != null && calls.length > maxCalls) {
      check('Made ${calls.length} calls, but at most $maxCalls are allowed:',
          calls);
    }
    if (minCalls != null && calls.length < minCalls) {
      problems.add('Made ${calls.length} calls, but at least $minCalls are '
          'expected.');
    }
    if (!allowFailures) {
      check('Failed calls:',
          calls.where((call) => call.result?.isFailure ?? false));
    }
    if (!allowUnfinished) {
      check('Still running:', calls.where((call) => call.result == null));
    }
    if (maxDuration != null) {
      check(
        'Slower than ${maxDuration.inMilliseconds} ms:',
        calls.where((call) =>
            call.result?.protocol != NetworkProtocol.serverSentEvents &&
            (call.result?.elapsed ?? Duration.zero) > maxDuration),
      );
    }
    if (maxResponseBytes != null) {
      check('Responses larger than $maxResponseBytes bytes:',
          calls.where((call) => _size(call.result) > maxResponseBytes));
    }
    if (problems.isNotEmpty) throw EchoNetworkCheckError(problems);
  }

  // Dio hands over decoded JSON without its size, so use the text length then.
  static int _size(NetworkEvent? event) =>
      event?.bodyBytes ?? event?.payload?.length ?? 0;

  static String _describe(HttpExchange call) {
    final result = call.result;
    return [
      '${call.event.label} ${call.url}',
      if (result?.statusCode case final status?) '$status',
      if (result?.phase == NetworkPhase.error) result?.details ?? 'error',
      if (result?.elapsed case final time?) '${time.inMilliseconds} ms',
    ].join(' · ');
  }
}

/// Explains which network limits a test broke.
final class EchoNetworkCheckError extends Error {
  EchoNetworkCheckError(this.problems);

  final List<String> problems;

  @override
  String toString() => 'ECHO network check failed:\n  ${problems.join('\n  ')}';
}
