import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:echo_inspector_ui/src/presentation/enums/login_outcome.dart';
import 'package:echo_inspector_ui/src/presentation/models/api_change.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:echo_inspector_ui/src/presentation/models/login_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late EchoNetworkInspector inspector;
  setUp(() => inspector = EchoNetworkInspector(enabled: true));
  tearDown(() => inspector.dispose());

  final start = DateTime(2030);
  void call(
    String path, {
    String method = 'GET',
    int status = 200,
    Object? body,
    double at = 0,
    int ms = 100,
  }) {
    final session = inspector.newSession();
    final time = start.add(Duration(milliseconds: (at * 1000).round()));
    final uri = Uri.parse('https://api.test$path');
    inspector
      ..record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: method,
        uri: uri,
        time: time,
      )
      ..record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: method,
        uri: uri,
        statusCode: status,
        time: time.add(Duration(milliseconds: ms)),
        payload: body == null ? null : jsonEncode(body),
        contentType: 'application/json',
      );
  }

  List<InspectionEntry> entries() => buildInspectionEntries(inspector.events);
  List<LoginOutcome> outcomes() =>
      [for (final flow in findLoginFlows(entries())) flow.outcome];

  group('API changes', () {
    List<String> changes() => [
          for (final change in findApiChanges(entries())) ...change.changes,
        ];

    test('reports missing, retyped, and null fields once', () {
      for (final id in [1, 2]) {
        call('/orders/$id', body: {
          'id': id,
          'total': 5,
          'user': {'name': 'A'},
          'items': [
            {'sku': 'a', 'note': 'x'},
            {'sku': 'b'},
          ],
        });
      }
      expect(changes(), isEmpty);
      for (final id in [3, 4]) {
        call('/orders/$id', body: {
          'id': id,
          'total': '5',
          'user': null,
          'items': [
            {'note': 'x'},
          ],
          'extra': 1,
        });
      }
      expect(changes(), [
        'total was a number, now text',
        'user is null',
        'items[].sku is missing',
      ]);
    });

    test('stays quiet about normal variation', () {
      call('/a', body: {'n': 1, 'optional': 'x', 'list': <Object>[]});
      call('/a', body: {'n': 1.5});
      call('/a', body: {'n': null});
      call('/b', body: {'token': 'x'});
      call('/b', body: {'token': 5});
      call('/map', body: {
        '12': {'a': 1}
      });
      call('/map', body: <String, Object?>{});
      call('/map', body: <String, Object?>{});
      call('/a?fields=n', body: {'n': 'text'});
      call('/a', status: 500, body: {'n': true});
      expect(
        findApiChanges(entries()).where((c) => !c.endpoint.endsWith('/a')),
        isEmpty,
      );
    });
  });

  group('login flows', () {
    test('groups the rejected call, refresh, and retry', () {
      call('/orders', status: 401);
      call('/cart', status: 401, at: .05);
      call('/auth/refresh', method: 'POST', at: .3);
      call('/orders', at: .5);
      call('/cart', at: .5);
      call('/other', at: .6);
      final flow = findLoginFlows(entries()).single;
      expect(flow.outcome, LoginOutcome.recovered);
      expect(flow.rejected, hasLength(2));
      expect(flow.retries, hasLength(2));
    });

    test('tells apart each bad ending', () {
      call('/a', status: 401);
      call('/oauth/token', method: 'POST', status: 400, at: 1);
      call('/b', status: 401, at: 100);
      call('/login', method: 'POST', status: 401, at: 200);
      call('/c', status: 401, at: 300);
      call('/refresh-token', method: 'POST', at: 301);
      call('/c', status: 401, at: 302);
      expect(outcomes(), [
        LoginOutcome.refreshFailed,
        LoginOutcome.notRefreshed,
        LoginOutcome.stillRejected,
      ]);
      expect(findRefreshLoop(entries()), isEmpty);
    });

    test('flags a refresh loop', () {
      for (var i = 0; i < 4; i++) {
        call('/orders', status: 401, at: i * 2);
        call('/auth/refresh', method: 'POST', at: i * 2 + 1);
      }
      expect(findRefreshLoop(entries()), hasLength(4));
    });
  });

  testWidgets('Login tab, pins, and notes work in the inspector',
      (tester) async {
    call('/orders', status: 401);
    call('/auth/refresh', method: 'POST', at: .3);
    call('/orders', at: .5);
    await tester.pumpWidget(
      MaterialApp(home: EchoNetworkInspectorView(inspector: inspector)),
    );
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recovered'), findsOneWidget);
    await tester.tap(find.text('Sent again'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'), 'Check this');
    await tester.tap(find.widgetWithText(FilledButton, 'Pin'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Check this', findRichText: true), findsOneWidget);
    expect(find.text('Edit note'), findsOneWidget);
    inspector.clear();
    await tester.pumpAndSettle();
    expect(inspector.events.first.note, 'Check this');
    await tester.tap(find.text('Unpin'));
    await tester.pumpAndSettle();
    expect(inspector.events.first.isPinned, isFalse);
    expect(tester.takeException(), isNull);
  });
}
