import 'dart:convert';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _launcher = ValueKey('echo-inspector-launcher');

void main() {
  void record(EchoNetworkInspector inspector, int status) => inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'GET',
        client: 'Dio',
        uri: Uri.https('api.example.test', '/status/$status'),
        statusCode: status,
        payload: '{"status":$status}',
        contentType: 'application/json',
      );

  Color launcherColor(WidgetTester tester) => tester
      .widget<Material>(find
          .ancestor(of: find.byKey(_launcher), matching: find.byType(Material))
          .first)
      .color!;

  testWidgets('the circle warns about a failure until ECHO is opened',
      (tester) async {
    final inspector = EchoInspector(enabled: true);
    addTearDown(inspector.dispose);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: inspector.navigatorKey,
      home: const Scaffold(),
    ));
    await tester.pumpAndSettle();
    record(inspector, 200);
    await tester.pumpAndSettle();
    final calm = launcherColor(tester);
    expect(find.byIcon(Icons.priority_high), findsNothing);

    record(inspector, 500);
    await tester.pumpAndSettle();
    expect(launcherColor(tester), isNot(calm));
    expect(find.byIcon(Icons.priority_high), findsOneWidget);

    await tester.tap(find.byKey(_launcher));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(launcherColor(tester), calm);
    record(inspector, 200);
    await tester.pumpAndSettle();
    expect(launcherColor(tester), calm);
    record(inspector, 404);
    await tester.pumpAndSettle();
    expect(launcherColor(tester), isNot(calm));
  });

  testWidgets('a paused call is reviewed from the circle and continues edited',
      (tester) async {
    final inspector = EchoInspector(enabled: true);
    addTearDown(inspector.dispose);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: inspector.navigatorKey,
      home: const Scaffold(),
    ));
    final held = inspector.pauseCall(
      stage: EchoPauseStage.request,
      method: 'POST',
      uri: Uri.https('api.example.test', '/orders'),
      headers: const {'x-a': '1'},
      body: '{"id":1}',
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(find.byKey(_launcher));
    await tester.pumpAndSettle();
    expect(find.text('1 call is paused'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    final headers = find.widgetWithText(TextFormField, 'Headers');
    await tester.enterText(headers, 'nonsense');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Write each header as Name: value'), findsOneWidget);
    await tester.enterText(headers, 'x-b: 2:3');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Body'), '{"id":2}');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final decision = await held;
    expect(decision.headers, {'x-a': null, 'x-b': '2:3'});
    expect(jsonDecode(decision.body!), {'id': 2});
    expect(find.textContaining('paused'), findsNothing);
  });

  testWidgets('presets and breakpoints work on a small screen', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    record(inspector, 200);
    await tester.pumpWidget(
        MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)));
    await tester.tap(find.byTooltip('Simulate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Offline'));
    await tester.pumpAndSettle();
    expect(inspector.mocks.network, EchoNetworkPreset.offline);

    await tester.scrollUntilVisible(find.text('Add breakpoint'), 150);
    await tester.tap(find.text('Add breakpoint'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a path or URL'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'URL'), '/orders/*');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('ANY  /orders/*'), findsOneWidget);
    expect(find.text('Pauses request'), findsOneWidget);

    await tester.tap(find.text('Turn all off'));
    await tester.pumpAndSettle();
    expect(inspector.mocks.isActive, isFalse);
    expect(inspector.breakpoints.activeCount, 0);
    expect(inspector.breakpoints.rules, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the light theme applies to every screen', (tester) async {
    addTearDown(() => echoInspectorThemeMode.value = ThemeMode.dark);
    final inspector = EchoInspector(enabled: true, themeMode: ThemeMode.light);
    addTearDown(inspector.dispose);
    record(inspector, 200);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: EchoNetworkInspectorView(inspector: inspector),
    ));
    Brightness shown(Finder finder) =>
        Theme.of(tester.element(finder)).brightness;
    expect(shown(find.text('ECHO Inspector')), Brightness.light);
    await tester.tap(find.text('GET  /status/200'));
    await tester.pumpAndSettle();
    expect(shown(find.text('Mock this call')), Brightness.light);
    echoInspectorThemeMode.value = ThemeMode.dark;
    await tester.pumpAndSettle();
    expect(shown(find.text('Mock this call')), Brightness.dark);
  });
}
