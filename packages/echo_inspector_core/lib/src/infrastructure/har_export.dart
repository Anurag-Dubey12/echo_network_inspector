import 'dart:convert';

import '../application/capture_sanitizer.dart';
import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';
import 'trace_limits.dart';

/// Exports HTTP exchanges as HAR 1.2. Socket, SSE message, and console events
/// remain available in the ECHO capture format.
///
/// For events supplied by another source, provide its additional redaction
/// keys in [sensitiveKeys]. Unknown timings and sizes use HAR's defaults.
String encodeEchoHar(
  Iterable<NetworkEvent> events, {
  Set<String> sensitiveKeys = const {},
}) {
  final sanitizer = CaptureSanitizer(
    maxPayloadBytes: 32768,
    capturePlainText: false,
    sensitiveKeys: sensitiveKeys,
  );
  final exchanges = <_HarExchange>[];
  final sessions = <int, _HarExchange>{};
  var count = 0;
  for (final event in events) {
    if (++count > maxEchoCaptureEvents) throw echoCaptureEventLimitError;
    if (!event.isHttpExchange) continue;
    if (event.phase == NetworkPhase.request) {
      final exchange = _HarExchange(request: event);
      exchanges.add(exchange);
      sessions[event.session] = exchange;
    } else {
      final exchange = sessions.putIfAbsent(event.session, () {
        final exchange = _HarExchange();
        exchanges.add(exchange);
        return exchange;
      });
      exchange.result = event;
      if (event.statusCode != null) exchange.response = event;
    }
  }

  final entries = [
    for (final exchange in exchanges)
      if (exchange.toJson(sanitizer) case final entry?) entry,
  ];
  if (entries.isEmpty) {
    throw const FormatException(
      'No HTTP exchanges with a valid URL to export.',
    );
  }
  final json = const JsonEncoder.withIndent('  ').convert({
    'log': {
      'version': '1.2',
      'creator': {'name': 'ECHO Inspector', 'version': '1.0'},
      'entries': entries,
    },
  });
  checkEchoCaptureSize(json);
  return json;
}

final class _HarExchange {
  _HarExchange({this.request});

  final NetworkEvent? request;
  NetworkEvent? response;
  NetworkEvent? result;

  Map<String, Object?>? toJson(CaptureSanitizer sanitizer) {
    final event = request ?? result!;
    final uri = Uri.tryParse(event.url ?? response?.url ?? result?.url ?? '');
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return null;
    }
    final url = sanitizer.url(uri);
    final safeUri = Uri.tryParse(url);
    if (safeUri == null || !safeUri.hasAuthority) return null;
    final method = event.label;
    if (!RegExp(r"^[A-Za-z0-9!#$%&'*+.^_`|~-]{1,32}$").hasMatch(method)) {
      return null;
    }

    final requestHeaders = _headers(request, uri, sanitizer);
    final responseHeaders = _headers(response, uri, sanitizer);
    final requestType = _header(requestHeaders, 'content-type') ?? '';
    final responseType = _header(responseHeaders, 'content-type') ?? '';
    final requestBody = _jsonBody(request, sanitizer);
    final responseBody = _jsonBody(response, sanitizer);
    final elapsed = result?.elapsed;
    final total = elapsed == null || elapsed.isNegative
        ? 0.0
        : elapsed.inMicroseconds / 1000;
    final headerTime = result?.headersElapsed;
    final wait = headerTime == null
        ? total
        : (headerTime.inMicroseconds / 1000).clamp(0.0, total);
    final start = request?.time ??
        (elapsed == null || elapsed.isNegative
            ? event.time
            : event.time.subtract(elapsed));
    final redirect = _header(responseHeaders, 'location');
    final responseSize = _size(response, responseHeaders);
    return {
      'startedDateTime': start.toUtc().toIso8601String(),
      'time': total,
      'request': {
        'method': method,
        'url': url,
        'httpVersion': '',
        'cookies': [],
        'headers': _pairs(requestHeaders),
        'queryString': [
          for (final entry in safeUri.queryParametersAll.entries)
            for (final value in entry.value)
              {'name': entry.key, 'value': value},
        ],
        'headersSize': -1,
        'bodySize': _size(request, requestHeaders),
        if (requestBody != null)
          'postData': {
            'mimeType': requestType.isEmpty ? 'application/json' : requestType,
            'text': requestBody,
          },
      },
      'response': {
        'status': response?.statusCode ?? 0,
        'statusText': '',
        'httpVersion': '',
        'cookies': [],
        'headers': _pairs(responseHeaders),
        'content': {
          'size': responseSize >= 0 ? responseSize : 0,
          'mimeType': responseType.isEmpty && responseBody != null
              ? 'application/json'
              : responseType,
          if (responseBody != null) 'text': responseBody,
        },
        'redirectURL': redirect == '[REDACTED]' ? '' : redirect ?? '',
        'headersSize': -1,
        'bodySize': responseSize,
      },
      'cache': {},
      'timings': {'send': 0, 'wait': wait, 'receive': total - wait},
    };
  }
}

Map<String, String> _headers(
  NetworkEvent? event,
  Uri base,
  CaptureSanitizer sanitizer,
) =>
    sanitizer.headers({
      for (final entry
          in event?.headers.entries ?? const <MapEntry<String, String>>[])
        if (const {
          'referer',
          'referrer',
          'location',
          'content-location',
        }.contains(entry.key.toLowerCase()))
          entry.key: _headerUrl(entry.value, base, sanitizer)
        else
          entry.key: entry.value,
    });

String _headerUrl(String value, Uri base, CaptureSanitizer sanitizer) {
  final uri = Uri.tryParse(value);
  if (uri == null || value == '[REDACTED]') return '[REDACTED]';
  final resolved = base.resolveUri(uri);
  return const {'http', 'https'}.contains(resolved.scheme)
      ? sanitizer.url(resolved)
      : '[REDACTED]';
}

String? _header(Map<String, String> values, String name) {
  for (final entry in values.entries) {
    if (entry.key.toLowerCase() == name) return entry.value;
  }
  return null;
}

List<Map<String, String>> _pairs(Map<String, String> values) => [
      for (final entry in values.entries)
        {'name': entry.key, 'value': entry.value},
    ];

int _size(NetworkEvent? event, Map<String, String> headers) {
  final size = event?.bodyBytes ??
      int.tryParse(_header(headers, 'content-length') ?? '');
  return size != null && size >= 0 ? size : -1;
}

String? _jsonBody(NetworkEvent? event, CaptureSanitizer sanitizer) {
  final body = event?.payload;
  if (body == null || event?.payloadIncomplete == true || body.length > 32768) {
    return null;
  }
  final value = body.trimLeft();
  if (!value.startsWith('{') && !value.startsWith('[')) return null;
  var incomplete = false;
  final preview = sanitizer.payload(
    value,
    'application/json',
    onIncomplete: () => incomplete = true,
  );
  return incomplete ? null : preview;
}
