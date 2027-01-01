import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_ui/src/presentation/inspector_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('labels WebView calls and sockets independently', (tester) async {
    final capture = [
      for (final (id, source, protocol, phase, label, platform) in [
        (
          1,
          NetworkSource.webView,
          NetworkProtocol.http,
          NetworkPhase.response,
          'GET',
          null
        ),
        (
          2,
          NetworkSource.webView,
          NetworkProtocol.webSocket,
          NetworkPhase.received,
          'WS',
          null
        ),
        (
          3,
          NetworkSource.webSocket,
          NetworkProtocol.webSocket,
          NetworkPhase.sent,
          'WS',
          NetworkPlatform.web
        ),
      ])
        NetworkEvent(
          id: id,
          session: id,
          time: DateTime.utc(2026),
          source: source,
          protocol: protocol,
          phase: phase,
          label: label,
          url: 'https://example.test/orders',
          platform: platform,
          socketEventName:
              protocol == NetworkProtocol.webSocket ? 'order.updated' : null,
        ),
    ];
    await tester.pumpWidget(MaterialApp(
      home: InspectorWorkspace.snapshot(capture, 'traffic.json'),
    ));
    expect(find.text('[WEB]'), findsOneWidget);
    expect(find.text('[SOCKET]'), findsNWidgets(2));
    expect(find.text('WebView · WebSocket'), findsOneWidget);
    expect(find.text('Sent · order.updated'), findsOneWidget);
    expect(find.text('Received · order.updated'), findsOneWidget);
  });

  testWidgets('reopened JSON preserves the Web label and platform filter',
      (tester) async {
    final events = [
      for (final (id, path, platform) in [
        (1, '/browser', NetworkPlatform.web),
        (2, '/older', null),
      ])
        NetworkEvent(
          id: id,
          session: id,
          time: DateTime.utc(2026),
          source: NetworkSource.http,
          protocol: NetworkProtocol.http,
          phase: NetworkPhase.response,
          label: 'GET',
          url: 'https://example.test$path',
          client: 'Dio',
          platform: platform,
          statusCode: 200,
        ),
    ];
    final capture = decodeEchoTrace(encodeEchoTrace(events));
    expect(capture.first.platform, NetworkPlatform.web);
    expect(capture.last.platform, isNull);
    await tester.pumpWidget(MaterialApp(
        home: InspectorWorkspace.snapshot(capture, 'browser.json')));
    expect(find.text('Dio · Web'), findsOneWidget);
    expect(find.text('[WEB]'), findsOneWidget);
    expect(find.text('[SOCKET]'), findsNothing);
    expect(find.text('GET  /older'), findsOneWidget);

    await tester.enterText(
        find.byType(EditableText), 'platform:web client:dio');
    await tester.pumpAndSettle();
    expect(find.text('GET  /older'), findsNothing);
    await tester.tap(find.text('GET  /browser'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Platform', findRichText: true), findsOneWidget);
    expect(find.textContaining('Web', findRichText: true), findsOneWidget);
  });
}
