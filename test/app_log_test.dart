import 'dart:ui';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('logs join flows and mask recognized secrets in exports', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final flow = inspector.createTrace('Checkout');
    inspector.runInTrace(flow, () {
      inspector.log(
        'Exception: token: abc123, url=/a?access_token=def456&page=2 '
        '{"password":"p w \\" d","id":7} Authorization: Bearer ghi789 '
        'sent Bearer jkl012345 ok',
        level: EchoLogLevel.warning,
        tag: 'Cart',
        error: StateError('empty'),
      );
    });
    final event = inspector.events.single;
    expect(event.isAppLog, isTrue);
    expect(event.trace?.id, flow.id);
    for (final secret in ['abc123', 'def456', 'p w', 'ghi789', 'jkl012345']) {
      expect(event.payload, isNot(contains(secret)), reason: secret);
      expect(inspector.payloadForDisplay(event), contains(secret));
    }
    expect(event.payload, contains('&page=2'));
    expect(event.payload, contains('"id":7}'));
    expect(event.payload, contains('Error: Bad state: empty'));
    final restored = decodeEchoTrace(encodeEchoTrace(inspector.events)).single;
    expect(restored.isAppLog, isTrue);
    expect(restored.payload, event.payload);
  });

  test('logs never evict traffic and respect capture settings', () {
    final inspector = EchoNetworkInspector(maxEvents: 3);
    addTearDown(inspector.dispose);
    void message() => inspector.record(
          session: 1,
          source: NetworkSource.webSocket,
          phase: NetworkPhase.sent,
          label: 'WebSocket',
        );
    message();
    for (var i = 0; i < 10; i++) {
      inspector.log('line $i');
    }
    expect(inspector.entryCount, 1);
    expect(inspector.events.where((event) => event.isAppLog), hasLength(3));
    expect(inspector.events.last.payload, 'line 9');
    for (var i = 0; i < 4; i++) {
      message();
    }
    expect(inspector.entryCount, 3);
    expect(inspector.events.where((event) => event.isAppLog), hasLength(3));
    inspector.clear();
    expect(inspector.entryCount, 0);

    final metadata = EchoNetworkInspector(capturePayloads: false);
    final off = EchoNetworkInspector(enabled: false);
    addTearDown(metadata.dispose);
    addTearDown(off.dispose);
    metadata.log('private');
    off.log('private');
    expect(metadata.events.single.payload, isNull);
    expect(off.events, isEmpty);
  });

  test('automatic capture keeps and restores existing handlers', () {
    final originalPrint = debugPrint;
    final originalError = FlutterError.onError;
    final dispatcher = PlatformDispatcher.instance;
    final originalUncaught = dispatcher.onError;
    addTearDown(() {
      debugPrint = originalPrint;
      FlutterError.onError = originalError;
      dispatcher.onError = originalUncaught;
    });
    final printed = <String?>[];
    void appPrint(String? text, {int? wrapWidth}) => printed.add(text);
    void appError(FlutterErrorDetails details) => debugPrint('dump');
    var uncaught = 0;
    bool appUncaught(Object error, StackTrace stack) {
      uncaught++;
      return true;
    }

    debugPrint = appPrint;
    FlutterError.onError = appError;
    dispatcher.onError = appUncaught;

    final inspector =
        EchoInspector(showOverlayBubble: false, captureLogs: true);
    debugPrint('hello');
    FlutterError.reportError(FlutterErrorDetails(exception: 'layout broke'));
    expect(dispatcher.onError!('boom', StackTrace.current), isTrue);

    expect(printed, ['hello', 'dump']);
    expect(uncaught, 1);
    // The error's own console dump is not recorded a second time.
    expect(
      inspector.events.map((event) => event.payload!.split('\n').first),
      ['hello', 'layout broke', 'boom'],
    );
    inspector.dispose();
    expect(debugPrint, appPrint);
    expect(FlutterError.onError, appError);
    expect(dispatcher.onError, appUncaught);
  });

  testWidgets('the floating counter opens logs beside traffic', (tester) async {
    final inspector = EchoInspector();
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      uri: Uri.https('x.test', '/cart'),
      statusCode: 200,
    );
    inspector
      ..log('Cart loaded', tag: 'Checkout')
      ..log('Payment failed', level: EchoLogLevel.error);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: inspector.navigatorKey,
        home: const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 entry'), findsOneWidget);
    expect(find.textContaining('2 logs'), findsOneWidget);
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    expect(find.text('GET  /cart'), findsNothing);
    expect(find.text('Info log · Checkout'), findsOneWidget);
    await tester.tap(find.text('Error log'));
    await tester.pumpAndSettle();
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Payment failed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    inspector.dispose();
  });
}
