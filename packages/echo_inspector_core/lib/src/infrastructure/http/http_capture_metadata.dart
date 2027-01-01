import 'dart:convert';
import 'dart:typed_data';

import '../../domain/enums/network_protocol.dart';

String? httpMediaType(String? header) =>
    header?.split(';').first.trim().toLowerCase();

/// Recognizes protocols that advertise a distinct media type.
NetworkProtocol? httpResponseProtocol(String? contentType) {
  final mediaType = httpMediaType(contentType);
  if (mediaType == 'text/event-stream') return NetworkProtocol.serverSentEvents;
  if (mediaType == 'application/graphql-response+json' ||
      mediaType == 'application/graphql+json' ||
      mediaType == 'application/graphql') {
    return NetworkProtocol.graphQl;
  }
  if (mediaType?.startsWith('application/grpc-web') ?? false) {
    return NetworkProtocol.grpcWeb;
  }
  return null;
}

/// Classifies GraphQL-over-HTTP envelopes without instrumenting the client SDK.
NetworkProtocol? httpRequestProtocol(
  Uri uri,
  Object? body,
  String? contentType,
  int previewLimit,
) {
  final advertised = httpResponseProtocol(contentType);
  if (advertised != null) return advertised;
  final decoded = _boundedJson(body, previewLimit);
  if (decoded is Map && _graphQlEnvelope(decoded)) {
    return NetworkProtocol.graphQl;
  }
  if (decoded is List &&
      decoded.isNotEmpty &&
      decoded.every((value) {
        return value is Map && _graphQlEnvelope(value);
      })) {
    // Classification protects the entire batch. Only the preview is capped.
    return NetworkProtocol.graphQl;
  }
  try {
    if (_isDocument(uri.queryParameters['query'])) {
      return NetworkProtocol.graphQl;
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Removes document text and raw GET variables from a GraphQL capture URL.
Uri httpCaptureUri(Uri uri, NetworkProtocol? protocol) {
  if (protocol != NetworkProtocol.graphQl || !uri.hasQuery) return uri;
  try {
    final query = uri.queryParametersAll.map((key, values) {
      final redact = {
        'query',
        'variables',
        'extensions',
      }.contains(key.toLowerCase());
      return MapEntry(key, redact ? const ['[OMITTED]'] : values);
    });
    return uri.replace(queryParameters: query);
  } on FormatException {
    return uri.removeFragment().replace(query: '');
  }
}

/// Retains GraphQL operation metadata and structured variables for redaction.
///
/// GraphQL documents can contain sensitive inline argument values, so only an
/// operation name, variables and persisted-query metadata enter capture.
Object? httpRequestPreview(
  Object? body,
  NetworkProtocol? protocol,
  int previewLimit,
) {
  if (protocol == NetworkProtocol.grpcWeb) return null;
  if (protocol != NetworkProtocol.graphQl) return body;
  Object? summary(Object? value) => switch (value) {
        Map envelope => {
            if (envelope['operationName'] case final String name)
              'operationName': name,
            if (envelope['variables'] case final Map variables)
              'variables': variables,
            if (envelope['extensions'] case final Map extensions)
              'extensions': extensions,
          },
        List batch =>
          (previewLimit == 0 ? batch : batch.take(32)).map(summary).toList(),
        _ => null,
      };
  return summary(_boundedJson(body, previewLimit));
}

/// The operation name in a GraphQL preview. Batches join their names.
String? graphQlOperation(Object? preview) => switch (preview) {
      {'operationName': final String name} => name,
      final List<Object?> batch =>
        batch.map((item) => graphQlOperation(item) ?? '').join(','),
      _ => null,
    };

Object? _boundedJson(Object? body, int limit) {
  if (body is Uint8List && (limit == 0 || body.length <= limit)) {
    body = utf8.decode(body, allowMalformed: true);
  }
  if (body is! String) return body;
  if (limit > 0 && (body.length > limit || utf8.encode(body).length > limit)) {
    return null;
  }
  try {
    return jsonDecode(body);
  } on FormatException {
    return null;
  }
}

bool _graphQlEnvelope(Map body) =>
    _isDocument(body['query']) ||
    (body['extensions'] is Map &&
        (body['extensions'] as Map)['persistedQuery'] is Map);

final _ignoredGraphQlPrefix = RegExp(r'(?:[\uFEFF\t \r\n,]+|#[^\r\n]*)*');
final _definition = RegExp(r'(query|mutation|subscription|fragment)\b');

bool _isDocument(Object? value) {
  if (value is! String) return false;
  // GraphQL permits comments and other ignored tokens before a definition.
  final start = _ignoredGraphQlPrefix.matchAsPrefix(value)!.end;
  return value.startsWith('{', start) ||
      _definition.matchAsPrefix(value, start) != null;
}
