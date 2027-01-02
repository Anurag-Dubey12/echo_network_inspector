import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigator attachment follows remounts and can be disposed', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    final inspector = EchoInspector(showOverlayBubble: true, navigatorKey: key);
    expect(inspector.navigatorKey, same(key));
    final launcher = find.byKey(const ValueKey('echo-inspector-launcher'));

    Widget app() => MaterialApp(
          navigatorKey: key,
          home: const Scaffold(body: Text('Sample')),
        );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(launcher.hitTestable(), findsOneWidget);
    final center = tester.getCenter(launcher);
    final size = tester.getSize(find.byType(Scaffold));
    expect(center.dy, closeTo(size.height / 2, 1));
    expect(center.dx, greaterThan(size.width * .9));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(launcher, findsNothing);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(launcher.hitTestable(), findsOneWidget);

    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      statusCode: 200,
    );
    await tester.pumpAndSettle();
    await tester.tap(launcher);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('HTTP calls'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(launcher.hitTestable(), findsOneWidget);
    inspector.dispose();
    await tester.pumpAndSettle();
    expect(launcher, findsNothing);
  });

  testWidgets('hiding the bubble keeps capture and manual access available', (
    tester,
  ) async {
    final inspector = EchoInspector(showOverlayBubble: false);
    addTearDown(inspector.dispose);
    final launcher = find.byKey(const ValueKey('echo-inspector-launcher'));

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: inspector.navigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEchoNetworkInspector(context, inspector),
              child: const Text('Open manually'),
            ),
          ),
        ),
      ),
    );
    expect(launcher, findsNothing);

    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      statusCode: 200,
    );
    await tester.pumpAndSettle();

    expect(inspector.events, hasLength(1));
    expect(launcher, findsNothing);
    await tester.tap(find.text('Open manually'));
    await tester.pumpAndSettle();
    expect(find.text('GET · Response'), findsOneWidget);
    expect(launcher, findsNothing);
  });

  testWidgets(
    'long press opens Statistics and can clear traffic with confirmation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final inspector = EchoInspector();
      addTearDown(inspector.dispose);
      final launcher = find.byKey(const ValueKey('echo-inspector-launcher'));
      inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'GET',
        statusCode: 200,
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: inspector.navigatorKey,
          home: const Scaffold(body: Text('Sample')),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> holdLauncher() async {
        await tester.longPress(launcher);
        await tester.pumpAndSettle();
      }

      final statistics = find.byTooltip('Statistics');
      final clear = find.byTooltip('Clear traffic').hitTestable();
      final close = find.byTooltip('Close shortcuts');
      final anchor = tester.getCenter(launcher);
      await holdLauncher();
      expect(tester.getCenter(close), anchor);
      expect(tester.getCenter(statistics).dy, lessThan(anchor.dy));
      expect(tester.getCenter(clear).dx, lessThan(anchor.dx));

      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(statistics, findsNothing);
      expect(tester.getCenter(launcher), anchor);

      await tester.drag(launcher, const Offset(-600, -900));
      await tester.pumpAndSettle();
      final moved = tester.getCenter(launcher);
      await holdLauncher();
      expect(tester.getCenter(close), moved);
      expect(tester.getCenter(statistics).dy, greaterThan(moved.dy));
      expect(tester.getCenter(clear).dx, greaterThan(moved.dx));
      await tester.tap(statistics);
      await tester.pumpAndSettle();
      expect(find.text('HTTP calls'), findsOneWidget);

      await tester.ensureVisible(find.text('Traffic'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Traffic'));
      await tester.pumpAndSettle();
      expect(find.text('GET · Response'), findsOneWidget);
      await holdLauncher();
      await tester.tap(statistics);
      await tester.pumpAndSettle();
      expect(find.text('HTTP calls'), findsOneWidget);

      await tester.tap(find.byTooltip('Search syntax'));
      await tester.pumpAndSettle();
      expect(find.text('Search filters'), findsOneWidget);
      expect(find.text('event:order.updated phase:received'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await holdLauncher();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('Clear captured traffic?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(inspector.events, hasLength(1));

      await holdLauncher();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(inspector.events, isEmpty);
      expect(find.text('No network activity captured'), findsOneWidget);
    },
  );

  testWidgets(
    'floating launcher counts retained traffic and opens the inspector',
    (tester) async {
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
      final material = tester.widget<Material>(
        find.ancestor(of: launcher, matching: find.byType(Material)).first,
      );
      expect(material.color, const Color(0xff57d7c3));
      expect(tester.widget<Text>(count(0)).style?.color, const Color(0xff08332e));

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
      expect(count(2), findsOneWidget);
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
      await tester.pumpAndSettle();
      expect(count(3), findsOneWidget);
      inspector.record(
        session: webCall,
        source: NetworkSource.webView,
        protocol: NetworkProtocol.http,
        phase: NetworkPhase.response,
        label: 'POST',
        statusCode: 500,
      );
      await tester.pumpAndSettle();
      expect(count(3), findsOneWidget);

      inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.webView,
        protocol: NetworkProtocol.webSocket,
        phase: NetworkPhase.sent,
        label: 'WebSocket',
        payload: {'event': 'order.updated'},
      );
      inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.webView,
        phase: NetworkPhase.console,
        label: 'Info',
      );
      await tester.pumpAndSettle();
      // Console lines are listed but are not calls.
      expect(count(4), findsOneWidget);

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
      expect(count(4), findsOneWidget);

      inspector.clear();
      await tester.pumpAndSettle();
      expect(count(0), findsOneWidget);
    },
  );
}
