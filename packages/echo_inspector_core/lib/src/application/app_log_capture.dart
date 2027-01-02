import 'package:flutter/foundation.dart';

import '../domain/enums/echo_log_level.dart';

/// Mirrors debugPrint and uncaught errors to [log] while preserving existing handlers.
///
/// Returns a callback that stops the capture.
VoidCallback startAppLogCapture(
  void Function(
    String message, {
    required EchoLogLevel level,
    String? tag,
    StackTrace? stackTrace,
  }) log,
) {
  var active = true;
  // Flutter prints each error through debugPrint. Record it once, as an error.
  var reporting = false;

  final previousPrint = debugPrint;
  void print(String? message, {int? wrapWidth}) {
    previousPrint(message, wrapWidth: wrapWidth);
    if (active && !reporting && message != null) {
      log(message, level: EchoLogLevel.debug, tag: 'debugPrint');
    }
  }

  final previousError = FlutterError.onError;
  void onError(FlutterErrorDetails details) {
    if (active && !details.silent) {
      log(
        details.exceptionAsString(),
        level: EchoLogLevel.error,
        tag: details.library ?? 'Flutter',
        stackTrace: details.stack,
      );
    }
    final wasReporting = reporting;
    reporting = true;
    try {
      previousError?.call(details);
    } finally {
      reporting = wasReporting;
    }
  }

  final dispatcher = PlatformDispatcher.instance;
  final previousUncaught = dispatcher.onError;
  bool onUncaught(Object error, StackTrace stack) {
    if (active) {
      log(
        '$error',
        level: EchoLogLevel.error,
        tag: 'Uncaught',
        stackTrace: stack,
      );
    }
    // Returning false keeps the platform's own error output.
    return previousUncaught?.call(error, stack) ?? false;
  }

  debugPrint = print;
  FlutterError.onError = onError;
  dispatcher.onError = onUncaught;

  return () {
    if (!active) return;
    active = false;
    // A handler installed later may call this one, so leave its chain intact.
    if (debugPrint == print) debugPrint = previousPrint;
    if (FlutterError.onError == onError) FlutterError.onError = previousError;
    if (dispatcher.onError == onUncaught) dispatcher.onError = previousUncaught;
  };
}
