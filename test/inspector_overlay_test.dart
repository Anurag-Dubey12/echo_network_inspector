import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('floating launcher counts calls and opens the inspector', (
    tester,
  ) async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final navigatorKey = GlobalKey<NavigatorState>();
    final launcher = find.byKey(const ValueKey('echo-inspector-launcher'));
    Finder count(int total) =>
        find.descendant(of: launcher, matching: find.text('$total'));

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (_, child) => EchoInspectorOverlay(
          inspector: inspector,
          navigatorKey: navigatorKey,
          child: child!,
        ),
        home: const Scaffold(body: Text('Sample')),
      ),
    );
    expect(count(0), findsOneWidget);

    final call = inspector.newSession();
    inspector.record(
      session: call,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'GET',
    );
    await tester.pump();
    expect(count(1), findsOneWidget);

    inspector.record(
      session: call,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      statusCode: 200,
    );
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.webSocket,
      phase: NetworkPhase.received,
      label: 'Socket',
    );
    await tester.pumpAndSettle();
    expect(count(1), findsOneWidget);
    expect(
      find.descendant(of: launcher, matching: find.byType(Icon)),
      findsNothing,
    );
    expect(tester.getSize(launcher), const Size(36, 36));

    final webCall = inspector.newSession();
    inspector.record(
      session: webCall,
      source: NetworkSource.webView,
      protocol: NetworkProtocol.http,
      phase: NetworkPhase.request,
      label: 'POST',
    );
    await tester.pump();
    await tester.pump();
    expect(count(2), findsOneWidget);
    inspector.record(
      session: webCall,
      source: NetworkSource.webView,
      protocol: NetworkProtocol.http,
      phase: NetworkPhase.response,
      label: 'POST',
      statusCode: 500,
    );
    await tester.pumpAndSettle();

    final initialPosition = tester.getCenter(launcher);
    await tester.drag(launcher, const Offset(-160, -100));
    await tester.pump();
    final draggedPosition = tester.getCenter(launcher);
    expect(draggedPosition.dx, lessThan(initialPosition.dx));
    expect(draggedPosition.dy, lessThan(initialPosition.dy));

    await tester.tap(launcher);
    await tester.pumpAndSettle();
    expect(find.text('ECHO Inspector'), findsOneWidget);
    expect(launcher, findsOneWidget);
    expect(tester.getCenter(launcher), draggedPosition);

    await tester.tap(find.text('GET · Response'));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    expect(launcher, findsOneWidget);

    await tester.tap(launcher);
    await tester.pumpAndSettle();
    expect(find.text('ECHO Inspector'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(count(2), findsOneWidget);

    inspector.clear();
    await tester.pumpAndSettle();
    expect(count(0), findsOneWidget);
  });
}
