import 'dart:convert';
import 'dart:typed_data';

import 'package:echo_inspector_core/adapter_support.dart' show runOnEvents;
import 'package:echo_inspector_core/echo_inspector_core.dart';

import '../../infrastructure/bug_report_capture.dart';
import 'activity_query.dart' show statusLabel;
import 'inspection_entry.dart';
import 'network_problem.dart';

const _maxBody = 20000;

/// Builds one HTML file that opens in any browser and back in ECHO.
///
/// Calls and logs come from the redacted capture. The notes and the screenshot
/// are included as they are.
Future<String> buildBugReport(
  List<NetworkEvent> events, {
  required String notes,
  required Map<String, String> details,
  Uint8List? screenshot,
}) =>
    runOnEvents(_builder(notes, details, screenshot), events);

/// Binds plain values only, so the work can move to another isolate.
String Function(List<NetworkEvent>) _builder(
  String notes,
  Map<String, String> details,
  Uint8List? screenshot,
) =>
    (events) => _write(events, notes, details, screenshot);

String _write(
  List<NetworkEvent> events,
  String notes,
  Map<String, String> details,
  Uint8List? screenshot,
) {
  final entries = buildInspectionEntries(events);
  final problems = findNetworkProblems(entries);
  final html = StringBuffer('''
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>ECHO bug report</title>
<style>
:root{color-scheme:light dark}
body{font:15px/1.5 system-ui,sans-serif;max-width:960px;margin:auto;padding:24px}
h2{margin-top:32px}table{border-collapse:collapse}td{padding:4px 16px 4px 0;vertical-align:top}
details{border-bottom:1px solid #8884;padding:8px 0}summary{cursor:pointer;overflow-wrap:anywhere}
.failed{color:#d33}pre{overflow:auto;background:#8881;padding:12px;border-radius:8px;max-height:480px}
img{max-width:320px;border:1px solid #8884;border-radius:12px}
</style></head><body>
<h1>ECHO bug report</h1>
''');
  if (notes.isNotEmpty) {
    html.writeln('<h2>What happened</h2><p style="white-space:pre-wrap">'
        '${_escape(notes)}</p>');
  }
  html.writeln('<h2>Device</h2><table>');
  for (final MapEntry(:key, :value) in details.entries) {
    html.writeln('<tr><td>${_escape(key)}</td><td>${_escape(value)}</td></tr>');
  }
  html.writeln('</table>');
  if (screenshot != null) {
    html.writeln('<h2>Screen</h2><img alt="App screen" '
        'src="data:image/png;base64,${base64Encode(screenshot)}">');
  }
  if (problems.isNotEmpty) {
    html.writeln('<h2>Possible problems</h2><ul>');
    for (final problem in problems) {
      html.writeln(
          '<li>${_escape('${problem.kind.title} · ${problem.summary}')}'
          '<br><code>${_escape(problem.endpoint)}</code></li>');
    }
    html.writeln('</ul>');
  }
  final pinned = entries.where((entry) => entry.pinned).toList();
  if (pinned.isNotEmpty) {
    html.writeln('<h2>Pinned</h2>');
    for (final entry in pinned) {
      _writeEntry(html, entry);
    }
  }
  html.writeln('<h2>Calls and logs, newest first</h2>');
  for (final entry in entries.reversed) {
    _writeEntry(html, entry);
  }
  html
    ..writeln(embedCapture(events))
    ..writeln('</body></html>');
  return html.toString();
}

void _writeEntry(StringBuffer html, InspectionEntry entry) {
  final event = entry.event;
  final title = [
    eventTime(entry.start),
    if (entry.isLog) event.label else '${event.label} ${entry.title}',
    if (!entry.isLog) statusLabel(entry),
    if (entry.duration case final time?) durationLabel(time),
    if (entry.screen case final screen?) 'on $screen',
  ].join(' · ');
  html.writeln('<details><summary${entry.failed ? ' class="failed"' : ''}>'
      '${_escape(title)}</summary>');
  if (entry.note case final note? when note.isNotEmpty) {
    html.writeln('<p style="white-space:pre-wrap"><b>${_escape(note)}</b></p>');
  }
  if (event.url ?? entry.sent?.url case final url?) {
    html.writeln('<p><code>${_escape(url)}</code></p>');
  }
  if (event.details case final text?) html.writeln('<p>${_escape(text)}</p>');
  if (entry.isHttp && entry.sent != null) {
    _writeBody(html, 'Request', entry.sent!);
  }
  if (!entry.pending) {
    _writeBody(html, entry.isHttp ? 'Response' : 'Message', event);
  }
  html.writeln('</details>');
}

void _writeBody(StringBuffer html, String title, NetworkEvent event) {
  final headers =
      event.headers.entries.map((header) => '${header.key}: ${header.value}');
  final body = event.payload ?? '';
  if (headers.isEmpty && body.isEmpty) return;
  final shown = body.length <= _maxBody
      ? body
      : '${body.substring(0, _maxBody)}\n… Open this report in ECHO for the rest.';
  html.writeln('<h4>$title</h4><pre>'
      '${_escape([...headers, if (shown.isNotEmpty) '\n$shown'].join('\n'))}'
      '</pre>');
}

String _escape(String text) => const HtmlEscape().convert(text);
