import 'dart:io';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Request = ({String path, int status, int milliseconds});

NetworkTrace _checkout(
  EchoNetworkInspector inspector,
  List<_Request> requests,
) {
  final flow = inspector.createTrace('Checkout');
  inspector.runInTrace(flow, () {
    for (final request in requests) {
      final session = inspector.newSession();
      final uri = Uri.parse('https://shop.test${request.path}');
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: 'GET',
        uri: uri,
      );
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'GET',
        uri: uri,
        statusCode: request.status,
        elapsed: Duration(milliseconds: request.milliseconds),
      );
    }
  });
  return flow;
}

const _baseline = [
  (path: '/cart?attempt=1', status: 200, milliseconds: 100),
  (path: '/cart?attempt=2', status: 200, milliseconds: 900),
  (path: '/orders', status: 200, milliseconds: 180),
  (path: '/coupon', status: 200, milliseconds: 100),
];

const _candidate = [
  (path: '/cart?attempt=11', status: 200, milliseconds: 350),
  (path: '/cart?attempt=12', status: 200, milliseconds: 800),
  (path: '/orders', status: 500, milliseconds: 180),
  (path: '/receipt', status: 200, milliseconds: 120),
];

Future<void> _openFileAction(WidgetTester tester, String action) async {
  await tester.runAsync(() async {
    await tester.tap(find.text(action));
    for (var i = 0; i < 100; i++) {
      await tester.pump();
      if (find.text('Imported capture').evaluate().isNotEmpty ||
          find.text('Added: 1').evaluate().isNotEmpty) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('compares two live checkout runs and opens the call diff', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final before = _checkout(inspector, _baseline);
    final after = _checkout(inspector, _candidate);
    await tester.pumpWidget(
      MaterialApp(
          home: EchoNetworkInspectorView(inspector: inspector, flow: before)),
    );

    await tester.tap(find.text('Compare flows'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout · run ${after.id}'));
    await tester.pumpAndSettle();

    expect(find.text('Added: 1'), findsOneWidget);
    expect(find.text('Removed: 1'), findsOneWidget);
    expect(find.text('Failed: 1'), findsOneWidget);
    expect(find.text('Slower: 1'), findsOneWidget);
    expect(find.text('Slower · +250 ms'), findsOneWidget);
    expect(find.text('After: 500 · 180 ms'), findsOneWidget);
    await tester.tap(find.text('Slower · +250 ms'));
    await tester.pumpAndSettle();
    expect(find.text('Compare calls'), findsOneWidget);
  });

  testWidgets(
      'compares a reopened JSON flow with a live flow using the same ID', (
    tester,
  ) async {
    final live = EchoNetworkInspector();
    final saved = EchoNetworkInspector();
    addTearDown(live.dispose);
    addTearDown(saved.dispose);
    final candidate = _checkout(live, _candidate);
    final baseline = _checkout(saved, _baseline);
    expect(candidate.id, baseline.id);

    final temp = Directory.systemTemp.createTempSync('echo-compare-flow-');
    final file = File.fromUri(temp.uri.resolve('baseline-checkout.json'))
      ..writeAsStringSync(encodeEchoTrace(saved.events));
    const picker = MethodChannel('plugins.flutter.io/file_selector');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(picker, (_) async => [file.path]);
    addTearDown(() {
      messenger.setMockMethodCallHandler(picker, null);
      file.deleteSync();
      temp.deleteSync();
    });

    await tester.pumpWidget(
      MaterialApp(
          home: EchoNetworkInspectorView(inspector: live, flow: candidate)),
    );

    // The same file can also be picked directly from the comparison dialog.
    await tester.tap(find.text('Compare flows'));
    await tester.pumpAndSettle();
    await _openFileAction(tester, 'Open JSON capture');
    expect(find.text('baseline-checkout.json · 4 requests'), findsOneWidget);
    expect(find.text('Failed: 0'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Share this flow'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Open capture'));
      for (var i = 0; i < 100; i++) {
        await tester.pump();
        if (find.text('Imported capture').evaluate().isNotEmpty) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Imported capture'), findsOneWidget);
    expect(find.byTooltip('Clear traffic'), findsNothing);
    await tester.tap(find.text('Compare flows'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout · run ${candidate.id}'));
    await tester.pumpAndSettle();

    expect(find.text('baseline-checkout.json · 4 requests'), findsOneWidget);
    expect(find.text('Live capture · 4 requests'), findsOneWidget);
    expect(find.text('Added: 1'), findsOneWidget);
    expect(find.text('Failed: 1'), findsOneWidget);
    expect(find.text('Slower · +250 ms'), findsOneWidget);

    await tester.tap(find.byTooltip('Swap flows'));
    await tester.pumpAndSettle();
    expect(find.text('Failed: 0'), findsOneWidget);
    expect(find.text('Slower · +100 ms'), findsOneWidget);
    expect(live.events, hasLength(8));
  });
}
