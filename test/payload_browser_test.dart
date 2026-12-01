import 'package:echo_network_inspector/src/presentation/widgets/payload_browser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('JSON tree can reopen branches with selectable values', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            key: PageStorageKey('details'),
            padding: EdgeInsets.all(12),
            child: PayloadBrowser(
              payload:
                  '{"order":{"id":42},"items":[{"name":"Notebook"},{"name":"Pen"}]}',
            ),
          ),
        ),
      ),
    );

    expect(find.widgetWithText(Tab, 'Formatted'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Tree'));
    await tester.pumpAndSettle();
    for (final branch in [
      'order · 1',
      'order · 1',
      'order · 1',
      'Root · 2',
      'Root · 2',
      'order · 1',
    ]) {
      await tester.tap(find.text(branch));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('id  42'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Formatted'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"id": 42'), findsOneWidget);
  });
}
