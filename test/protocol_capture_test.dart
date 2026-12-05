import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'Dio captures sanitized multipart operations without changing the form',
    () async {
      final inspector = EchoNetworkInspector();
      // Dummy data only. The local adapter receives the original form.
      final operations = jsonEncode({
        'query':
            r'mutation Upload($file: Upload!) { upload(file: $file) { id } }',
        'operationName': 'Upload',
        'variables': {'file': null, 'token': 'fixture-private'},
      });
      final form = FormData.fromMap({
        'operations': operations,
        'map': '{"0":["variables.file"]}',
        '0': MultipartFile.fromBytes([1], filename: 'fixture.txt'),
      });
      final dio = Dio()
        ..httpClientAdapter = _DioFixture(
          response: (options) {
            expect(options.data, same(form));
            expect(Map.fromEntries(form.fields)['operations'], operations);
            return ResponseBody.fromString(
              '{"data":{"upload":{"id":42}}}',
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          },
        )
        ..interceptors.add(InspectorDioInterceptor(inspector));
      addTearDown(inspector.dispose);
      addTearDown(dio.close);

      await dio.post<dynamic>('https://example.test/graphql', data: form);
      final [request, response] = inspector.events;
      expect(request.protocol, NetworkProtocol.graphQl);
      expect(request.payload, contains('"operationName": "Upload"'));
      expect(request.payload, contains('[REDACTED]'));
      expect(response.graphQlOutcome, GraphQlOutcome.success);
      final export = encodeEchoTrace(inspector.events);
      expect(export, isNot(contains('mutation Upload')));
      expect(export, isNot(contains('fixture-private')));
    },
  );

  test('Dio omits malformed multipart GraphQL operations', () async {
    final inspector = EchoNetworkInspector();
    final dio = Dio()
      ..httpClientAdapter = _DioFixture()
      ..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(inspector.dispose);
    addTearDown(dio.close);
    final form = FormData.fromMap({
      'operations': 'malformed-fixture-operation',
      'map': '{}',
    });
    await dio.post<void>('https://example.test/graphql', data: form);
    expect(inspector.events.first.protocol, NetworkProtocol.graphQl);
    expect(inspector.events.first.payload, isNull);
    expect(
      encodeEchoTrace(inspector.events),
      isNot(contains('malformed-fixture')),
    );
  });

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
        MockClient.streaming((request, body) async {
          return http.StreamedResponse(
            chunks.stream,
            200,
            headers: {'Content-Type': 'text/event-stream; charset=utf-8'},
          );
        }),
      );
      addTearDown(inspector.dispose);
      addTearDown(client.close);

      final response = await client.send(
        http.Request('GET', Uri.https('example.test')),
      );
      expect(inspector.events.last.protocol, NetworkProtocol.serverSentEvents);
      expect(
        response.headers['Content-Type'],
        'text/event-stream; charset=utf-8',
      );
      final bytes = response.stream.toBytes();
      final body = '\uFEFF: ${'x' * 256}\r\n'
          'event: order\r\ndata: {"token":"secret","id":42}\r\n\r\n';
      final encoded = utf8.encode(body);
      chunks.add(encoded.sublist(0, 2));
      chunks.add(encoded.sublist(2, 145));
      chunks.add(encoded.sublist(145));
      await Future<void>.delayed(Duration.zero);
      final event = inspector.events.last;
      expect(event.phase, NetworkPhase.received);
      expect(event.details, 'order');
      expect(event.payload, contains('[REDACTED]'));
      expect(event.payload, isNot(contains('secret')));
      await chunks.close();
      expect(await bytes, encoded);
    },
  );

  test(
    'cancelling an HTTP response forwards cleanup and settles capture',
    () async {
      for (final capturePayloads in [true, false]) {
        final inspector = EchoNetworkInspector(
          capturePayloads: capturePayloads,
        );
        var cancellations = 0;
        final source = StreamController<List<int>>(
          onCancel: () {
            cancellations++;
          },
        );
        final client = InspectorHttpClient(
          inspector,
          MockClient.streaming((request, body) async {
            return http.StreamedResponse(source.stream, 200);
          }),
        );
        addTearDown(inspector.dispose);
        addTearDown(client.close);

        final response = await client.send(
          http.Request('GET', Uri.https('example.test', '/download')),
        );
        final subscription = response.stream.listen((_) {});
        expect(inspector.events.single.phase, NetworkPhase.request);
        await subscription.cancel();
        await subscription.cancel();
        await source.close();

        final [request, cancelled] = inspector.events;
        expect(cancellations, 1);
        expect(cancelled.session, request.session);
        expect(cancelled.phase, NetworkPhase.cancelled);
        expect(cancelled.isHttpExchange, isTrue);
        expect(cancelled.statusCode, 200);
        expect(
          decodeEchoTrace(encodeEchoTrace(inspector.events)).last.phase,
          NetworkPhase.cancelled,
        );
      }
    },
  );

  testWidgets('a failed SSE stream appears as one failed HTTP call', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector();
    final chunks = StreamController<List<int>>();
    final client = InspectorHttpClient(
      inspector,
      MockClient.streaming((request, body) async {
        return http.StreamedResponse(
          chunks.stream,
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    addTearDown(inspector.dispose);
    addTearDown(client.close);

    await tester.runAsync(() async {
      final response = await client.send(
        http.Request('GET', Uri.https('example.test', '/events')),
      );
      final read = expectLater(response.stream.drain<void>(), throwsStateError);
      const message = 'data: {"orderId":42}\n\n';
      chunks.add(utf8.encode(message));
      chunks.addError(StateError('Fixture stream stopped'));
      await chunks.close();
      await read;
    });
    expect(inspector.events.map((event) => event.phase), [
      NetworkPhase.request,
      NetworkPhase.response,
      NetworkPhase.received,
      NetworkPhase.error,
    ]);
    final [_, headers, _, failure] = decodeEchoTrace(
      encodeEchoTrace(inspector.events),
    );
    expect(headers.headersElapsed, isNotNull);
    expect(failure.headersElapsed, headers.headersElapsed);
    expect(failure.streamElapsed, failure.elapsed! - headers.headersElapsed!);

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    expect(find.text('GET  /events'), findsOneWidget);
    expect(find.text('Error'), findsOneWidget);
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('0.0%'), findsOneWidget);
    expect(find.text('Transport error'), findsOneWidget);
  });

  testWidgets('Statistics separates request latency and SSE timing', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      statusCode: 200,
      elapsed: const Duration(milliseconds: 100),
    );
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      protocol: NetworkProtocol.serverSentEvents,
      phase: NetworkPhase.error,
      label: 'GET',
      statusCode: 200,
      elapsed: const Duration(seconds: 60, milliseconds: 12),
      headersElapsed: const Duration(milliseconds: 12),
      streamElapsed: const Duration(seconds: 60),
    );
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();

    void expectMetric(String label, String value) {
      final row =
          find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
      expect(
        find.descendant(of: row, matching: find.text(value)),
        findsOneWidget,
      );
    }

    expectMetric('Average (non-SSE)', '100 ms');
    expectMetric('p95 (non-SSE)', '100 ms');
    expectMetric('SSE time to headers p95', '12 ms');
    expectMetric('SSE lifetime p95', '60.00 s');
  });

  test('WebView retains GraphQL redaction after a generic JSON response', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    const origin = 'https://example.test';
    final bridge = InspectorWebViewBridge(inspector, allowedOrigins: {origin});
    final url = Uri.https('example.test', '/graphql', {
      'query': 'query GetOrder { order }',
      'variables': '{"password":"fixture-hidden"}',
    }).toString();
    final frame = {
      'id': 'example-request',
      'page': origin,
      'kind': 'http',
      'label': 'GET',
      'url': url,
    };
    bridge.handleMessage(jsonEncode({...frame, 'phase': 'request'}));
    bridge.handleMessage(
      jsonEncode({
        ...frame,
        'phase': 'response',
        'status': 200,
        'contentType': 'application/json',
      }),
    );
    final [request, response] = inspector.events;
    expect(response.session, request.session);
    expect(response.protocol, NetworkProtocol.graphQl);
    expect(response.url, request.url);
    expect(
      encodeEchoTrace(inspector.events),
      isNot(contains('fixture-hidden')),
    );
  });

  test(
    'large GraphQL batches preserve redaction and cap preview metadata',
    () async {
      final inspector = EchoNetworkInspector();
      final operations = List.generate(
        33,
        (index) => {
          'operationName': 'GetItem$index',
          'query':
              'query GetItem$index { item(label: "fixture-inline") { id } }',
        },
      );
      final body = jsonEncode(operations);
      final client = InspectorHttpClient(
        inspector,
        MockClient((request) async {
          expect(request.body, body);
          return http.Response('[]', 200);
        }),
      );
      addTearDown(inspector.dispose);
      addTearDown(client.close);
      await client.post(
        Uri.https('example.test', '/graphql'),
        headers: {'Content-Type': 'application/json'},
        body: body,
      );
      final request = inspector.events.first;
      expect(request.protocol, NetworkProtocol.graphQl);
      final preview = jsonDecode(request.payload!) as List<dynamic>;
      expect(preview, hasLength(32));
      expect(preview.last, {'operationName': 'GetItem31'});
      expect(
        encodeEchoTrace(inspector.events),
        isNot(contains('fixture-inline')),
      );
      expect(
        formatEchoCaptureReport(inspector.events),
        isNot(contains('query GetItem')),
      );
    },
  );

  test('WebView GraphQL outcomes use the captured request envelope', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.test'},
    );
    const frame = {
      'id': 'fetch-request-object',
      'kind': 'http',
      'label': 'POST',
      'page': 'https://example.test/',
      'url': 'https://example.test/api',
      'contentType': 'application/json',
    };
    bridge.handleMessage(
      jsonEncode({
        ...frame,
        'phase': 'request',
        'payload': '{"query":"query FindOrder { order { id } }"}',
      }),
    );
    bridge.handleMessage(
      jsonEncode({
        ...frame,
        'phase': 'response',
        'status': 200,
        'payload': '{"errors":[{"message":"Unavailable"}]}',
      }),
    );
    final [request, response] = inspector.events;
    expect(request.session, response.session);
    expect(response.protocol, NetworkProtocol.graphQl);
    expect(response.graphQlOutcome, GraphQlOutcome.failure);
    expect(request.payload, isNot(contains('query FindOrder')));
  });

  test('HTTP classifies GraphQL and strips inline document arguments',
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
        'query':
            '\uFEFF, # Local fixture\r\nquery FindOrder { order(password: "inline-secret") }',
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
  });

  test(
    'Dio classifies a consumed GraphQL stream within the capture limit',
    () async {
      const body =
          '{"data":{"order":{"id":42}},"errors":[{"message":"Unavailable"}]}';
      final original = utf8.encode(body);
      for (final (preview, fits) in [
        (true, true),
        (false, true),
        (true, false),
      ]) {
        final inspector = EchoNetworkInspector(
          capturePayloads: preview,
          maxPayloadBytes: fits ? 8192 : original.length - 1,
        );
        final stream = Stream.fromIterable([
          Uint8List.fromList(original.take(8).toList()),
          Uint8List.fromList(original.skip(8).toList()),
        ]);
        final dio = Dio()
          ..httpClientAdapter = _DioFixture(
            response: (_) => ResponseBody(
              stream,
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            ),
          )
          ..interceptors.add(InspectorDioInterceptor(inspector));
        addTearDown(inspector.dispose);
        addTearDown(dio.close);
        final response = await dio.post<ResponseBody>(
          'https://example.test/graphql',
          data: {'query': 'query FindOrder { order { id } }'},
          options: Options(responseType: ResponseType.stream),
        );
        expect(inspector.events.last.graphQlOutcome, isNull);
        expect(
          await response.data!.stream.expand((chunk) => chunk).toList(),
          original,
        );
        final events = inspector.events;
        expect(events.map((event) => event.session).toSet(), hasLength(1));
        expect(events.last.bodyBytes, original.length);
        expect(
          events.last.graphQlOutcome,
          fits ? GraphQlOutcome.partial : null,
        );
        if (!preview || !fits) expect(events.last.payload, isNull);
      }
    },
  );

  test(
    'WebView cancellation settles and releases its original HTTP session',
    () {
      final inspector = EchoNetworkInspector();
      addTearDown(inspector.dispose);
      final bridge = InspectorWebViewBridge(
        inspector,
        allowedOrigins: {'https://example.test'},
      );
      const frame = {
        'id': 'fetch-1',
        'page': 'https://example.test/',
        'url': 'https://example.test/orders',
        'kind': 'http',
        'label': 'GET',
      };
      bridge.handleMessage(jsonEncode({...frame, 'phase': 'request'}));
      bridge.handleMessage(
        jsonEncode({
          ...frame,
          'phase': 'cancelled',
          'status': 200,
          'headersMs': 12,
          'ms': 27,
        }),
      );
      final [request, cancelled] = inspector.events;
      expect(cancelled.phase, NetworkPhase.cancelled);
      expect(cancelled.session, request.session);
      expect(cancelled.isHttpExchange, isTrue);
      expect(cancelled.elapsed, const Duration(milliseconds: 27));
      expect(cancelled.statusCode, 200);
      expect(cancelled.headersElapsed, const Duration(milliseconds: 12));
      expect(cancelled.streamElapsed, const Duration(milliseconds: 15));
      bridge.handleMessage(jsonEncode({...frame, 'phase': 'request'}));
      expect(inspector.events.last.session, isNot(request.session));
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
    'Dio records SSE stream failures with payload previews on or off',
    () async {
      for (final capturePayloads in [true, false]) {
        final inspector = EchoNetworkInspector(
          capturePayloads: capturePayloads,
        );
        final failure = StateError('Fixture stream failed');
        final originalStack = StackTrace.fromString(
          'Fixture SSE stream origin',
        );
        Stream<Uint8List> chunks() async* {
          yield Uint8List.fromList('data: {"event":"ready"}\n\n'.codeUnits);
          Error.throwWithStackTrace(failure, originalStack);
        }

        final dio = Dio()
          ..httpClientAdapter = _DioFixture(
            response: (_) => ResponseBody(
              chunks(),
              200,
              headers: {
                Headers.contentTypeHeader: ['text/event-stream'],
              },
            ),
          )
          ..interceptors.add(InspectorDioInterceptor(inspector));
        addTearDown(inspector.dispose);
        addTearDown(dio.close);

        final response = await dio.get<ResponseBody>(
          'https://example.test/events',
          options: Options(responseType: ResponseType.stream),
        );
        var forwardedErrors = 0;
        await response.data!.stream.handleError((
          Object error,
          StackTrace stack,
        ) {
          forwardedErrors++;
          expect(error, same(failure));
          expect(stack.toString(), originalStack.toString());
        }).drain<void>();
        expect(forwardedErrors, 1);

        final events = inspector.events;
        expect(events.map((event) => event.session).toSet(), hasLength(1));
        expect(events.map((event) => event.phase), [
          NetworkPhase.request,
          NetworkPhase.response,
          if (capturePayloads) NetworkPhase.received,
          NetworkPhase.error,
        ]);
        expect(events.last.statusCode, 200);
        expect(events.last.protocol, NetworkProtocol.serverSentEvents);
        expect(events[1].headersElapsed, isNotNull);
        expect(events.last.headersElapsed, events[1].headersElapsed);
        expect(
          events.last.streamElapsed,
          events.last.elapsed! - events[1].headersElapsed!,
        );
      }
    },
  );

  test(
    'Dio cancellation reaches the source and settles the same call',
    () async {
      final inspector = EchoNetworkInspector();
      var cancellations = 0;
      final controller = StreamController<Uint8List>(
        onCancel: () {
          cancellations++;
        },
      );
      final dio = Dio()
        ..httpClientAdapter = _DioFixture(
          response: (_) => ResponseBody(
            controller.stream,
            200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
          ),
        )
        ..interceptors.add(InspectorDioInterceptor(inspector));
      addTearDown(inspector.dispose);
      addTearDown(dio.close);
      final response = await dio.get<ResponseBody>(
        'https://example.test/events',
        options: Options(responseType: ResponseType.stream),
      );
      final subscription = response.data!.stream.listen((_) {});
      await subscription.cancel();
      await subscription.cancel();
      await controller.close();
      expect(cancellations, 1);
      expect(
        inspector.events.map((event) => event.session).toSet(),
        hasLength(1),
      );
      expect(inspector.events.map((event) => event.phase), [
        NetworkPhase.request,
        NetworkPhase.response,
        NetworkPhase.cancelled,
      ]);
      expect(inspector.events.last.statusCode, 200);
    },
  );

  test('WebView one-off events preserve active socket correlation', () {
    final inspector = EchoNetworkInspector(maxEvents: 2);
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.test'},
    );
    void emit(String id, String kind, String phase) => bridge.handleMessage(
          jsonEncode({
            'id': id,
            'kind': kind,
            'phase': phase,
            'page': 'https://example.test/',
            'label': kind,
          }),
        );
    final trace = inspector.createTrace('Live order');
    inspector.runInTrace(trace, () => emit('socket-1', 'socket', 'connecting'));
    final session = inspector.events.last.session;
    emit('socket-2', 'socket', 'connecting');
    emit('log-1', 'console', 'console');
    emit('unmatched-request', 'http', 'response');
    emit('socket-1', 'socket', 'received');
    expect(inspector.events.last.session, session);
    expect(inspector.events.last.trace, same(trace));
    emit('socket-1', 'socket', 'closed');
    expect(inspector.events.last.session, session);
  });

  testWidgets('GraphQL failures and partial results do not count as successes',
      (
    tester,
  ) async {
    final inspector = EchoNetworkInspector(capturePayloads: false);
    final client = InspectorHttpClient(
      inspector,
      MockClient(
        (request) async => http.Response(
          request.url.path.endsWith('/partial')
              ? '{"data":{"order":{"id":42}},"errors":[{"message":"Unavailable"}]}'
              : '{"errors":[{"message":"Unavailable"}]}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(inspector.dispose);
    addTearDown(client.close);
    await tester.runAsync(() async {
      for (final path in ['/graphql/error', '/graphql/partial']) {
        await client.post(
          Uri.https('example.test', path),
          headers: {'content-type': 'application/json'},
          body: '{"query":"query GetOrder { order { id } }"}',
        );
      }
    });
    final imported = decodeEchoTrace(encodeEchoTrace(inspector.events));
    final responses = imported.where(
      (event) => event.phase == NetworkPhase.response,
    );
    expect(responses.map((event) => event.graphQlOutcome), [
      GraphQlOutcome.failure,
      GraphQlOutcome.partial,
    ]);
    expect(responses.map((event) => event.payload), everyElement(isNull));
    expect(responses.map((event) => event.statusCode), everyElement(200));

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    expect(find.text('Error'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('0.0%'), findsOneWidget);
    expect(find.text('GraphQL error'), findsOneWidget);
    expect(find.text('GraphQL partial'), findsOneWidget);
  });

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
              grpc.record(NetworkPhase.received,
                  payload: {'status': 'confirmed'});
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
