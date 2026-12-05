import 'dart:convert';

import '../domain/echo_replay_request.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';

EchoReplayRequest? buildReplayRequest(
  NetworkEvent event, {
  required bool allowMutations,
}) {
  if (event.source != NetworkSource.http ||
      event.isNative ||
      event.protocol != NetworkProtocol.http ||
      event.phase != NetworkPhase.request ||
      event.payloadIncomplete == true) {
    return null;
  }
  final method = event.label;
  if (!EchoReplayRequest.safeMethods.contains(method) &&
      (!allowMutations ||
          !const {'POST', 'PUT', 'PATCH', 'DELETE'}.contains(method))) {
    return null;
  }
  final uri = Uri.tryParse(event.url ?? '');
  if (uri == null ||
      uri.host.isEmpty ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.userInfo.isNotEmpty ||
      event.url!.endsWith('…') ||
      uri.queryParametersAll.values
          .expand((value) => value)
          .any(_unavailable)) {
    return null;
  }
  final headers = <String, String>{
    for (final entry in event.headers.entries)
      if (const {
            'accept',
            'accept-language',
            'content-type',
          }.contains(entry.key.toLowerCase()) &&
          !_unavailable(entry.value))
        entry.key.toLowerCase(): entry.value,
  };
  final body = event.payload;
  if (body == null) {
    if (event.bodyBytes != 0) return null;
  } else {
    final type = headers['content-type']?.split(';').first.trim().toLowerCase();
    if (type == null ||
        !(type == 'application/json' || type.endsWith('+json')) ||
        _unavailable(body)) {
      return null;
    }
    try {
      final data = jsonDecode(body);
      if (data is! Map && data is! List) return null;
    } on FormatException {
      return null;
    }
  }
  return EchoReplayRequest(
    method: method,
    uri: uri,
    headers: headers,
    jsonBody: body,
  );
}

bool _unavailable(String value) =>
    value.contains('[REDACTED]') ||
    value.contains('[OMITTED]') ||
    value.contains('[Truncated]') ||
    value.endsWith('…');
