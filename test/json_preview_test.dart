import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const body = {
    'text': 'quote " slash \\ line\n tab\t nul\u0000 café 😀 \u2028 \ud800',
    'numbers': [0, -1, 1.5, 1e21, 1e-7],
    'empty': {'list': <Object?>[], 'map': <String, Object?>{}},
    'flags': [true, false, null],
    'API-Key "quoted"': 'kept',
    'api_key': {
      'nested': ['secret one', 2],
      'token': 'inner secret',
    },
    'items': [
      {'Password': 'secret two', 'name': 'tea'},
      {'password': 'secret three'},
    ],
  };
  const indented = JsonEncoder.withIndent('  ');

  NetworkEvent record(EchoNetworkInspector inspector, Object? payload) {
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'GET',
      payload: payload,
      contentType: 'application/json',
    );
    return inspector.events.last;
  }

  test('previews match the SDK encoder with secrets masked in storage', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final masked = indented.convert({
      ...body,
      'api_key': '[REDACTED]',
      'items': [
        {'Password': '[REDACTED]', 'name': 'tea'},
        {'password': '[REDACTED]'},
      ],
    });
    // A lone surrogate cannot survive UTF-8, so compare bytes separately.
    final text = jsonEncode(body);
    for (final payload in [body, text]) {
      final event = record(inspector, payload);
      expect(event.payload, masked);
      expect(event.payloadIncomplete, isFalse);
      // Reading twice returns the same text without rebuilding it.
      final shown = inspector.payloadForDisplay(event);
      expect(shown, indented.convert(body));
      expect(inspector.payloadForDisplay(event), same(shown));
    }
    final bytes = Uint8List.fromList(utf8.encode('\uFEFF{"token":"x","a":1}'));
    expect(jsonDecode(record(inspector, bytes).payload!),
        {'token': '[REDACTED]', 'a': 1});
    expect(encodeEchoTrace(inspector.events), isNot(contains('secret')));
  });

  test('unsupported values are replaced and reported', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final loop = <Object?>[];
    loop.add(loop);
    for (final (payload, expected) in [
      ({'n': double.nan}, 'NaN'),
      ({'d': DateTime(2026)}, '[Value omitted]'),
      (loop, '[Truncated]'),
    ]) {
      final event = record(inspector, payload);
      expect(event.payload, contains(expected));
      expect(event.payloadIncomplete, isTrue);
    }
    final event = record(inspector, {1: 'x'});
    expect((event.payload, event.payloadIncomplete), ('{}', true));
  });

  test('a later change to the app body does not alter the capture', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final live = {
      'token': {'id': 1},
      'name': 'before',
    };
    final event = record(inspector, live);
    (live['token']! as Map)['id'] = 2;
    live['name'] = 'after';
    expect(jsonDecode(inspector.payloadForDisplay(event)!), {
      'token': {'id': 1},
      'name': 'before',
    });
  });

  test('large history is saved and restored off the UI isolate', () async {
    final store = _MemoryStore();
    final first = EchoNetworkInspector();
    await first.attachHistory(store);
    final large = {'token': 'secret', 'text': 'x' * 400000};
    record(first, large);
    var ticks = 0;
    final timer =
        Timer.periodic(const Duration(milliseconds: 1), (_) => ticks++);
    await first.flushHistory();
    timer.cancel();
    expect(ticks, greaterThan(0));
    expect(store.saved, isNot(contains('secret')));
    first.dispose();

    final second = EchoNetworkInspector();
    addTearDown(second.dispose);
    await second.attachHistory(store);
    expect(jsonDecode(second.events.single.payload!),
        {'token': '[REDACTED]', 'text': 'x' * 400000});

    final third = EchoNetworkInspector();
    addTearDown(third.dispose);
    final attaching = third.attachHistory(store);
    await Future<void>.delayed(Duration.zero);
    record(third, {'early': true});
    await expectLater(attaching, throwsStateError);
  });
}

class _MemoryStore implements EchoHistoryStore {
  String? saved;
  @override
  Future<String?> read() async => saved;
  @override
  Future<void> write(String snapshot) async => saved = snapshot;
}
