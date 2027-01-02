import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('open Details and copied reports follow a finishing request', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    const packageInfo = MethodChannel('dev.fluttercommunity.plus/package_info');
    messenger.setMockMethodCallHandler(packageInfo, (_) async => {
      'appName': 'ECHO Sample',
      'packageName': 'example.echo',
      'version': '1.2.3',
      'buildNumber': '7',
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(packageInfo, null);
    });
    final session = inspector.newSession();
    final url = Uri.https('example.test', '/orders');
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
      uri: url,
      headers: {'Authorization': 'Bearer fake-token', 'x-client': 'demo'},
      payload: {'item': 'pending'},
    );
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.tap(find.text('GET  /orders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    expect(find.textContaining('x-client: demo', findRichText: true), findsOneWidget);
    expect(find.textContaining('fake-token', findRichText: true), findsOneWidget);
    expect(find.textContaining('"item": "pending"'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Tree'), findsNothing);
    await tester.tap(find.text('Response'));
    await tester.pumpAndSettle();
    expect(find.text('No body preview'), findsOneWidget);

    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      uri: url,
      statusCode: 500,
      payload: {'item': 'ready'},
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('"item": "ready"'), findsOneWidget);
    expect(find.text('Error'), findsOneWidget);
    for (final action in ['Copy ECHO report', 'Copy payload report']) {
      clipboard = null;
      await tester.tap(find.byTooltip(action));
      await tester.pumpAndSettle();
      expect(clipboard, startsWith('ECHO Inspector\n'));
      expect(clipboard, contains('App name: ECHO Sample'));
      expect(clipboard, contains('Package: example.echo'));
      expect(clipboard, contains('App version: 1.2.3'));
      expect(clipboard, contains('Build number: 7'));
      expect(clipboard, contains('Request'));
      expect(clipboard, contains('Response'));
      expect(clipboard, contains('Status: 500'));
      expect(clipboard, contains('"item": "ready"'));
      expect(clipboard, contains('[REDACTED]'));
      expect(clipboard, isNot(contains('fake-token')));
    }
  });

  testWidgets('share and reopen just one of two same-named Dio flows', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector();
    final dio = Dio()
      ..httpClientAdapter = _DioFixture()
      ..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(inspector.dispose);
    addTearDown(dio.close);

    final checkout = inspector.createTrace('Checkout');
    final otherCheckout = inspector.createTrace('Checkout');
    await tester.runAsync(() async {
      await Future.wait([
        inspector.runInTrace(checkout, () async {
          await dio.get<Object?>('https://example.test/cart');
          await dio.post<Object?>(
            'https://example.test/orders',
            data: {'token': 'fixture-checkout-secret'},
          );
        }),
        inspector.runInTrace(
          otherCheckout,
          () => dio.get<Object?>('https://example.test/other-checkout'),
        ),
        dio.get<Object?>('https://example.test/background'),
      ]);
    });

    final temp = Directory.systemTemp.createTempSync('echo-flow-test-');
    const temporaryDirectory = MethodChannel('plugins.flutter.io/path_provider');
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const picker = MethodChannel('plugins.flutter.io/file_selector');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? sharedPath;
    messenger.setMockMethodCallHandler(temporaryDirectory, (_) async => temp.path);
    messenger.setMockMethodCallHandler(share, (call) async {
      // share_plus 10.0 names the method shareFiles.
      expect(call.method, anyOf('share', 'shareFiles'));
      sharedPath = (call.arguments['paths'] as List).single as String;
      return 'saved';
    });
    messenger.setMockMethodCallHandler(picker, (_) async => [
          sharedPath!.replaceAll('/', Platform.pathSeparator),
        ]);
    addTearDown(() {
      for (final channel in [temporaryDirectory, share, picker]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
      if (sharedPath case final path?) {
        final exported = File(path);
        exported.deleteSync();
        exported.parent.deleteSync();
      }
      temp.deleteSync();
    });

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.enterText(find.byType(EditableText), 'flow:"CheckOut"');
    await tester.pumpAndSettle();
    expect(find.text('GET  /cart'), findsOneWidget);
    expect(find.text('GET  /other-checkout'), findsOneWidget);
    expect(find.text('GET  /background'), findsNothing);

    await tester.tap(find.text('GET  /cart'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('View this flow'));
    await tester.tap(find.text('View this flow'));
    await tester.pumpAndSettle();
    expect(find.text('GET  /other-checkout'), findsNothing);
    expect(find.text('POST  /orders'), findsOneWidget);

    // A search narrows the visible rows, while sharing retains the whole run.
    await tester.enterText(find.byType(EditableText), 'method:POST');
    await tester.pumpAndSettle();
    expect(find.text('GET  /cart'), findsNothing);
    await tester.tap(find.byTooltip('Share this flow'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Share this flow (.json)'));
      for (var i = 0; i < 100 && sharedPath == null; i++) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    final shared = File(sharedPath!).readAsStringSync();
    final captured = decodeEchoTrace(shared);
    expect(captured, hasLength(4));
    expect(captured.map((event) => event.trace?.id), everyElement(checkout.id));
    expect(captured.map((event) => event.phase), [
      NetworkPhase.request,
      NetworkPhase.response,
      NetworkPhase.request,
      NetworkPhase.response,
    ]);
    expect(shared, contains('[REDACTED]'));
    expect(shared, isNot(contains('fixture-checkout-secret')));
    await tester.tap(find.byTooltip('Share this flow'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.text('Open capture'));
      for (var i = 0; i < 100; i++) {
        await tester.pump();
        if (find.text('Imported capture').evaluate().isNotEmpty) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('echo-flow-${checkout.id}.json'), findsOneWidget);
    expect(find.text('GET  /cart'), findsOneWidget);
    expect(find.text('POST  /orders'), findsOneWidget);
    expect(find.text('GET  /other-checkout'), findsNothing);
    expect(find.byTooltip('Clear traffic'), findsNothing);
    expect(inspector.events, hasLength(8));
  });

  test('sensitive previews are separate from stored events', () {
    for (final showValues in [true, false]) {
      final inspector = EchoNetworkInspector(showSensitiveValues: showValues);
      addTearDown(inspector.dispose);
      inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: 'POST',
        headers: {'Authorization': 'Bearer test-only-secret'},
        payload: {'token': 'test-only-secret'},
      );
      final event = inspector.events.single;
      expect(event.headers['Authorization'], '[REDACTED]');
      expect(event.payload, contains('[REDACTED]'));
      final visible = showValues ? 'test-only-secret' : '[REDACTED]';
      expect(inspector.headersForDisplay(event)['Authorization'], contains(visible));
      expect(inspector.payloadForDisplay(event), contains(visible));
      expect(encodeEchoTrace(inspector.events), isNot(contains('test-only-secret')));
      inspector.clear();
      expect(inspector.headersForDisplay(event)['Authorization'], '[REDACTED]');
      expect(inspector.payloadForDisplay(event), contains('[REDACTED]'));
    }
  });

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
    final [request, event] = inspector.events;
    expect(request.session, event.session);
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
      final inspector = EchoNetworkInspector(maxEvents: 5);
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
      final trace = inspector.createTrace('Checkout socket');
      final channel = inspector.runInTrace(
        trace,
        () => InspectorWebSocketChannel.connect(
          inspector,
          Uri.parse('ws://127.0.0.1:${server.port}'),
        ),
      );
      const message = '{"token":"socket-secret","type":"ping"}';
      final received = channel.stream.toList();
      await channel.ready;
      final opened = inspector.events;
      expect(opened.map((event) => event.phase), [
        NetworkPhase.connecting,
        NetworkPhase.opened,
      ]);
      final socketSession = opened.first.session;
      for (var i = 0; i < inspector.maxEvents; i++) {
        final refresh = inspector.createTrace('Background refresh');
        inspector.record(
          session: inspector.newSession(trace: refresh),
          source: NetworkSource.http,
          phase: NetworkPhase.response,
          label: 'GET',
        );
      }
      channel.sink.add(message);
      expect(await received, [message]);
      expect(channel.closeCode, 1000);
      final events = inspector.events
          .where((event) => event.source == NetworkSource.webSocket)
          .toList();
      expect(events.map((event) => event.session), everyElement(socketSession));
      expect(events.map((event) => event.trace), everyElement(same(trace)));
      expect(events.map((event) => event.phase), [
        NetworkPhase.sent,
        NetworkPhase.received,
        NetworkPhase.closed,
      ]);
      expect(events[1].payload, isNot(contains('socket-secret')));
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
    expect(
      encodeEchoTrace(decodeEchoTrace(formatted), pretty: true),
      formatted,
    );
  });

  test('snapshot export and import apply the same event and UTF-8 budgets', () {
    final time = DateTime.utc(2026, 12, 2);
    NetworkEvent event(int id, {String? payload}) => NetworkEvent(
          id: id,
          session: id,
          time: time,
          source: NetworkSource.http,
          protocol: NetworkProtocol.http,
          phase: NetworkPhase.response,
          label: 'GET',
          payload: payload,
        );
    final events = List.generate(20000, event);
    final snapshot = encodeEchoTrace(events);
    expect(decodeEchoTrace(snapshot), hasLength(20000));
    expect(
      () => encodeEchoTrace([...events, event(20000)]),
      throwsFormatException,
    );

    // This fits under the character limit but exceeds the UTF-8 byte limit.
    final body = 'é' * (maxEchoCaptureBytes ~/ 2);
    expect(
      () => encodeEchoTrace([event(1, payload: body)]),
      throwsFormatException,
    );
  });

  test('capture import supports older files and rejects invalid histories', () {
    final request = <String, Object?>{
      'id': 1,
      'session': 1,
      'time': '2026-12-02T12:00:00.123Z',
      'source': 'http',
      'protocol': 'graphQl',
      'phase': 'request',
      'label': 'POST',
      'trace': {'id': 2, 'label': 'Checkout'},
    };
    final response = {
      ...request,
      'id': 2,
      'phase': 'response',
      'statusCode': 200,
      'elapsedUs': 1234,
      'client': 'Dio',
      'bodyBytes': 23,
    };
    String capture(List<Object?> events, {int version = 1}) =>
        jsonEncode({'version': version, 'events': events});

    final restored = decodeEchoTrace(capture([request, response]));
    expect(restored.first.client, isNull);
    expect(restored.first.trace?.label, 'Checkout');
    expect(restored.last.elapsed, const Duration(microseconds: 1234));
    expect(restored.last.bodyBytes, 23);
    expect(restored.last.client, 'Dio');
    expect(
      () => decodeEchoTrace(capture([request], version: 2)),
      throwsFormatException,
    );
    expect(
      () => decodeEchoTrace(capture([request, request])),
      throwsFormatException,
    );
    expect(
      () => decodeEchoTrace(
        capture([
          {
            ...request,
            'headers': {'invalid': 12},
          },
        ]),
      ),
      throwsFormatException,
    );
    expect(() => decodeEchoTrace('{'), throwsFormatException);
  });

  testWidgets('opens a saved capture separately from live traffic', (
    tester,
  ) async {
    final live = EchoNetworkInspector();
    addTearDown(live.dispose);
    live.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      uri: Uri.parse('https://example.com/live'),
      statusCode: 200,
    );
    final saved = EchoNetworkInspector();
    addTearDown(saved.dispose);
    saved.record(
      session: 1,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'POST',
      uri: Uri.parse('https://example.com/saved'),
      statusCode: 404,
    );
    final temp = Directory.systemTemp.createTempSync('echo-capture-test');
    final file = File.fromUri(temp.uri.resolve('saved.json'))
      ..writeAsStringSync(encodeEchoTrace(saved.events));
    addTearDown(() {
      file.deleteSync();
      temp.deleteSync();
    });
    const channel = MethodChannel('plugins.flutter.io/file_selector');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => [file.path]);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: live)),
    );
    await tester.tap(find.byTooltip('Share capture'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Open capture'));
      for (var i = 0; i < 100; i++) {
        await tester.pump();
        if (find.text('Imported capture').evaluate().isNotEmpty) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('saved.json'), findsOneWidget);
    expect(find.text('POST  /saved'), findsOneWidget);
    expect(find.byTooltip('Clear traffic'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'status:4xx');
    await tester.pumpAndSettle();
    expect(find.text('POST  /saved'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('GET  /live'), findsOneWidget);
    expect(live.events, hasLength(1));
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
      expect(find.text('Share HTTP archive (.har)'), findsOneWidget);
    },
  );

  testWidgets('WebView console payload shows arguments and redacts JSON', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector(
      capturePlainText: true,
      sensitiveKeys: {'privateField'},
    );
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    bridge.handleMessage(
      jsonEncode({
        'id': 'console-1',
        'page': 'https://example.com',
        'kind': 'console',
        'phase': 'console',
        'label': 'log',
        'payload': [
          '',
          'Page ready',
          {'orderId': 42, 'privateField': 'private-value'},
          '{"token":"console-secret","state":"connected"}',
        ],
      }),
    );
    final preview = inspector.events.single.payload;
    expect(preview, isNot(contains('private-value')));
    expect(preview, isNot(contains('console-secret')));
    expect(preview, contains('[REDACTED]'));

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.tap(find.text('log · Console'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Payload'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Page ready'), findsOneWidget);
    expect(find.textContaining('"orderId": 42'), findsOneWidget);
    expect(find.textContaining('"state": "connected"'), findsOneWidget);
    expect(find.textContaining('console-secret'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Tree'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('WebView console text is kept and masked when saved', () {
    final inspector = EchoNetworkInspector(maxEvents: 2);
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    void emit(String id, Map<String, Object?> event) => bridge.handleMessage(
          jsonEncode({'id': id, 'page': 'https://example.com/', ...event}),
        );
    emit('call', {
      'kind': 'http',
      'phase': 'response',
      'label': 'GET',
      'url': '/orders',
      'status': 200,
    });
    for (var i = 0; i < 5; i++) {
      emit('log-$i', {
        'kind': 'console',
        'phase': 'console',
        'label': 'error',
        'payload': [
          'password: hunter2',
          [1, 2],
        ],
      });
    }
    // A chatty page cannot push out its own calls.
    expect(inspector.events.first.url, 'https://example.com/orders');
    expect(inspector.events, hasLength(3));
    expect(inspector.entryCount, 1);
    final log = inspector.events.last;
    expect(inspector.payloadForDisplay(log), startsWith('password: hunter2 ['));
    expect(log.payload, startsWith('password: [REDACTED] ['));
    final restored = decodeEchoTrace(encodeEchoTrace(inspector.events)).last;
    expect(restored.payload, log.payload);
  });

  test('WebView records stream messages and pages that fail to open', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
      captureResources: true,
    );
    expect(
      bridge.initializationScript,
      contains('captureResources = true'),
    );
    expect(
      bridge.initializationScript,
      isNot(matches(RegExp('__(ORIGINS|LIMIT|PAYLOADS|RESOURCES)__'))),
    );
    bridge.handleMessage(
      jsonEncode({
        'id': 'event-1',
        'page': 'https://example.com/',
        'kind': 'stream',
        'phase': 'received',
        'label': 'SSE',
        'url': '/prices',
        'details': 'price',
        'payload': '{"value":1}',
      }),
    );
    final message = inspector.events.single;
    expect(message.protocol, NetworkProtocol.serverSentEvents);
    expect(message.details, 'price');
    expect(message.payload, contains('"value": 1'));

    bridge
      ..recordLoadError('https://example.com/?token=private', 'No internet')
      ..recordLoadError(null, 'Not found', statusCode: 404);
    final [_, offline, missing] = inspector.events;
    expect(offline.phase, NetworkPhase.error);
    expect(offline.url, isNot(contains('private')));
    expect(offline.details, 'No internet');
    expect(missing.isFailure, isTrue);
  });

  test(
    'WebView console previews respect text and payload capture settings',
    () {
      for (final capturePayloads in [true, false]) {
        final inspector = EchoNetworkInspector(
          capturePayloads: capturePayloads,
        );
        addTearDown(inspector.dispose);
        final bridge = InspectorWebViewBridge(
          inspector,
          allowedOrigins: {'https://example.com'},
        );
        bridge.handleMessage(
          jsonEncode({
            'id': 'console-2',
            'page': 'https://example.com',
            'kind': 'console',
            'phase': 'console',
            'label': 'info',
            'payload': [
              'private text',
              {'orderId': 42},
              false,
              null,
            ],
          }),
        );
        final event = inspector.events.single;
        expect(event.phase, NetworkPhase.console);
        if (capturePayloads) {
          expect(event.payload, startsWith('private text {'));
          expect(event.payload, contains('"orderId": 42'));
          expect(event.payload, endsWith('} false null'));
        } else {
          expect(event.payload, isNull);
        }
      }
    },
  );

  testWidgets('traffic shows and filters Flutter and WebView socket names', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector(
      capturePayloads: false,
      maxPayloadBytes: 4,
    );
    addTearDown(inspector.dispose);
    inspector.record(
      session: 1,
      source: NetworkSource.webSocket,
      phase: NetworkPhase.sent,
      label: 'WebSocket',
      payload: '{"event":"order.updated.42"}',
    );
    final bridge = InspectorWebViewBridge(
      inspector,
      allowedOrigins: {'https://example.com'},
    );
    bridge.handleMessage(
      jsonEncode({
        'id': 'socket-1',
        'page': 'https://example.com',
        'url': 'wss://example.com/updates',
        'kind': 'socket',
        'phase': 'received',
        'label': 'WebSocket',
        'socketEventFields': {'event': 'server.order.updated.42'},
      }),
    );
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );

    Future<void> search(String value) async {
      await tester.enterText(find.byType(EditableText), value);
      await tester.pumpAndSettle();
    }

    expect(
      inspector.events.map((event) => event.payload),
      everyElement(isNull),
    );
    final restored = decodeEchoTrace(encodeEchoTrace(inspector.events));
    expect(restored.map((event) => event.socketEventName), [
      'order.updated.42',
      'server.order.updated.42',
    ]);
    final sent = find.text('Sent · order.updated.42');
    final received = find.text('Received · server.order.updated.42');
    await search('event:ORDER.UPDATED');
    expect(sent, findsOneWidget);
    expect(received, findsOneWidget);
    expect(find.text('WebView · WebSocket'), findsOneWidget);

    await search('source:webview event:order.updated phase:received');
    expect(sent, findsNothing);
    expect(received, findsOneWidget);

    await search('source:websocket event:order.updated phase:sent');
    expect(sent, findsOneWidget);
    expect(received, findsNothing);
  });

  testWidgets('inspector filters the timeline and shows details', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector(capturePlainText: true);
    addTearDown(inspector.dispose);
    final orderMessage = List.filled(10, 'Sample order details').join(' ');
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
      session: 2,
      source: NetworkSource.webSocket,
      phase: NetworkPhase.sent,
      label: 'WebSocket',
      payload: '{"event":"order.requested","message":"$orderMessage"}',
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
    expect(find.widgetWithText(Tab, 'Formatted'), findsNothing);
    expect(find.widgetWithText(Tab, 'Tree'), findsNothing);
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
    expect(find.text('Received · order.updated'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filters'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'source:websocket');
    await tester.pumpAndSettle();
    expect(find.text('GET  /orders'), findsNothing);
    await tester.tap(find.text('Received · order.updated'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payload'));
    await tester.pumpAndSettle();
    expect(find.textContaining('order.updated'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Tree'), findsNothing);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compare event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sent · order.requested'));
    await tester.pumpAndSettle();
    expect(find.text('Compare traffic'), findsOneWidget);
    expect(find.text('Captured value'), findsOneWidget);
    expect(find.textContaining('order.requested'), findsOneWidget);
    expect(find.text('Show less'), findsNothing);
    final showFullValues = find.text('Show full values');
    await tester.ensureVisible(showFullValues);
    await tester.tap(showFullValues);
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(
      tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .any((widget) => widget.data?.contains(orderMessage) ?? false),
      isTrue,
    );
    await tester.tap(find.byTooltip('Swap entries'));
    await tester.pumpAndSettle();
    expect(find.textContaining('order.updated'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waterfall'));
    await tester.pumpAndSettle();
    expect(find.text('Capture time'), findsOneWidget);
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('HTTP calls'), findsOneWidget);
    expect(find.text('Success rate'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear traffic'));
    await tester.pumpAndSettle();
    expect(find.text('Clear captured traffic?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(inspector.events, isNotEmpty);
    await tester.tap(find.byTooltip('Clear traffic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all'));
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
  ) async =>
      ResponseBody.fromString(
        '{"accessToken":"private","id":1}',
        options.uri.path == '/missing' ? 404 : 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
