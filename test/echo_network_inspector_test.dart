import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('bounds history and redacts headers, URL, and nested JSON', () {
    final inspector = EchoNetworkInspector(maxEvents: 1);
    addTearDown(inspector.dispose);
    final session = inspector.newSession();
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
    );
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      uri: Uri.parse(
        'https://alice:private@example.com/?apiKey=hidden&id=1#private',
      ),
      headers: {
        'Authorization': 'Bearer private',
        'Content-Type': 'application/json',
      },
      payload: {
        'nested': [
          {'refreshToken': 'private', 'id': 42},
        ],
      },
    );
    final event = inspector.events.single;
    expect(event.phase, NetworkPhase.response);
    expect(event.headers['Authorization'], '[REDACTED]');
    expect(event.url, 'https://example.com/?apiKey=%5BREDACTED%5D&id=1');
    expect(jsonDecode(event.payload!), {
      'nested': [
        {'refreshToken': '[REDACTED]', 'id': 42},
      ],
    });
    inspector.clear();
    expect(inspector.events, isEmpty);
  });

  test(
    'HTTP client preserves response bytes and links request and response',
    () async {
      final inspector = EchoNetworkInspector();
      addTearDown(inspector.dispose);
      const body = '{"token":"response-secret","result":42}';
      final client = InspectorHttpClient(
        inspector,
        MockClient((request) async {
          expect(request.body, '{"password":"request-secret"}');
          return http.Response(
            body,
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.close);
      final response = await client.post(
        Uri.parse('https://example.com/orders'),
        headers: {'content-type': 'application/json'},
        body: '{"password":"request-secret"}',
      );
      expect(response.body, body);
      final [request, result] = inspector.events;
      expect(request.session, result.session);
      expect(request.payload, contains('[REDACTED]'));
      expect(request.payload, isNot(contains('request-secret')));
      expect(result.payload, isNot(contains('response-secret')));
      expect(result.statusCode, 201);
    },
  );

  test('Dio captures successful and failed HTTP responses', () async {
    final inspector = EchoNetworkInspector();
    final dio = Dio()
      ..httpClientAdapter = _DioFixture()
      ..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(inspector.dispose);
    addTearDown(() => dio.close(force: true));
    const base = 'https://example.com';
    final result = await dio.get<Map<String, dynamic>>('$base/ok');
    expect(result.data?['accessToken'], 'private');
    await expectLater(
      dio.get<void>('$base/missing'),
      throwsA(isA<DioException>()),
    );
    expect(inspector.events.map((event) => event.phase), [
      NetworkPhase.request,
      NetworkPhase.response,
      NetworkPhase.request,
      NetworkPhase.error,
    ]);
    expect(inspector.events.last.statusCode, 404);
    expect(inspector.events[1].payload, contains('[REDACTED]'));
  });

  test(
    'WebSocket records both directions and preserves a live connection',
    () async {
      final inspector = EchoNetworkInspector();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(inspector.dispose);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen((message) {
          socket.add(message);
          socket.close(1000);
        });
      });
      final channel = InspectorWebSocketChannel.connect(
        inspector,
        Uri.parse('ws://127.0.0.1:${server.port}'),
      );
      const message = '{"token":"socket-secret","type":"ping"}';
      final received = channel.stream.toList();
      await channel.ready;
      channel.sink.add(message);
      expect(await received, [message]);
      expect(channel.closeCode, 1000);
      final events = inspector.events;
      expect(events.map((event) => event.session).toSet(), hasLength(1));
      expect(events.map((event) => event.phase), [
        NetworkPhase.connecting,
        NetworkPhase.opened,
        NetworkPhase.sent,
        NetworkPhase.received,
        NetworkPhase.closed,
      ]);
      expect(events[3].payload, isNot(contains('socket-secret')));
    },
  );

  test('WebView bridge validates origins and links socket messages', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    void send(String phase, {String origin = 'https://example.com'}) {
      bridge.handleMessage(
        jsonEncode({
          'id': 'main-1',
          'kind': 'socket',
          'phase': phase,
          'label': 'WebSocket',
          'page': '$origin/orders',
          'url': 'wss://example.com/updates?token=secret',
          'payload': '{"password":"secret","event":"order.updated"}',
        }),
      );
    }

    send('received', origin: 'https://example.com.evil.invalid');
    bridge.handleMessage('{malformed');
    send('connecting');
    send('received');
    send('closed');
    final events = inspector.events;
    expect(events, hasLength(3));
    expect(
      events.every((event) => event.source == NetworkSource.webView),
      isTrue,
    );
    expect(events.map((event) => event.session).toSet(), hasLength(1));
    expect(events[1].payload, contains('order.updated'));
    expect(events[1].payload, isNot(contains('secret')));
    expect(events[1].url, isNot(contains('secret')));
    expect(bridge.initializationScript, contains('["https://example.com"]'));
  });

  test('disabled capture provides no WebView script or stored events', () {
    final inspector = EchoNetworkInspector(enabled: false);
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    expect(bridge.initializationScript, isEmpty);
    inspector.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
    );
    expect(inspector.events, isEmpty);
  });

  test('WebView masks authentication headers, form fields, and tokens', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    final base = {
      'id': 'form-1',
      'kind': 'http',
      'client': 'WebView fetch',
      'label': 'POST',
      'page': 'https://example.com/',
      'url': '/auth?token=fixture-query',
    };
    bridge.handleMessage(
      jsonEncode({
        ...base,
        'phase': 'request',
        'headers': {'authorization': 'Bearer fixture-access'},
        'contentType': 'application/x-www-form-urlencoded',
        'payload': 'username=demo&password=fixture-password',
      }),
    );
    bridge.handleMessage(
      jsonEncode({
        ...base,
        'phase': 'response',
        'status': 200,
        'contentType': 'application/json',
        'bodyBytes': 31,
        'payload': '{"accessToken":"fixture-response"}',
      }),
    );
    expect(inspector.events, hasLength(2));
    final [request, response] = inspector.events;
    expect(request.session, response.session);
    expect(request.headers['authorization'], '[REDACTED]');
    expect(request.payload, contains('password=[REDACTED]'));
    expect(response.bodyBytes, 31);
    expect(response.payload, contains('[REDACTED]'));
    expect(encodeEchoTrace(inspector.events), isNot(contains('fixture-')));
  });

  test('formatted trace preserves the redacted export schema', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    inspector.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'POST',
      headers: {'authorization': 'private-header'},
      payload: {'token': 'private-token', 'name': 'Demo'},
    );
    final formatted = encodeEchoTrace(inspector.events, pretty: true);
    expect(formatted, startsWith('{\n  "version": 1,'));
    expect(
      jsonDecode(formatted),
      jsonDecode(encodeEchoTrace(inspector.events)),
    );
    expect(formatted, contains('[REDACTED]'));
    expect(formatted, isNot(contains('private-')));
  });

  testWidgets(
    'inspector stays dark on a light host and exposes share options',
    (tester) async {
      final inspector = EchoNetworkInspector();
      addTearDown(inspector.dispose);
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: EchoNetworkInspectorView(inspector: inspector),
        ),
      );
      final title = tester.element(find.text('ECHO Inspector'));
      expect(Theme.of(title).brightness, Brightness.dark);
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.tap(find.byTooltip('Share capture'));
      await tester.pumpAndSettle();
      expect(find.text('Share JSON text'), findsOneWidget);
      expect(find.text('Share report'), findsOneWidget);
      expect(find.text('Share JSON file'), findsOneWidget);
    },
  );

  testWidgets('inspector filters the timeline and shows details', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector(capturePlainText: true);
    addTearDown(inspector.dispose);
    inspector.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
      uri: Uri.parse('https://example.com/orders'),
    );
    inspector.record(
      session: 2,
      source: NetworkSource.webSocket,
      phase: NetworkPhase.received,
      label: 'WebSocket',
      payload: '{"event":"order.updated"}',
    );
    inspector.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      uri: Uri.parse('https://example.com/orders'),
      statusCode: 404,
      details: 'Order not found',
      headers: {'content-length': '28'},
      payload: '{"error":"Order not found"}',
    );
    inspector.record(
      session: 3,
      source: NetworkSource.webView,
      phase: NetworkPhase.console,
      label: 'log',
      payload: 'Page ready',
    );
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    expect(find.text('ECHO Inspector'), findsOneWidget);
    expect(find.text('GET  /orders'), findsOneWidget);
    expect(find.text('↓ 28 B'), findsOneWidget);
    await tester.tap(find.text('GET  /orders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    expect(find.text('No body preview'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Formatted'), findsNothing);
    expect(find.widgetWithText(Tab, 'Tree'), findsNothing);
    await tester.tap(find.text('Response'));
    await tester.pumpAndSettle();
    expect(find.text('Headers'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Headers'), findsNothing);
    expect(find.widgetWithText(Tab, 'Formatted'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Tree'), findsOneWidget);
    expect(find.textContaining('"error": "Order not found"'), findsOneWidget);
    await tester.tap(find.text('Error'));
    await tester.pumpAndSettle();
    expect(
      find.text('Details: Order not found', findRichText: true),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Traffic'), findsOneWidget);
    expect(find.text('Console'), findsNothing);
    expect(find.text('Page ready'), findsOneWidget);
    expect(find.text('GET  /orders'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'status:4xx method:GET');
    await tester.pumpAndSettle();
    expect(find.text('ECHO Inspector'), findsOneWidget);
    expect(find.text('GET  /orders'), findsOneWidget);
    expect(find.text('WebSocket · Received'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filters'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'source:websocket');
    await tester.pumpAndSettle();
    expect(find.text('GET  /orders'), findsNothing);
    await tester.tap(find.text('WebSocket · Received'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payload'));
    await tester.pumpAndSettle();
    expect(find.textContaining('order.updated'), findsOneWidget);
    await tester.tap(find.text('Tree'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Root'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waterfall'));
    await tester.pumpAndSettle();
    expect(find.text('Capture time'), findsOneWidget);
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('HTTP calls'), findsOneWidget);
    expect(find.text('Success rate'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete all calls'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all calls?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(inspector.events, isNotEmpty);
    await tester.tap(find.byTooltip('Delete all calls'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    expect(inspector.events, isEmpty);
  });
}

class _DioFixture implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"accessToken":"private","id":1}',
    options.uri.path == '/missing' ? 404 : 200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}
