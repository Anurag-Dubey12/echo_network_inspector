import 'dart:convert';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HAR groups HTTP and GraphQL and redacts external event values', () {
    final start = DateTime.utc(2026);
    final events = [
      NetworkEvent(
        id: 1,
        session: 1,
        time: start,
        source: NetworkSource.http,
        protocol: NetworkProtocol.graphQl,
        phase: NetworkPhase.request,
        label: 'POST',
        url:
            'https://user:user-secret@example.com/graphql?token=query-secret&id=1&id=2#fragment-secret',
        headers: {
          'Authorization': 'Bearer header-secret',
          'Content-Type': 'application/json',
          'X-Private': 'custom-secret',
        },
        payload: '{"variables":{"password":"body-secret","id":42}}',
      ),
      NetworkEvent(
        id: 2,
        session: 2,
        time: start,
        source: NetworkSource.webSocket,
        protocol: NetworkProtocol.webSocket,
        phase: NetworkPhase.received,
        label: 'WebSocket',
        payload: 'socket-secret',
      ),
      NetworkEvent(
        id: 3,
        session: 1,
        time: start,
        source: NetworkSource.http,
        protocol: NetworkProtocol.graphQl,
        phase: NetworkPhase.response,
        label: 'POST',
        statusCode: 302,
        elapsed: const Duration(milliseconds: 20),
        headersElapsed: const Duration(milliseconds: 12),
        headers: {
          'Location': '/next?code=redirect-secret',
          'Set-Cookie': 'cookie-secret',
        },
        payload: 'plain-secret',
      ),
    ];
    final har = encodeEchoHar(events, sensitiveKeys: {'x-private'});
    expect(har, isNot(contains('-secret')));
    final log = (jsonDecode(har) as Map)['log'] as Map;
    expect(log['version'], '1.2');
    final entry = (log['entries'] as List).single as Map;
    expect(entry['startedDateTime'], start.toIso8601String());
    expect(entry['time'], 20);
    expect(entry['timings'], {'send': 0, 'wait': 12, 'receive': 8});
    final request = entry['request'] as Map;
    expect(request['method'], 'POST');
    expect(request['queryString'], [
      {'name': 'token', 'value': '[REDACTED]'},
      {'name': 'id', 'value': '1'},
      {'name': 'id', 'value': '2'},
    ]);
    expect(jsonDecode((request['postData'] as Map)['text'] as String), {
      'variables': {'password': '[REDACTED]', 'id': 42},
    });
    final response = entry['response'] as Map;
    expect(response['status'], 302);
    expect(
      response['redirectURL'],
      'https://example.com/next?code=%5BREDACTED%5D',
    );
    expect(response['content'], {'size': 0, 'mimeType': ''});
  });

  test('HAR reports when a capture contains no HTTP exchanges', () {
    expect(() => encodeEchoHar(const []), throwsFormatException);
  });
}
