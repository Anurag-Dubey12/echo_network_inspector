import 'dart:convert';

import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/network_event.dart';

/// Formats the sanitized capture as a text report, grouped by session.
String formatEchoCaptureReport(
  Iterable<NetworkEvent> events, {
  String? appName,
  String? packageName,
  String? version,
  String? buildNumber,
  DateTime? generatedAt,
}) {
  final sessions = <int, List<NetworkEvent>>{};
  for (final event in events) {
    sessions.putIfAbsent(event.session, () => []).add(event);
  }

  final report = StringBuffer('ECHO Inspector\n');
  if (appName?.isNotEmpty == true) report.writeln('App name: $appName');
  if (packageName?.isNotEmpty == true) report.writeln('Package: $packageName');
  if (version?.isNotEmpty == true) report.writeln('App version: $version');
  if (buildNumber?.isNotEmpty == true) {
    report.writeln('Build number: $buildNumber');
  }
  report.writeln(
    'Generated: ${(generatedAt ?? DateTime.now()).toIso8601String()}',
  );

  for (final MapEntry(key: session, value: entries) in sessions.entries) {
    final request = entries
        .where(
          (event) =>
              event.isHttpExchange && event.phase == NetworkPhase.request,
        )
        .firstOrNull;
    final response = entries.reversed
        .where(
          (event) =>
              event.isHttpExchange && event.phase != NetworkPhase.request,
        )
        .firstOrNull;
    final main = request ?? response ?? entries.first;
    final uri = Uri.tryParse(main.url ?? '');
    report
      ..writeln()
      ..writeln('========================================')
      ..writeln('Session: $session')
      ..writeln('========================================');
    _section(report, 'General');
    if (uri?.host.isNotEmpty == true) {
      report.writeln('Server: ${uri!.authority}');
    }
    if (request != null || response != null) {
      report
        ..writeln('Method: ${main.label}')
        ..writeln(
          'Endpoint: ${uri == null || uri.path.isEmpty ? '/' : uri.path}',
        )
        ..writeln('Completed: ${response != null}');
      if (uri?.scheme == 'http' || uri?.scheme == 'https') {
        report.writeln('Secured connection: ${uri!.scheme == 'https'}');
      }
    }
    if (main.url case final url?) report.writeln('URL: $url');
    if (main.client case final client?) report.writeln('Client: $client');
    if (main.isolate case final name?) report.writeln('Isolate: $name');
    if (main.note case final note? when note.isNotEmpty) {
      report.writeln('Note: $note');
    }
    if (main.mocked || response?.mocked == true) {
      report.writeln('Mocked by ECHO: true');
    }
    report.writeln('Protocol: ${main.protocol.displayName}');
    if (response?.elapsed case final elapsed?) {
      report.writeln('Duration: ${elapsed.inMilliseconds} ms');
    }
    if (response?.headersElapsed case final elapsed?) {
      report.writeln('Time to headers: ${elapsed.inMilliseconds} ms');
    }
    if (response?.streamElapsed case final elapsed?) {
      report.writeln('Stream lifetime: ${elapsed.inMilliseconds} ms');
    }
    if (request != null) _writeEvent(report, 'Request', request);
    if (response != null) {
      _writeEvent(
          report,
          switch (response.phase) {
            NetworkPhase.cancelled => 'Cancelled',
            NetworkPhase.error when (response.statusCode ?? 0) < 400 => 'Error',
            _ => 'Response',
          },
          response);
    }
    for (final event in entries) {
      if (identical(event, request) || identical(event, response)) continue;
      _writeEvent(report, '${event.label} (${event.phase.name})', event);
    }
    if (request != null) {
      _section(report, 'cURL (sanitized capture)');
      final curl = buildEchoCurl(request);
      report.writeln(curl?.command ?? 'Unavailable for this capture.');
      if (curl?.bodyOmitted == true) {
        report.writeln(
          'Body omitted from cURL because a complete JSON preview was unavailable.',
        );
      }
    }
  }
  return report.toString();
}

