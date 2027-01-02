import 'dart:convert';

import '../domain/echo_mock.dart';
import '../domain/enums/echo_mock_outcome.dart';

/// Writes mock rules as a JSON file that a team can share.
///
/// Mock bodies are written exactly as configured and are not redacted.
String encodeEchoMocks(Iterable<EchoMock> mocks) =>
    const JsonEncoder.withIndent('  ').convert({
      'echoMocks': 1,
      'mocks': [for (final mock in mocks) _encode(mock)],
    });

/// Reads rules written by [encodeEchoMocks] in their priority order.
///
/// Throws [FormatException] for any other content.
List<EchoMock> decodeEchoMocks(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    // Decoder errors can quote a private mock body.
    throw const FormatException('The mock file contains invalid JSON.');
  }
  if (decoded
      case {
        'echoMocks': final int version,
        'mocks': final List<Object?> mocks
      }) {
    if (version != 1) {
      throw const FormatException('This mock file version is unsupported.');
    }
    return [
      for (final (index, mock) in mocks.indexed) _decode(mock, index + 1),
    ];
  }
  throw const FormatException('Choose an ECHO mock JSON file.');
}

Map<String, Object?> _encode(EchoMock mock) {
  final response = mock.outcome == EchoMockOutcome.response;
  final text = response ? _text(mock.bodyBytes) : null;
  return {
    'url': mock.url,
    if (mock.method case final method?) 'method': method,
    if (mock.operation case final operation?) 'operation': operation,
    'outcome': mock.outcome.name,
    if (response) ...{
      'statusCode': mock.statusCode,
      if (mock.headers.isNotEmpty) 'headers': mock.headers,
      if (text == null)
        'bodyBase64': base64Encode(mock.bodyBytes)
      else if (text.isNotEmpty)
        'body': text,
    },
    if (mock.delay > Duration.zero) 'delayMs': mock.delay.inMilliseconds,
    if (!mock.enabled) 'enabled': false,
  };
}

EchoMock _decode(Object? value, int position) {
  try {
    if (value is! Map<String, Object?>) throw const FormatException();
    final url = value['url'] as String;
    final method = value['method'] as String?;
    final operation = value['operation'] as String?;
    final delay = Duration(milliseconds: value['delayMs'] as int? ?? 0);
    final enabled = value['enabled'] as bool? ?? true;
    return switch (EchoMockOutcome.values.byName(value['outcome'] as String)) {
      EchoMockOutcome.response => EchoMock(
          url: url,
          method: method,
          operation: operation,
          statusCode: value['statusCode'] as int? ?? 200,
          headers: {
            for (final header in (value['headers'] as Map? ?? const {}).entries)
              header.key as String: header.value as String,
          },
          body: switch (value['bodyBase64']) {
            final String encoded => base64Decode(encoded),
            _ => value['body'] as String?,
          },
          delay: delay,
          enabled: enabled,
        ),
      EchoMockOutcome.connectionError => EchoMock.connectionError(
          url: url,
          method: method,
          operation: operation,
          delay: delay,
          enabled: enabled,
        ),
      EchoMockOutcome.latency => EchoMock.latency(
          url: url,
          method: method,
          operation: operation,
          delay: delay,
          enabled: enabled,
        ),
    };
  } on Object {
    // Wrong types and rejected values both mean the entry is unusable.
    throw FormatException('Invalid mock at position $position.');
  }
}

String? _text(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}
