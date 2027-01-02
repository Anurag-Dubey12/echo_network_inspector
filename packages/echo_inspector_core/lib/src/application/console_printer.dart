import 'package:flutter/foundation.dart';

import '../domain/enums/echo_log_level.dart';
import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';

/// Prints an app log or a finished call to the computer's console.
///
/// [start] is the request that [event] answers. Both are already redacted.
void printConsoleEvent(NetworkEvent event, {NetworkEvent? start}) {
  final text = consoleLine(event, start: start);
  if (text == null) return;
  // Xcode and browser consoles show color codes as plain characters.
  final colored = !kIsWeb &&
      defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.macOS;
  final color = switch (event) {
    _ when event.isFailure || event.label == EchoLogLevel.error.label => 31,
    _ when event.label == EchoLogLevel.warning.label => 33,
    _ when event.isAppLog => 36,
    _ => 32,
  };
  for (final line in text.split('\n')) {
    // Android cuts longer lines. This does not go through a captured
    // debugPrint, so ECHO never records its own output.
    debugPrintSynchronously(
      colored ? '\x1B[${color}m$line\x1B[0m' : line,
      wrapWidth: 800,
    );
  }
}

/// The text for [event], or null when it has nothing to report yet.
String? consoleLine(NetworkEvent event, {NetworkEvent? start}) {
  if (event.isAppLog) {
    return [
      '[ECHO]',
      event.label,
      if (event.details case final tag?) '($tag)',
      if (event.payload case final text?) text,
    ].join(' ');
  }
  if (!event.isHttpExchange || event.phase == NetworkPhase.request) return null;
  return [
    '[ECHO]',
    start?.label ?? event.label,
    event.url ?? start?.url ?? '',
    event.statusCode ?? event.phase.name,
    if (event.elapsed case final time?) '${time.inMilliseconds} ms',
  ].join(' ');
}
