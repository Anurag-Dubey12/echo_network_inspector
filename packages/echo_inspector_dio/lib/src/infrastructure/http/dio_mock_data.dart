import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';

/// The body of [mock] in the form Dio returns for [type].
Object? dioMockData(EchoMock mock, ResponseType type) {
  String? contentType;
  for (final header in mock.headers.entries) {
    if (header.key.toLowerCase() == Headers.contentTypeHeader) {
      contentType = header.value;
    }
  }
  return switch (type) {
    ResponseType.bytes => mock.bodyBytes,
    ResponseType.stream => ResponseBody.fromBytes(
        mock.bodyBytes,
        mock.statusCode,
        headers: {
          for (final header in mock.headers.entries) header.key: [header.value],
        },
      ),
    ResponseType.json
        when mock.bodyBytes.isNotEmpty &&
            Transformer.isJsonMimeType(contentType) =>
      jsonDecode(mock.bodyText),
    _ => mock.bodyText,
  };
}
