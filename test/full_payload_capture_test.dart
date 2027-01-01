import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final body = jsonEncode(
      {'data': List.filled(115000, 'é').join(), 'token': 'fixture-secret'});

  void expectComplete(NetworkEvent event) {
    expect(event.payloadIncomplete, isFalse);
    final expected = jsonDecode(body) as Map<String, dynamic>;
    expect(jsonDecode(event.payload!),
        {'data': expected['data'], 'token': '[REDACTED]'});
  }

  test('the default Inspector retains large package:http bodies', () async {
    final inspector = EchoInspector();
    addTearDown(inspector.dispose);
    final client = InspectorHttpClient(inspector, MockClient((request) async {
      expect(request.body, body);
      return http.Response(body, 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    addTearDown(client.close);

    final response = await client.post(Uri.https('example.test', '/catalog'),
        headers: {'content-type': 'application/json; charset=utf-8'},
        body: body);
    expect(response.body, body);
    expect(inspector.events, hasLength(2));
    for (final event in inspector.events) {
      expectComplete(event);
    }
  });

  test('Dio retains a large response as the caller consumes the stream',
      () async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final dio = Dio()
      ..httpClientAdapter = _ResponseAdapter(utf8.encode(body))
      ..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(dio.close);
    final response = await dio.get<ResponseBody>('https://example.test/catalog',
        options: Options(responseType: ResponseType.stream));
    final bytes = await response.data!.stream.expand((chunk) => chunk).toList();
    expect(utf8.decode(bytes), body);
    expectComplete(inspector.events.last);
  });

  test('WebView assembles large messages before retention and redaction', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(inspector,
        allowedOrigins: {'https://example.test'});
    const page = 'https://example.test/store';
    final message = jsonEncode({
      'page': page,
      'id': 'catalog',
      'kind': 'http',
      'phase': 'response',
      'label': 'GET',
      'url': '/catalog',
      'status': 200,
      'contentType': 'application/json',
      'payload': body,
    });
    for (var offset = 0, index = 0;
        offset < message.length;
        offset += 10000, index++) {
      final end = (offset + 10000).clamp(0, message.length).toInt();
      bridge.handleMessage(jsonEncode({
        'page': page,
        'kind': 'chunk',
        'id': 'catalog-message',
        'index': index,
        'part': message.substring(offset, end),
        'last': end == message.length,
      }));
    }
    expectComplete(inspector.events.single);
  });
}

class _ResponseAdapter implements HttpClientAdapter {
  _ResponseAdapter(this.bytes);

  final List<int> bytes;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody(
          Stream.fromIterable([
            Uint8List.fromList(bytes.sublist(0, bytes.length ~/ 2)),
            Uint8List.fromList(bytes.sublist(bytes.length ~/ 2)),
          ]),
          200,
          headers: {
            'content-type': ['application/json']
          });

  @override
  void close({bool force = false}) {}
}
