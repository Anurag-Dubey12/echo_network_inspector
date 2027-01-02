import 'dart:async';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void _call(
  EchoNetworkInspector inspector,
  String url, {
  int? status,
  String? answeredBy,
}) {
  final session = inspector.newSession();
  for (final phase in [
    NetworkPhase.request,
    if (status != null) NetworkPhase.response,
  ]) {
    final answered = phase == NetworkPhase.response;
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: phase,
      label: 'GET',
      uri: Uri.parse(answered ? answeredBy ?? url : url),
      statusCode: answered ? status : null,
      elapsed: answered ? const Duration(milliseconds: 120) : null,
    );
  }
}

void main() {
  const alert = ValueKey('echo-inspector-alert');

  test('a filter leaves out whole calls and chosen logs', () async {
    final failures = <NetworkEvent>[];
    final inspector = EchoNetworkInspector(
      onFailure: failures.add,
      filter: EchoCaptureFilter(
        ignoreUrls: ['/health', 'analytics.example.com'],
        ignoreLog: (level, message, tag) => tag == 'Noise',
      ),
    );
    addTearDown(inspector.dispose);

    _call(inspector, 'https://api.example.com/health', status: 500);
    _call(
      inspector,
      'https://analytics.example.com/track',
      status: 200,
      answeredBy: 'https://api.example.com/landing',
    );
    inspector
      ..log('skip', tag: 'Noise')
      ..log('keep', tag: 'Cart');
    // A listed call keeps its result when it ends at an ignored address.
    _call(
      inspector,
      'https://api.example.com/orders',
      status: 200,
      answeredBy: 'https://api.example.com/health',
    );
    await pumpEventQueue();

    expect(failures, isEmpty);
    expect(inspector.entryCount, 1);
    expect(
      inspector.events.map((event) => event.phase),
      [NetworkPhase.console, NetworkPhase.request, NetworkPhase.response],
    );
  });

  test('onLog receives masked logs and ignores its own output', () async {
    final messages = <String?>[];
    late final EchoNetworkInspector inspector;
    inspector = EchoNetworkInspector(
      onLog: (log) {
        messages.add(log.payload);
        inspector.log('from the handler');
      },
    );
    addTearDown(inspector.dispose);

    inspector.log('token: private');
    await pumpEventQueue();

    expect(messages, ['token: [REDACTED]']);
    expect(inspector.events, hasLength(1));
  });

  testWidgets('prints finished calls and own logs once', (tester) async {
    final lines = <String>[];
    final originalPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {};
    runZoned(() {
      final inspector = EchoNetworkInspector(printToConsole: true);
      final stop = inspector.captureAppLogs();
      _call(inspector, 'https://api.example.com/orders?token=x', status: 500);
      inspector.log('Cart loaded', tag: 'Cart');
      debugPrint('already printed');
      stop();
      inspector.dispose();
    },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => lines.add(line),
        ));
    debugPrint = originalPrint;

    expect(lines, hasLength(2));
    expect(lines.first, contains('GET https://api.example.com/orders'));
    expect(lines.first, contains('500 120 ms'));
    expect(lines.first, isNot(contains('token=x')));
    expect(lines.last, contains('Info log (Cart) Cart loaded'));
  });

  Future<EchoInspector> pumpApp(
    WidgetTester tester, {
    EchoAlerts alerts = EchoAlerts.failures,
    bool showOverlayBubble = true,
  }) async {
    final inspector = EchoInspector(
      alerts: alerts,
      showOverlayBubble: showOverlayBubble,
    );
    addTearDown(inspector.dispose);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: inspector.navigatorKey,
        navigatorObservers: [EchoRouteObserver(inspector)],
        routes: {
          '/': (_) => const Scaffold(body: Text('Home')),
          '/cart': (_) => const Scaffold(body: Text('Cart')),
        },
      ),
    );
    await tester.pumpAndSettle();
    return inspector;
  }

  testWidgets('a failure alert opens that call', (tester) async {
    final inspector = await pumpApp(tester);
    _call(inspector, 'https://api.example.com/orders', status: 200);
    await tester.pumpAndSettle();
    expect(find.byKey(alert), findsNothing);

    _call(inspector, 'https://api.example.com/first', status: 404);
    _call(inspector, 'https://api.example.com/second', status: 500);
    await tester.pump();
    await tester.pump();
    expect(find.text('500 · GET  +1 more'), findsOneWidget);
    expect(find.text('api.example.com/second'), findsOneWidget);

    await tester.tap(find.byKey(alert));
    await tester.pumpAndSettle();
    expect(find.text('GET  /second'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);

    // Opening the inspector from the circle closes a pop-up as well.
    inspector.navigatorKey.currentState!.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    _call(inspector, 'https://api.example.com/again', status: 500);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(alert), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('echo-inspector-launcher')));
    await tester.pumpAndSettle();
    expect(find.byKey(alert), findsNothing);

    // No pop-up while the inspector is open, or for those calls afterwards.
    _call(inspector, 'https://api.example.com/third', status: 500);
    await tester.pumpAndSettle();
    expect(find.byKey(alert), findsNothing);
    inspector.navigatorKey.currentState!.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(find.byKey(alert), findsNothing);
  });

  testWidgets('alerts can show every call, close, and time out',
      (tester) async {
    final inspector = await pumpApp(
      tester,
      alerts: EchoAlerts.all,
      showOverlayBubble: false,
    );
    _call(inspector, 'https://api.example.com/orders', status: 200);
    await tester.pump();
    await tester.pump();
    expect(find.text('200 · GET'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(alert), findsNothing);

    inspector.log('Payment failed', level: EchoLogLevel.error, tag: 'Pay');
    await tester.pump();
    await tester.pump();
    expect(find.text('Error log · Pay'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.byKey(alert), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the route observer logs named screens only', (tester) async {
    final inspector = await pumpApp(tester, alerts: EchoAlerts.none);
    final navigator = inspector.navigatorKey.currentState!;
    navigator.pushNamed('/cart');
    await tester.pumpAndSettle();
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await tester.pumpAndSettle();
    navigator.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    expect(
      [for (final event in inspector.events) event.payload],
      ['Opened /', 'Opened /cart', 'Closed /cart'],
    );
    expect(inspector.events.first.details, EchoRouteObserver.tag);
  });
}
