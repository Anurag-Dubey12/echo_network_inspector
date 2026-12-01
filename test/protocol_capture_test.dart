import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const methods = [
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
    'OPTIONS',
    'CONNECT',
    'TRACE',
    'PROPFIND',
  ];

  test('Dio preserves and captures every request method', () async {
    final inspector = EchoNetworkInspector();
    final adapter = _DioFixture();
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(inspector.dispose);
    addTearDown(dio.close);

    for (final method in methods) {
      await dio.request<void>(
        'https://example.test/',
        options: Options(method: method),
      );
    }
    expect(adapter.methods, methods);
    expect(
      inspector.events
          .where((event) => event.phase == NetworkPhase.request)
          .map((event) => event.label),
      methods,
    );
  });

  test('package:http preserves and captures every request method', () async {
    final inspector = EchoNetworkInspector();
    final sent = <String>[];
    final client = InspectorHttpClient(
      inspector,
      MockClient((request) async {
        sent.add(request.method);
        return http.Response('', 204);
      }),
    );
    addTearDown(inspector.dispose);
    addTearDown(client.close);

    for (final method in methods) {
      final response = await client.send(
        http.Request(method, Uri.https('example.test')),
      );
      await response.stream.drain<void>();
    }
    expect(sent, methods);
    expect(
      inspector.events
          .where((event) => event.phase == NetworkPhase.request)
          .map((event) => event.label),
      methods,
    );
  });

  test(
    'SSE is observed incrementally without consuming or changing bytes',
    () async {
      final inspector = EchoNetworkInspector(maxPayloadBytes: 128);
      final chunks = StreamController<List<int>>();
      final client = InspectorHttpClient(
        inspector,
        MockClient.streaming((_, _) async {
          return http.StreamedResponse(
            chunks.stream,
            200,
            headers: {'content-type': 'text/event-stream; charset=utf-8'},
          );
        }),
      );
      addTearDown(inspector.dispose);
      addTearDown(client.close);

      final response = await client.send(
        http.Request('GET', Uri.https('example.test')),
      );
      expect(inspector.events.last.protocol, NetworkProtocol.serverSentEvents);
      final bytes = response.stream.toBytes();
      final body = 'event: order\r\ndata: {"token":"secret","id":42}\r\n\r\n';
      final first = utf8.encode(body.substring(0, 13));
      final second = utf8.encode(body.substring(13));
      chunks.add(first);
      chunks.add(second);
      await Future<void>.delayed(Duration.zero);
      final event = inspector.events.last;
      expect(event.phase, NetworkPhase.received);
      expect(event.details, 'order');
      expect(event.payload, contains('[REDACTED]'));
      expect(event.payload, isNot(contains('secret')));
      await chunks.close();
      expect(utf8.decode(await bytes), body);
    },
  );

  test(
    'HTTP classifies GraphQL and strips inline document arguments',
    () async {
      final inspector = EchoNetworkInspector();
      final client = InspectorHttpClient(
        inspector,
        MockClient((request) async {
          expect(request.body, contains('inline-secret'));
          return http.Response(
            '{"data":{"order":42}}',
            200,
            headers: {'content-type': 'application/graphql-response+json'},
          );
        }),
      );
      addTearDown(inspector.dispose);
      addTearDown(client.close);

      await client.post(
        Uri.https('example.test', '/graphql', {
          'variables': '{"password":"url-secret"}',
        }),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'operationName': 'FindOrder',
          'query': 'query FindOrder { order(password: "inline-secret") }',
          'variables': {'token': 'body-secret', 'id': 42},
        }),
      );
      final [request, response] = inspector.events;
      expect(request.protocol, NetworkProtocol.graphQl);
      expect(response.protocol, NetworkProtocol.graphQl);
      expect(request.payload, contains('FindOrder'));
      expect(request.payload, contains('[REDACTED]'));
      expect(encodeEchoTrace(inspector.events), isNot(contains('secret')));
      expect(response.payload, contains('"order": 42'));
    },
  );

  test(
    'Dio observes streamed SSE while preserving the client stream',
    () async {
      final inspector = EchoNetworkInspector();
      const message = 'event: status\ndata: {"orderId":42}\n\n';
      final fixture = _DioFixture(
        response: (_) => ResponseBody.fromString(
          message,
          200,
          headers: {
            Headers.contentTypeHeader: ['text/event-stream'],
          },
        ),
      );
      final dio = Dio()
        ..httpClientAdapter = fixture
        ..interceptors.add(InspectorDioInterceptor(inspector));
      addTearDown(inspector.dispose);
      addTearDown(dio.close);

      final result = await dio.get<ResponseBody>(
        'https://example.test/events',
        options: Options(responseType: ResponseType.stream),
      );
      expect(
        utf8.decode(
          await result.data!.stream.expand((chunk) => chunk).toList(),
        ),
        message,
      );
      final event = inspector.events.last;
      expect(event.protocol, NetworkProtocol.serverSentEvents);
      expect(event.phase, NetworkPhase.received);
      expect(event.payload, contains('42'));
    },
  );

  test(
    'parallel traces stay separate and correlate explicit WebView sessions',
    () async {
      final inspector = EchoNetworkInspector();
      addTearDown(inspector.dispose);
      final first = inspector.createTrace('first checkout');
      final second = inspector.createTrace('second checkout');

      Future<void> run(NetworkTrace trace) => inspector.runInTrace(
        trace,
        () async {
          await Future<void>.delayed(Duration.zero);
          final grpc = inspector.recorder(
            protocol: NetworkProtocol.grpc,
            label: 'Orders/Get',
          );
          grpc.record(
            NetworkPhase.sent,
            payload: {'token': 'secret', 'orderId': 42},
          );
          grpc.record(NetworkPhase.received, payload: {'status': 'confirmed'});
        },
      );
      await Future.wait([run(first), run(second)]);

      final bridge = InspectorWebViewBridge(
        inspector,
        allowedOrigins: {'https://example.test'},
        trace: first,
      );
      bridge.handleMessage(
        jsonEncode({
          'id': 'example',
          'kind': 'socket',
          'phase': 'received',
          'label': 'WebSocket',
          'page': 'https://example.test/',
          'payload': '{"event":"confirmed"}',
        }),
      );
      final events = inspector.events;
      expect(events.first.trace, same(first));
      expect(events[2].trace, same(second));
      expect(events.last.trace, same(first));
      expect(events.last.protocol, NetworkProtocol.webSocket);
      expect(events.last.source, NetworkSource.webView);
      expect(events.first.session, events[1].session);

      final export = encodeEchoTrace(events);
      expect(export, contains('first checkout'));
      expect(export, contains('second checkout'));
      expect(export, isNot(contains('"token":"secret"')));
      expect(export, isNot(contains('secret')));
    },
  );
}

class _DioFixture implements HttpClientAdapter {
  _DioFixture({this.response});

  final ResponseBody Function(RequestOptions)? response;
  final methods = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    methods.add(options.method);
    return response?.call(options) ?? ResponseBody.fromString('', 204);
  }

  @override
  void close({bool force = false}) {}
}
