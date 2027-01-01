import 'dart:convert';
import 'dart:isolate';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:echo_network_inspector/isolates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  InspectorHttpClient clientFor(
    EchoNetworkInspector inspector, [
    http.Response Function(http.Request request)? answer,
  ]) =>
      InspectorHttpClient(
        inspector,
        MockClient((request) async =>
            answer?.call(request) ??
            http.Response('{"ok":true}', 200,
                headers: {'content-type': 'application/json'})),
      );
  final base = Uri.parse('https://api.test/orders/42?token=abc&page=2');

  group('pins', () {
    test('stay after clearing and eviction, and travel with the capture',
        () async {
      final inspector = EchoNetworkInspector(enabled: true, maxEvents: 3);
      addTearDown(inspector.dispose);
      final client = clientFor(inspector);
      await client.get(base, headers: {'authorization': 'real'});
      final request = inspector.events.first;
      inspector.pin(inspector.events.last, note: ' Wrong total ');
      final pinned = inspector.events.first;
      expect(pinned.note, 'Wrong total');
      expect(pinned.id, request.id);
      expect(inspector.headersForDisplay(pinned)['authorization'], 'real');

      for (var i = 0; i < 6; i++) {
        await client.get(base.replace(path: '/$i'));
      }
      expect(inspector.entryCount, 3);
      expect(inspector.events.first.note, 'Wrong total');

      inspector.clear();
      expect(inspector.events, hasLength(2));
      expect(inspector.entryCount, 1);
      final restored = decodeEchoTrace(encodeEchoTrace(inspector.events));
      expect(restored.first.note, 'Wrong total');
      expect(formatEchoCaptureReport(restored), contains('Note: Wrong total'));
      expect(encodeEchoHar(restored), contains('"comment": "Wrong total"'));

      inspector
        ..unpin(inspector.events.first)
        ..clear();
      expect(inspector.events, isEmpty);
    });

    test('a full timeline of pins still accepts new calls', () async {
      final inspector = EchoNetworkInspector(enabled: true, maxEvents: 1);
      addTearDown(inspector.dispose);
      final client = clientFor(inspector);
      await client.get(base);
      inspector.pin(inspector.events.first);
      await client.get(base);
      await client.get(base);
      expect(inspector.entryCount, 2);
    });
  });

  group('safe mode', () {
    test('keeps and reports only failures, without private data', () async {
      final failures = <NetworkEvent>[];
      final inspector = EchoNetworkInspector(
        enabled: true,
        safeMode: true,
        onFailure: failures.add,
      );
      addTearDown(inspector.dispose);
      inspector.mocks.add(EchoMock(url: '*'));
      final client = clientFor(
        inspector,
        (request) => http.Response(
            '{"email":"a@b.test"}', request.url.path == '/ok' ? 200 : 500),
      );
      await client.get(base.replace(path: '/ok'));
      inspector.log('private');
      expect(inspector.events, isEmpty);
      expect(inspector.droppedEntries, 0);

      await client.post(
        Uri.parse('https://u:p@api.test:8443/users/a@b.test/orders/42?q=x'),
        headers: {'x-name': 'Ann'},
        body: 'private',
      );
      await pumpEventQueue();
      final failure = failures.single;
      expect(failure.url, 'https://api.test:8443/users/{id}/orders/{id}');
      expect(failure.statusCode, 500);
      for (final event in [...inspector.events, failure]) {
        expect(event.headers, isEmpty);
        expect(event.payload, isNull);
      }
      expect(inspector.showOverlayBubble, isFalse);
      final saved = encodeEchoTrace(inspector.events);
      for (final secret in ['Ann', 'a@b', 'private', 'q=x', 'u:p']) {
        expect(saved, isNot(contains(secret)));
      }
    });

    test('a broken handler does not break the call', () async {
      final inspector = EchoNetworkInspector(enabled: true);
      addTearDown(inspector.dispose);
      final failures = <NetworkEvent>[];
      final reporting = EchoNetworkInspector(
        enabled: true,
        onFailure: failures.add,
      );
      addTearDown(reporting.dispose);
      await clientFor(reporting, (_) => http.Response('', 404)).get(base);
      await pumpEventQueue();
      expect(failures.single.statusCode, 404);
      expect(reporting.events, hasLength(2));
    });
  });

  group('network check', () {
    test('passes within its limits and explains each broken one', () async {
      final inspector = EchoNetworkInspector(enabled: true);
      addTearDown(inspector.dispose);
      final client = clientFor(
        inspector,
        (request) =>
            http.Response('x' * 50, request.url.path == '/bad' ? 503 : 200),
      );
      await client.get(base.replace(path: '/bad'));
      final check = inspector.startNetworkCheck();
      await client.get(base);
      check.verify(maxCalls: 1, minCalls: 1, maxDuration: Duration(seconds: 5));

      await client.get(base.replace(path: '/bad'));
      check.verify(url: '/orders/*', maxCalls: 1);
      expect(
        () => check.verify(maxCalls: 1, maxResponseBytes: 10),
        throwsA(isA<EchoNetworkCheckError>().having(
          (error) => '$error',
          'message',
          allOf(
            contains('Made 2 calls, but at most 1'),
            contains('Failed calls:'),
            contains('GET https://api.test/bad'),
            contains('503'),
            contains('larger than 10 bytes'),
            isNot(contains('abc')),
          ),
        )),
      );
      check.verify(allowFailures: true);
    });

    test('does not pass silently when nothing is captured', () {
      final inspector = EchoNetworkInspector(enabled: false);
      addTearDown(inspector.dispose);
      expect(inspector.startNetworkCheck, throwsStateError);
    });
  });

  test('a Postman collection groups servers and keeps secrets out', () async {
    final inspector = EchoNetworkInspector(enabled: true);
    addTearDown(inspector.dispose);
    final client = clientFor(inspector);
    expect(() => encodeEchoPostman(inspector.events), throwsFormatException);
    for (var i = 0; i < 2; i++) {
      await client.post(base,
          headers: {
            'authorization': 'Bearer real',
            'content-type': 'application/json',
          },
          body: '{"item":1,"password":"real"}');
    }
    inspector.pin(inspector.events.first, note: 'Fails on Friday');
    await client.get(Uri.parse('https://cdn.test/logo'));
    final text = encodeEchoPostman(inspector.events);
    expect(text, isNot(contains('real')));
    final json = jsonDecode(text) as Map<String, dynamic>;
    final [api, cdn] = json['item'] as List;
    expect(cdn['name'], 'cdn.test');
    final item = (api['item'] as List).single as Map;
    final request = item['request'] as Map;
    expect(request['description'], 'Fails on Friday');
    expect(request['url']['raw'],
        'https://api.test/orders/42?token={{token}}&page=2');
    expect(request['url']['host'], ['api', 'test']);
    expect(
      request['header'],
      anyElement(
          equals({'key': 'authorization', 'value': '{{authorization}}'})),
    );
    expect(request['body']['raw'], contains('"item": 1'));
    expect((item['response'] as List).single['code'], 200);
    expect(json['variable'], hasLength(2));
  });

  test('background isolates report to the app', () async {
    final inspector = EchoNetworkInspector(enabled: true);
    final stop = shareEchoWithIsolates(inspector);
    addTearDown(inspector.dispose);
    await Future.wait([
      for (final name in ['Sync', 'Upload']) Isolate.run(() => _work(name)),
    ]);
    while (inspector.events.length < 4) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final events = inspector.events;
    expect({for (final event in events) event.isolate}, {'Sync', 'Upload'});
    expect({for (final event in events) event.session}, hasLength(2));
    expect(encodeEchoTrace(events), isNot(contains('hunter2')));
    expect({for (final event in events) event.trace?.label}, {'Nightly'});
    expect(decodeEchoTrace(encodeEchoTrace(events)).first.isolate, isNotNull);

    stop();
    await Isolate.run(() => _work('Late'));
    await pumpEventQueue();
    expect(inspector.events, hasLength(4));
  });
}

Future<void> _work(String name) async {
  final inspector = echoForIsolate(name, enabled: true);
  final client = InspectorHttpClient(
    inspector,
    MockClient((_) async => http.Response('{"password":"hunter2"}', 200,
        headers: {'content-type': 'application/json'})),
  );
  await inspector.runInTrace(
    inspector.createTrace('Nightly'),
    () => client.get(Uri.parse('https://api.test/sync')),
  );
  inspector.dispose();
}
