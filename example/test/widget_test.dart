import 'package:alice/alice.dart';
import 'package:echo_network_inspector_example/demo/alice_redacting_storage.dart';
import 'package:echo_network_inspector_example/main.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Alice stores masked headers and nested JSON fields', () {
    final storage = AliceRedactingStorage();
    storage.addCall(
      AliceHttpCall(1)
        ..request = (AliceHttpRequest()
          ..headers = {'Authorization': 'demo', 'Accept': 'application/json'}
          ..body = {
            'nested': [
              {'password': 'demo', 'visible': true},
            ],
          }),
    );
    storage.addResponse(
      AliceHttpResponse()
        ..headers = {'Set-Cookie': 'session=demo'}
        ..body = '{"token":"demo"}',
      1,
    );

    final call = storage.getCalls().single;
    expect(call.request?.headers, {
      'Authorization': '[REDACTED]',
      'Accept': 'application/json',
    });
    expect(call.request?.body, {
      'nested': [
        {'password': '[REDACTED]', 'visible': true},
      ],
    });
    expect(call.response?.headers, {'Set-Cookie': '[REDACTED]'});
    expect(call.response?.body, '{"token":"[REDACTED]"}');
  });

  testWidgets('sample exposes Flutter checks and opens the timeline', (
    tester,
  ) async {
    await tester.pumpWidget(const EchoSampleApp());

    expect(find.text('Dio POST'), findsOneWidget);
    expect(find.text('Dio 404'), findsOneWidget);
    expect(find.text('WebSocket echo'), findsOneWidget);
    expect(find.text('Run HTTP'), findsOneWidget);
    await tester.tap(find.text('HTTP requests'));
    await tester.pumpAndSettle();
    expect(find.text('package:http GET'), findsOneWidget);
    expect(find.text('package:http GET 404'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('echo-inspector-launcher')));
    await tester.pumpAndSettle();
    expect(find.text('No network activity captured'), findsOneWidget);
  });

  testWidgets('the same HTTP checks appear in Alice and ECHO', (tester) async {
    await tester.pumpWidget(const EchoSampleApp());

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

    await tester.tap(find.text('Open Alice'));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('/posts/1'), findsOneWidget);
    expect(find.text('/posts/99999999'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('echo-inspector-launcher')));
    await tester.pumpAndSettle();
    expect(find.text('GET  /posts/1'), findsOneWidget);
    expect(find.text('GET  /posts/99999999'), findsOneWidget);
  });
}
