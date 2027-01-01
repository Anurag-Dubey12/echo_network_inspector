import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';

const _start = '<script type="application/json" id="echo-capture">';
const _end = '</script>';

/// Stores a capture inside an HTML bug report, so ECHO can open it again.
String embedCapture(List<NetworkEvent> events) {
  // Escaping "<" keeps captured text from closing the script element.
  final capture = encodeEchoTrace(events).replaceAll('<', r'\u003c');
  return '$_start$capture$_end';
}

/// Returns the capture stored in a bug report, or null for another file.
String? extractCapture(String html) {
  final start = html.indexOf(_start);
  if (start < 0) return null;
  final from = start + _start.length;
  final end = html.indexOf(_end, from);
  return end < 0 ? null : html.substring(from, end);
}
