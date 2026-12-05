import 'dart:io';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:echo_inspector_core/history_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'live call details confirm a replay that can change server state',
    (tester) async {
      final replayed = <EchoReplayRequest>[];
      final inspector = EchoNetworkInspector(
        allowReplayMutations: true,
        replayHandler: (request) async => replayed.add(request),
      );
      addTearDown(inspector.dispose);
      final session = inspector.newSession();
      _request(inspector, session, method: 'POST', body: {'order': 42});
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'POST',
        statusCode: 200,
        uri: Uri.https('example.test', '/orders'),
      );
      await tester.pumpWidget(
        MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
      );
      await tester.tap(find.text('POST  /orders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send again'));
      await tester.pumpAndSettle();
      expect(replayed, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Send again'));
      await tester.pumpAndSettle();
      expect(replayed.single.method, 'POST');
    },
  );

  test('replay routes a reconstructed request through app transport', () async {
    final sent = <EchoReplayRequest>[];
    final inspector = EchoNetworkInspector(
      replayHandler: (request) async => sent.add(request),
    );
    addTearDown(inspector.dispose);
    final session = inspector.newSession();
    _request(
      inspector,
      session,
      headers: {'Authorization': 'Bearer hidden', 'Accept': 'application/json'},
    );
    final request = inspector.events.single;
    expect(inspector.prepareReplay(request), isNull);
    _response(inspector, session);
    await inspector.replay(request);
    expect(sent.single.uri.path, '/orders');
    expect(sent.single.headers, {'accept': 'application/json'});
    inspector.clear();
    await expectLater(inspector.replay(request), throwsStateError);
  });

  test('mutations need explicit opt-in and complete redaction-free JSON', () {
    final inspector = EchoNetworkInspector(replayHandler: (_) async {});
    final optedIn = EchoNetworkInspector(
      replayHandler: (_) async {},
      allowReplayMutations: true,
    );
    addTearDown(inspector.dispose);
    addTearDown(optedIn.dispose);
    for (final item in [inspector, optedIn]) {
      final session = item.newSession();
      _request(item, session, method: 'POST', body: {'order': 42});
      _response(item, session);
    }
    expect(inspector.prepareReplay(inspector.events.first), isNull);
    expect(
      optedIn.prepareReplay(optedIn.events.first)?.jsonBody,
      contains('"order": 42'),
    );

    final session = optedIn.newSession();
    _request(optedIn, session, method: 'POST', body: {'token': 'private'});
    _response(optedIn, session);
    expect(optedIn.prepareReplay(optedIn.events[2]), isNull);
  });

  test(
    'file history restores only completed calls with current redaction',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'echo-history-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = FileEchoHistoryStore(
        File('${directory.path}${Platform.pathSeparator}echo.json'),
      );
      final first = EchoNetworkInspector();
      addTearDown(first.dispose);
      await first.attachHistory(store);
      final done = first.newSession();
      _request(
        first,
        done,
        method: 'POST',
        body: {'token': 'secret', 'order': 42},
      );
      _response(first, done);
      _request(first, first.newSession(), path: '/pending');
      await first.flushHistory();
      expect(await store.read(), isNot(contains('secret')));

      final restored = EchoNetworkInspector(
        sensitiveKeys: {'order'},
        replayHandler: (_) async {},
        allowReplayMutations: true,
      );
      addTearDown(restored.dispose);
      await restored.attachHistory(store);
      final [request, response] = restored.events;
      expect(request.session, response.session);
      expect(
        request.time.millisecondsSinceEpoch,
        first.events.first.time.millisecondsSinceEpoch,
      );
      expect(request.payload, isNot(contains('42')));
      expect(restored.prepareReplay(request), isNull);
      expect(restored.newSession(), greaterThan(first.events[1].id));

      restored.clear();
      await restored.flushHistory();
      final reopened = EchoNetworkInspector();
      addTearDown(reopened.dispose);
      await reopened.attachHistory(store);
      expect(reopened.events, isEmpty);
    },
  );
}

void _request(
  EchoNetworkInspector inspector,
  int session, {
  String method = 'GET',
  String path = '/orders',
  Map<String, Object?> headers = const {},
  Map<String, Object?>? body,
}) =>
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: method,
      uri: Uri.https('example.test', path),
      bodyBytes: body == null ? 0 : null,
      headers: {
        ...headers,
        if (body != null) 'content-type': 'application/json'
      },
      payload: body,
    );

void _response(EchoNetworkInspector inspector, int session) => inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      statusCode: 200,
    );
