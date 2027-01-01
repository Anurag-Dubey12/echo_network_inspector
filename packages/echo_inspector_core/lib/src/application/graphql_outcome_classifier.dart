import 'dart:convert';

import '../domain/enums/graphql_outcome.dart';

/// Reads only response shape. Error messages and data never enter the outcome.
GraphQlOutcome? classifyGraphQlResponse(Object? body, int byteLimit) {
  if (body is List<int>) {
    if (byteLimit > 0 && body.length > byteLimit) return null;
    try {
      body = utf8.decode(body);
    } on FormatException {
      return null;
    }
  }
  if (body is String) {
    if (byteLimit > 0 &&
        (body.length > byteLimit || utf8.encode(body).length > byteLimit)) {
      return null;
    }
    try {
      body = jsonDecode(body);
    } on FormatException {
      return null;
    }
  }
  if (body is! List) return _classifyEnvelope(body);
  if (body.isEmpty || body.length > 32) return null;

  final first = _classifyEnvelope(body.first);
  if (first == null) return null;
  var mixed = false;
  for (final item in body.skip(1)) {
    final outcome = _classifyEnvelope(item);
    if (outcome == null) return null;
    mixed = mixed || outcome != first;
  }
  return mixed ? GraphQlOutcome.partial : first;
}

GraphQlOutcome? _classifyEnvelope(Object? value) {
  if (value is! Map) return null;
  final errors = value['errors'];
  final hasData = value['data'] != null;
  if (errors is List && errors.isNotEmpty) {
    return hasData ? GraphQlOutcome.partial : GraphQlOutcome.failure;
  }
  return hasData && (errors == null || errors is List)
      ? GraphQlOutcome.success
      : null;
}