void _section(StringBuffer report, String title) => report
  ..writeln('----------------------------------------')
  ..writeln(title)
  ..writeln('----------------------------------------');

void _writeEvent(StringBuffer report, String title, NetworkEvent event) {
  _section(report, title);
  report.writeln('Time: ${event.time.toIso8601String()}');
  if (event.statusCode case final status?) report.writeln('Status: $status');
  if (event.graphQlOutcome case final outcome?) {
    report.writeln('GraphQL outcome: ${outcome.name}');
  }
  if (_header(event, 'content-type') case final type?) {
    report.writeln('Content type: $type');
  }
  final declared = int.tryParse(_header(event, 'content-length') ?? '');
  if (event.bodyBytes case final bytes? when bytes >= 0) {
    report.writeln('Body size: $bytes B');
  } else if (declared != null && declared >= 0) {
    report.writeln('Body size: $declared B (declared)');
  }
  if (event.details case final details?) report.writeln('Details: $details');
  if (event.headers.isNotEmpty) {
    report.writeln(
      'Headers: ${const JsonEncoder.withIndent('  ').convert(event.headers)}',
    );
  }
  if (event.payload case final body?) {
    report.writeln('Body: ${_prettyBody(body)}');
  }
}

String _prettyBody(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map || decoded is List) {
      return const JsonEncoder.withIndent('  ').convert(decoded);
    }
  } on FormatException {
    // Text and omitted previews are already in their readable form.
  }
  return body;
}

String? _header(NetworkEvent event, String name) => event.headers.entries
    .where((header) => header.key.toLowerCase() == name)
    .firstOrNull
    ?.value;

/// Builds a shell-ready command from a captured HTTP request.
///
/// Sensitive values stay redacted. Returns null when the URL is unavailable.
/// The command leaves out a body that was not fully captured as JSON.
({String command, bool bodyOmitted})? buildEchoCurl(NetworkEvent request) {
  final url = request.url;
  final uri = Uri.tryParse(url ?? '');
  if (url == null ||
      url.endsWith('…') ||
      uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  final args = ['curl', '-X', _shellQuote(request.label)];
  for (final header in request.headers.entries) {
    // cURL computes framing from the sanitized body it actually sends.
    if (const {
      'content-length',
      'transfer-encoding',
      'host',
      'connection',
    }.contains(header.key.toLowerCase())) {
      continue;
    }
    args.addAll(['-H', _shellQuote('${header.key}: ${header.value}')]);
  }
  var omittedBody = request.payloadIncomplete == true ||
      (request.bodyBytes ??
              int.tryParse(_header(request, 'content-length') ?? '') ??
              0) >
          0;
  if (request.payload case final body?) {
    omittedBody = true;
    final mediaType = _header(
      request,
      'content-type',
    )?.split(';').first.toLowerCase();
    if (request.payloadIncomplete != true &&
        request.protocol != NetworkProtocol.graphQl &&
        (mediaType?.endsWith('/json') == true ||
            mediaType?.endsWith('+json') == true)) {
      try {
        final json = jsonDecode(body);
        if (request.payloadIncomplete == false ||
            !_legacyPreviewIncomplete(json)) {
          args.addAll(['--data-binary', _shellQuote(jsonEncode(json))]);
          omittedBody = false;
        }
      } on FormatException {
        // An omitted or truncated preview cannot be used as a request body.
      }
    }
  }
  args.add(_shellQuote(url));
  return (command: args.join(' '), bodyOmitted: omittedBody);
}

// Older exports predate the completeness flag. Treat legacy placeholders
// conservatively so incomplete JSON does not become request data.
bool _legacyPreviewIncomplete(Object? value, [int depth = 0]) {
  if (depth > 12) return true;
  return switch (value) {
    '[Truncated]' || '[Value omitted]' => true,
    Map() => value.values.any(
        (item) => _legacyPreviewIncomplete(item, depth + 1),
      ),
    List() => value.any((item) => _legacyPreviewIncomplete(item, depth + 1)),
    _ => false,
  };
}

String _shellQuote(String value) => "'${value.replaceAll("'", "'\"'\"'")}'";
