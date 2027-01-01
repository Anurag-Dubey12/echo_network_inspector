import 'dart:async';
import 'dart:convert';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String jwt(Map<String, Object?> claims) => [
      for (final part in [
        {'alg': 'HS256'},
        claims,
      ])
        base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', ''),
      'signature',
    ].join('.');

void call(EchoNetworkInspector inspector, String path, {String? token}) {
  final session = inspector.beginCaptureSession().id;
  final uri = Uri.parse('https://api.test$path');
  inspector
    ..record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
      client: 'Dio',
      uri: uri,
      headers: {if (token != null) 'authorization': 'Bearer $token'},
    )
    ..record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      client: 'Dio',
      uri: uri,
      statusCode: 500,
      elapsed: const Duration(seconds: 2),
    );
}

void main() {
  Future<EchoInspector> start(WidgetTester tester, {Widget? home}) async {
    final inspector = EchoInspector(enabled: true);
    addTearDown(inspector.dispose);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: inspector.navigatorKey,
      routes: {
        '/': (_) => home ?? const Scaffold(body: Text('Home')),
        '/orders': (_) => const Scaffold(body: Text('Orders')),
      },
    ));
    await tester.pump();
    return inspector;
  }

  Future<void> openEcho(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Open ECHO Inspector'));
    await tester.pumpAndSettle();
  }

  testWidgets('stores the screen that started each call', (tester) async {
    final inspector = await start(tester);
    final navigator = inspector.navigatorKey.currentState!;
    call(inspector, '/home');
    unawaited(navigator.pushNamed('/orders'));
    // A call from initState runs before the next frame.
    call(inspector, '/early');
    await tester.pumpAndSettle();
    unawaited(showDialog<void>(
      context: navigator.context,
      builder: (_) => const AlertDialog(content: Text('Dialog')),
    ));
    await tester.pumpAndSettle();
    call(inspector, '/dialog');
    inspector.screenName = '/tab?token=1';
    call(inspector, '/tab');

    final requests = [
      for (final event in inspector.events)
        if (event.phase == NetworkPhase.request) event.screen,
    ];
    expect(requests, ['/', '/orders', '/orders', '/tab']);
    expect(
        decodeEchoTrace(encodeEchoTrace(inspector.events)).first.screen, '/');
  });

  testWidgets('filters by screen and lists problems', (tester) async {
    final inspector = await start(tester);
    call(inspector, '/a/1');
    call(inspector, '/a/2');
    inspector.screenName = '/orders';
    call(inspector, '/b');
    await tester.pump();
    await openEcho(tester);

    await tester.tap(find.byTooltip('Filter by screen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('/orders').last);
    await tester.pumpAndSettle();
    expect(find.text('screen:"/orders"'), findsOneWidget);
    expect(find.text('GET  /b'), findsOneWidget);
    expect(find.text('GET  /a/1'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.tap(find.text('Problems'));
    await tester.pumpAndSettle();
    expect(find.text('Keeps failing · 2 of 2 calls failed'), findsOneWidget);
    await tester.tap(find.text('Keeps failing · 2 of 2 calls failed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GET  /a/2').last);
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
  });

  testWidgets('decodes a token on screen and keeps it out of exports',
      (tester) async {
    final inspector = await start(tester);
    final token = jwt({'sub': 'user-7', 'exp': 1700000000});
    call(inspector, '/me', token: token);
    await tester.pump();
    await openEcho(tester);
    await tester.tap(find.text('GET  /me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View token'));
    await tester.pumpAndSettle();
    expect(find.textContaining('user-7'), findsOneWidget);
    expect(find.textContaining('Expired'), findsOneWidget);
    expect(encodeEchoTrace(inspector.events), isNot(contains(token)));
  });

  testWidgets('sends the app a simulated WebSocket message', (tester) async {
    final inspector = await start(tester);
    final received = <Object>[];
    final close = inspector.sockets.register(EchoSocketConnection(
      session: 1,
      url: 'wss://live.test/feed',
      deliver: received.add,
    ));
    await openEcho(tester);
    await tester.tap(find.byTooltip('Simulate'));
    await tester.pumpAndSettle();
    final row = find.text('wss://live.test/feed');
    await tester.scrollUntilVisible(row, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '{"event":"fake"}');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(received, ['{"event":"fake"}']);

    close();
    await tester.pumpAndSettle();
    expect(row, findsNothing);
  });

  testWidgets('opens a bug report from the circle', (tester) async {
    await start(tester);
    await tester.longPress(find.bySemanticsLabel('Open ECHO Inspector'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Report a bug'));
    await tester.pumpAndSettle();
    expect(find.text('What happened?'), findsOneWidget);
  });

  test('track records an SDK call and keeps its outcome', () async {
    final inspector = EchoNetworkInspector(enabled: true);
    addTearDown(inspector.dispose);
    final result = await inspector.track(
      'Upload avatar',
      () async => 42,
      request: {'size': 3},
      describe: (value) => throw StateError('bad description'),
    );
    expect(result, 42);
    await expectLater(
      inspector.track<void>('Pay', () async => throw StateError('declined')),
      throwsStateError,
    );
    expect([
      for (final event in inspector.events) event.phase
    ], [
      NetworkPhase.request,
      NetworkPhase.response,
      NetworkPhase.request,
      NetworkPhase.error,
    ]);
  });
}
