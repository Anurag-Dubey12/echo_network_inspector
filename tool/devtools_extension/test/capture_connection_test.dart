import 'dart:convert';

import 'package:echo_devtools_extension/capture_connection.dart';
import 'package:echo_devtools_extension/echo_devtools_view.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late EchoNetworkInspector app;
  late String source;
  setUp(() {
    app = EchoNetworkInspector(enabled: true);
    source = 'first run';
  });

  void record(String path) => app.record(
    session: app.newSession(),
    source: NetworkSource.http,
    phase: NetworkPhase.response,
    label: 'GET',
    uri: Uri.https('example.test', path),
    statusCode: 200,
  );

  // Sends one event per reply, which also exercises paging.
  Future<Map<String, dynamic>?> call(
    String method,
    Map<String, String> args,
  ) async {
    if (method.endsWith('clear')) {
      app.clear();
      return {'ok': true};
    }
    final since = args['source'] == source ? int.parse(args['since']!) : -1;
    return jsonDecode(
          jsonEncode({
            'attached': true,
            'source': source,
            'ids': [for (final event in app.events) event.id],
            'dropped': app.droppedEntries,
            'capture': encodeEchoTrace(
              app.events.where((event) => event.id > since).take(1),
            ),
          }),
        )
        as Map<String, dynamic>;
  }

  test('follows new, evicted, cleared, and restarted captures', () async {
    final connection = CaptureConnection(call);
    addTearDown(connection.dispose);
    List<String?> urls() => [
      for (final event in connection.capture.events) Uri.parse(event.url!).path,
    ];

    record('/one');
    record('/two');
    await connection.sync();
    expect(urls(), ['/one', '/two']);
    expect(connection.problem.value, isNull);

    record('/three');
    await connection.sync();
    expect(urls(), ['/one', '/two', '/three']);

    await connection.capture.onClear();
    expect(urls(), isEmpty);

    record('/four');
    await connection.sync();
    expect(urls(), ['/four']);

    app = EchoNetworkInspector(enabled: true);
    source = 'second run';
    record('/five');
    await connection.sync();
    expect(urls(), ['/five']);
  });

  testWidgets('shows copied traffic and a lost connection', (tester) async {
    var online = true;
    final connection = CaptureConnection(
      (method, args) => online ? call(method, args) : throw StateError('gone'),
    );
    addTearDown(connection.dispose);
    record('/orders');
    await connection.sync();
    await tester.pumpWidget(EchoDevToolsView(connection));
    await tester.pumpAndSettle();
    expect(find.textContaining('/orders'), findsWidgets);

    online = false;
    await connection.sync();
    await tester.pumpAndSettle();
    expect(find.textContaining('Waiting for ECHO'), findsOneWidget);
    expect(find.textContaining('/orders'), findsWidgets);
  });
}
