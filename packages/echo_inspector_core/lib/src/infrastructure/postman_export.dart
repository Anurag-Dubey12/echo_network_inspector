import 'dart:convert';

import '../application/capture_sanitizer.dart';
import '../application/http_exchange.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/network_event.dart';
import 'trace_limits.dart';

/// Exports HTTP calls as a Postman Collection 2.1, grouped by server.
///
/// Masked headers and query values become collection variables to fill in.
/// Repeated calls with the same address and body are written once. Throws
/// [FormatException] when there is no HTTP call to export.
String encodeEchoPostman(List<NetworkEvent> events) {
  final folders = <String, List<Map<String, Object?>>>{};
  final variables = <String>{};
  final seen = <(String, String, String?)>{};
  for (final call in pairHttpExchanges(events)) {
    final url = call.url;
    final uri = Uri.tryParse(url ?? '');
    if (url == null ||
        uri == null ||
        uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        !seen.add((call.event.label, url, call.request?.payload))) {
      continue;
    }
    folders
        .putIfAbsent(uri.authority, () => [])
        .add(_item(call, uri, variables));
  }
  if (folders.isEmpty) {
    throw const FormatException('No HTTP calls with a valid URL to export.');
  }
  final json = const JsonEncoder.withIndent('  ').convert({
    'info': {
      'name': 'ECHO capture',
      'schema':
          'https://schema.getpostman.com/json/collection/v2.1.0/collection.json',
    },
    'item': folders.length == 1
        ? folders.values.single
        : [
            for (final MapEntry(key: host, value: items) in folders.entries)
              {'name': host, 'item': items},
          ],
    'variable': [
      for (final name in variables) {'key': name, 'value': ''},
    ],
  });
  checkEchoCaptureSize(json);
  return json;
}

Map<String, Object?> _item(HttpExchange call, Uri uri, Set<String> variables) {
  final request = {
    'method': call.event.label,
    'url': _url(uri, variables),
    'header': _headers(call.request, variables),
    if (_body(call.request) case final body?) 'body': body,
  };
  final sent = call.request;
  final missingBody = !request.containsKey('body') &&
      ((sent?.payload ?? '').isNotEmpty || (sent?.bodyBytes ?? 0) > 0);
  final description = [
    if (call.note case final note? when note.isNotEmpty) note,
    if (missingBody)
      sent?.protocol == NetworkProtocol.graphQl
          ? 'ECHO does not keep GraphQL queries. Add the query to send this.'
          : 'ECHO did not keep this request body in full.',
  ].join('\n\n');
  final response = call.response;
  final name = '${call.event.label} ${uri.path.isEmpty ? '/' : uri.path}';
  return {
    'name': name,
    'request': {
      ...request,
      if (description.isNotEmpty) 'description': description,
    },
    'response': [
      if (response != null)
        {
          'name': '${response.statusCode}${call.mocked ? ' (mocked)' : ''}',
          'originalRequest': request,
          'code': response.statusCode,
          'status': '',
          'header': _headers(response, null),
          'body': response.payloadIncomplete == true ? '' : response.payload,
          if (_isJson(response)) '_postman_previewlanguage': 'json',
        },
    ],
  };
}

Map<String, Object?> _url(Uri uri, Set<String> variables) {
  final query = [
    for (final MapEntry(key: name, value: values)
        in uri.queryParametersAll.entries)
      for (final value in values)
        (name, _isMasked(value) ? _variable(name, variables) : value),
  ];
  // Postman replaces {{name}} only when the braces stay unescaped.
  final text = query.map((item) {
    final (name, value) = item;
    final shown = value.startsWith('{{') ? value : Uri.encodeComponent(value);
    return '${Uri.encodeComponent(name)}=$shown';
  }).join('&');
  final base = uri.toString().split('?').first;
  return {
    'raw': text.isEmpty ? base : '$base?$text',
    'protocol': uri.scheme,
    'host': uri.host.split('.'),
    if (uri.hasPort) 'port': '${uri.port}',
    'path': uri.pathSegments,
    if (query.isNotEmpty)
      'query': [
        for (final (name, value) in query) {'key': name, 'value': value},
      ],
  };
}

List<Map<String, String>> _headers(
  NetworkEvent? event,
  Set<String>? variables,
) =>
    [
      for (final MapEntry(:key, :value)
          in event?.headers.entries ?? const <MapEntry<String, String>>[])
        // Postman computes these from the request it sends.
        if (variables == null ||
            !const {'content-length', 'host', 'transfer-encoding'}
                .contains(key.toLowerCase()))
          {
            'key': key,
            'value': variables != null && _isMasked(value)
                ? _variable(key, variables)
                : value,
          },
    ];

Map<String, Object?>? _body(NetworkEvent? event) {
  final body = event?.payload;
  if (event == null ||
      body == null ||
      event.payloadIncomplete == true ||
      event.protocol == NetworkProtocol.graphQl) {
    return null;
  }
  return {
    'mode': 'raw',
    'raw': body,
    'options': {
      'raw': {'language': _isJson(event) ? 'json' : 'text'},
    },
  };
}

bool _isJson(NetworkEvent event) {
  final body = event.payload?.trimLeft() ?? '';
  return body.startsWith('{') || body.startsWith('[');
}

bool _isMasked(String value) => value == CaptureSanitizer.redactedValue;

String _variable(String name, Set<String> variables) {
  final variable = name.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
  variables.add(variable);
  return '{{$variable}}';
}
