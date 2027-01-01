import 'package:dio/dio.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a captured call becomes a mock that the app receives',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));
    inspector.mocks.add(EchoMock(url: '/orders', body: {'id': 42}));
    const url = 'https://api.example.test/orders';
    await tester.runAsync(() => dio.get<Object?>(url));
    inspector.mocks.clear();

    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    expect(find.text('[MOCK]'), findsOneWidget);
    await tester.tap(find.text('GET  /orders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mock this call'));
    await tester.pumpAndSettle();
    expect(find.text('api.example.test/orders'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Status'), '900');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 100 to 599'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Status'), '202');
    final body = find.widgetWithText(TextFormField, 'Response body');
    await tester.scrollUntilVisible(body, 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.enterText(body, '{"id": 7}');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Mock active for matching calls'), findsOneWidget);

    final response = await tester.runAsync(() => dio.get<Object?>(url));
    expect(response!.statusCode, 202);
    expect(response.data, {'id': 7});

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Simulate (1 active)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Remove mock'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(inspector.mocks.activeCount, 0);
    await tester.tap(find.byTooltip('Remove mock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No mocks yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick filters edit the query and cURL copies stay redacted',
      (tester) async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    for (final (path, status) in [('/fine', 200), ('/broken', 500)]) {
      final session = inspector.newSession();
      for (final phase in [NetworkPhase.request, NetworkPhase.response]) {
        inspector.record(
          session: session,
          source: NetworkSource.http,
          phase: phase,
          label: 'GET',
          client: 'Dio',
          uri: Uri.https('api.example.test', path),
          headers: {'Authorization': 'Bearer secret'},
          statusCode: phase == NetworkPhase.response ? status : null,
        );
      }
    }
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.enterText(find.byType(EditableText), 'GET');
    await tester.tap(find.text('Errors'));
    await tester.pumpAndSettle();
    expect(find.text('GET status:error'), findsOneWidget);
    expect(find.text('GET  /fine'), findsNothing);
    await tester.tap(find.text('GET  /broken'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy cURL'));
    await tester.pumpAndSettle();
    expect(copied, startsWith("curl -X 'GET'"));
    expect(copied, contains('[REDACTED]'));
    expect(copied, isNot(contains('secret')));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Errors'));
    await tester.pumpAndSettle();
    expect(find.text('GET  /fine'), findsOneWidget);
  });
}
