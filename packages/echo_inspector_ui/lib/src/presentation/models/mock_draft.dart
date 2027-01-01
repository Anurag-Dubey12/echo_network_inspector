import 'dart:convert';

import 'package:echo_inspector_core/adapter_support.dart' show graphQlOperation;
import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// Whether the adapter that captured [entry] can also apply a mock.
bool canMock(InspectionEntry entry) =>
    entry.isHttp &&
    entry.event.source == NetworkSource.http &&
    const {'Dio', 'package:http'}.contains(entry.event.client) &&
    const {NetworkProtocol.http, NetworkProtocol.graphQl}
        .contains(entry.event.protocol) &&
    entry.origin.isNotEmpty;

/// The host and path of [entry], written as a rule URL.
String entryEndpoint(InspectionEntry entry) {
  final uri = entry.uri!;
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.host}$port${uri.path.isEmpty ? '/' : uri.path}';
}

/// Turns a captured call into editable mock values.
({EchoMock mock, String? notice}) draftMock(
  InspectionEntry entry,
  EchoNetworkInspector inspector,
) {
  final result = entry.result;
  final operation = _operation(entry);
  final status = result?.statusCode;
  final body = result == null ? null : inspector.payloadForDisplay(result);
  // Long editable text stalls typing, and partial bodies are not responses.
  final usable =
      result?.payloadIncomplete != true && (body?.length ?? 0) <= 100000;
  final contentType = capturedHeader(result, 'content-type');
  return (
    mock: EchoMock(
      url: entryEndpoint(entry),
      operation: operation,
      method: entry.event.label,
      statusCode:
          status != null && status >= 100 && status <= 599 ? status : 200,
      headers: {if (contentType != null) 'content-type': contentType},
      body: usable ? body : null,
    ),
    notice: [
      if (body != null && !usable)
        'The captured body is incomplete or too large to edit, so it starts empty.',
      if (entry.event.protocol == NetworkProtocol.graphQl && operation == null)
        'This mock answers every GraphQL operation sent to this endpoint.',
    ].join('\n\n').nullIfEmpty,
  );
}

String? _operation(InspectionEntry entry) {
  if (entry.event.protocol != NetworkProtocol.graphQl) return null;
  try {
    return graphQlOperation(jsonDecode(entry.sent?.payload ?? 'null'));
  } on FormatException {
    return null;
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
