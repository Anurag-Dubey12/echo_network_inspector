import 'package:echo_network_inspector_example/main.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sample exposes Flutter checks and opens the timeline', (
    tester,
  ) async {
    await tester.pumpWidget(const EchoSampleApp(startSocketOnLaunch: false));

    expect(find.text('Dio POST'), findsOneWidget);
    expect(find.text('Dio 404'), findsOneWidget);
    expect(find.text('Run checkout'), findsOneWidget);
    expect(find.text('Run HTTP'), findsOneWidget);
    await tester.tap(find.text('HTTP requests'));
    await tester.pumpAndSettle();
    expect(find.text('package:http GET'), findsOneWidget);
    expect(find.text('package:http GET 404'), findsOneWidget);
    await tester.tap(find.text('HTTP requests'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Live socket'), 180);
    expect(find.text('Live socket'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('echo-inspector-launcher')));
    await tester.pumpAndSettle();
    expect(find.text('No network activity captured'), findsOneWidget);
  });

  testWidgets('package:http and Dio requests appear in ECHO', (tester) async {
    await tester.pumpWidget(const EchoSampleApp(startSocketOnLaunch: false));

    Future<void> run(String label) async {
      final check = find.widgetWithText(ListTile, label);
      await tester.tap(find.descendant(of: check, matching: find.text('Run')));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('HTTP requests'));
    await tester.pumpAndSettle();
    await run('package:http GET');
    await tester.tap(find.text('HTTP requests'));
    await tester.pumpAndSettle();
    await run('Dio 404');

    await tester.tap(find.byKey(const ValueKey('echo-inspector-launcher')));
    await tester.pumpAndSettle();
    expect(find.text('GET  /posts/1'), findsOneWidget);
    expect(find.text('GET  /posts/99999999'), findsOneWidget);
  });
}
