import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'socket name metadata honors sensitive keys and ignores arbitrary text',
    () {
      final inspector = EchoNetworkInspector(
        capturePayloads: false,
        sensitiveKeys: {'event'},
      );
      addTearDown(inspector.dispose);
      void send(String payload) => inspector.record(
            session: 1,
            source: NetworkSource.webSocket,
            phase: NetworkPhase.sent,
            label: 'WebSocket',
            payload: payload,
          );
      send('{"event":"private","type":"order.updated","token":"secret"}');
      send('{"type":"Bearer some credential"}');
      expect(inspector.events.map((event) => event.socketEventName), [
        'order.updated',
        null,
      ]);
    },
  );
  test(
    'pending requests survive socket bursts and completed rows evict together',
    () {
      final inspector = EchoNetworkInspector(maxEvents: 2);
      addTearDown(inspector.dispose);
      final http = inspector.newSession();
      final socket = inspector.newSession();
      inspector.record(
        session: http,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: 'POST',
        payload: {'order': 42},
      );
      void message() => inspector.record(
            session: socket,
            source: NetworkSource.webSocket,
            phase: NetworkPhase.received,
            label: 'WebSocket',
          );
      for (var count = 0; count < 4; count++) {
        message();
      }
      inspector.record(
        session: http,
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'POST',
        statusCode: 201,
        requiresRetainedRequest: true,
      );
      expect(
        inspector.events
            .where((event) => event.session == http)
            .map((event) => event.phase),
        [NetworkPhase.request, NetworkPhase.response],
      );
      expect(inspector.droppedEntries, 3);

      message();
      expect(
        inspector.events.where((event) => event.session == http),
        hasLength(2),
      );
      message();
      expect(inspector.events.where((event) => event.session == http), isEmpty);
      expect(inspector.events.length, 2);
      expect(inspector.droppedEntries, 5);
      inspector.clear();
      expect(inspector.droppedEntries, 0);
    },
  );

  test('late HTTP results cannot recreate evicted or cleared requests', () {
    final inspector = EchoNetworkInspector(maxEvents: 1);
    addTearDown(inspector.dispose);
    final first = inspector.newSession();
    final second = inspector.newSession();
    void request(int session) => inspector.record(
          session: session,
          source: NetworkSource.http,
          phase: NetworkPhase.request,
          label: 'GET',
        );
    void result(int session) => inspector.record(
          session: session,
          source: NetworkSource.http,
          phase: NetworkPhase.response,
          label: 'GET',
          requiresRetainedRequest: true,
        );
    request(first);
    request(second);
    result(first);
    expect(inspector.events.single.session, second);
    inspector.clear();
    result(second);
    expect(inspector.events, isEmpty);
  });

  test('body memory stays in budget and keeps pending and newest rows', () {
    final inspector = EchoNetworkInspector(maxRetainedBytes: 1000);
    addTearDown(inspector.dispose);
    int call(String text, {bool finish = true}) {
      final session = inspector.newSession();
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: 'GET',
      );
      if (finish) {
        inspector.record(
          session: session,
          source: NetworkSource.http,
          phase: NetworkPhase.response,
          label: 'GET',
          payload: {'text': text},
          requiresRetainedRequest: true,
        );
      }
      return session;
    }

    final pending = call('', finish: false);
    final first = call('a' * 400);
    final second = call('b' * 400);
    expect(inspector.droppedEntries, 0);
    final third = call('c' * 400);
    Set<int> sessions() =>
        {for (final event in inspector.events) event.session};
    expect(sessions(), {pending, second, third});
    expect(sessions(), isNot(contains(first)));
    expect(inspector.entryCount, 3);
    expect(inspector.droppedEntries, 1);

    final huge = call('d' * 5000);
    expect(sessions(), {pending, huge});
    inspector.clear();
    final fresh = [call('e' * 400), call('f' * 400)];
    expect(sessions(), fresh.toSet());
  });

  test('a snapshot is shared until traffic changes', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    void record() => inspector.record(
          session: 1,
          source: NetworkSource.webSocket,
          phase: NetworkPhase.sent,
          label: 'WebSocket',
        );
    record();
    final before = inspector.events;
    expect(inspector.events, same(before));
    record();
    expect(before, hasLength(1));
    expect(inspector.events, hasLength(2));
  });
}
