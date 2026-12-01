import 'dart:convert';

import 'package:alice/alice.dart';

/// Masks the sample's sensitive headers and JSON fields before Alice stores them.
final class AliceRedactingStorage extends AliceMemoryStorage {
  AliceRedactingStorage() : super(maxCallsCount: 1000);

  static const _headerNames = {
    'authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
  };
  static const _bodyKeys = {'password', 'token', 'secret'};
  static const _replacement = '[REDACTED]';

  @override
  void addCall(AliceHttpCall call) {
    if (call.request case final request?) {
      request
        ..headers = _redactHeaders(request.headers)
        ..cookies = []
        ..body = _redactBody(request.body);
    }
    if (call.response case final response?) {
      _redactResponse(response);
    }
    super.addCall(call);
  }

  @override
  void addResponse(AliceHttpResponse response, int requestId) {
    _redactResponse(response);
    super.addResponse(response, requestId);
  }

  void _redactResponse(AliceHttpResponse response) {
    if (response.headers case final headers?) {
      response.headers = _redactHeaders(headers);
    }
    response.body = _redactBody(response.body);
  }

  Map<String, String> _redactHeaders(Map<String, String> headers) => {
    for (final entry in headers.entries)
      entry.key: _headerNames.contains(entry.key.toLowerCase())
          ? _replacement
          : entry.value,
  };

  Object? _redactBody(Object? body) {
    if (body is String &&
        (body.trimLeft().startsWith('{') || body.trimLeft().startsWith('['))) {
      try {
        return jsonEncode(_redactJson(jsonDecode(body)));
      } on FormatException {
        return body;
      }
    }
    return _redactJson(body);
  }

  Object? _redactJson(Object? value) => switch (value) {
    Map<String, Object?>() => {
      for (final entry in value.entries)
        entry.key: _bodyKeys.contains(entry.key.toLowerCase())
            ? _replacement
            : _redactJson(entry.value),
    },
    List<Object?>() => value.map(_redactJson).toList(),
    _ => value,
  };
}
