import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = [
    EchoMock(
      url: '/orders',
      method: 'post',
      operation: 'CreateOrder',
      statusCode: 201,
      headers: {'x-id': '1'},
      body: {'ok': true},
      delay: const Duration(milliseconds: 250),
      enabled: false,
    ),
    EchoMock(url: '/image', body: [0, 255, 254]),
    EchoMock.connectionError(url: '*'),
    EchoMock.latency(url: '/slow', delay: const Duration(seconds: 1)),
  ];

  test('mocks survive a round trip', () {
    final text = encodeEchoMocks(rules);
    final copy = decodeEchoMocks(text);
    expect(encodeEchoMocks(copy), text);
    expect(copy.first.headers, rules.first.headers);
    expect(copy[1].bodyBytes, [0, 255, 254]);
    expect(copy.first.enabled, isFalse);
  });

  test('rejects unusable files without quoting them', () {
    for (final text in [
      'secret',
      '{}',
      '{"echoMocks":2,"mocks":[]}',
      '{"echoMocks":1,"mocks":[{"url":5}]}',
      '{"echoMocks":1,"mocks":[{"url":"/a","outcome":"response","statusCode":9}]}',
    ]) {
      expect(
        () => decodeEchoMocks(text),
        throwsA(isA<FormatException>()
            .having((error) => '$error', 'text', isNot(contains('secret')))),
      );
    }
  });

  test('an attached store restores and saves rules', () async {
    final store = _MemoryStore();
    final first = EchoMocks()..add(rules.last);
    await first.attachStore(store);
    first
      ..add(rules[1])
      ..network = EchoNetworkPreset.slow
      ..add(rules[2]);
    await first.flush();
    expect(store.writes, 2);

    // A rule written in code is not restored a second time.
    final second = EchoMocks()..add(rules.last);
    await second.attachStore(store);
    expect(second.rules, hasLength(3));
    expect(second.rules.first, same(rules.last));
    await expectLater(second.attachStore(store), throwsStateError);
  });

  test('reports a failed save and tries again later', () async {
    final store = _MemoryStore()..fail = true;
    final errors = <Object>[];
    final mocks = EchoMocks();
    await mocks.attachStore(store, onError: (error, _) => errors.add(error));
    mocks.add(rules.first);
    await mocks.flush();
    expect(errors, hasLength(1));
    store.fail = false;
    mocks.add(rules[1]);
    await mocks.flush();
    expect(decodeEchoMocks(store.text!), hasLength(2));
  });
}

final class _MemoryStore implements EchoHistoryStore {
  String? text;
  int writes = 0;
  bool fail = false;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> write(String snapshot) async {
    if (fail) throw StateError('disk full');
    writes++;
    text = snapshot;
  }
}
