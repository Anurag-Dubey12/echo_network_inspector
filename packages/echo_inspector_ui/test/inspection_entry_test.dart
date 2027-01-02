import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'socket names come only from message fields in the retained preview',
    () {
      InspectionEntry socket(
        String? payload, {
        NetworkPhase phase = NetworkPhase.received,
        NetworkProtocol protocol = NetworkProtocol.webSocket,
      }) =>
          InspectionEntry(
            NetworkEvent(
              id: 1,
              session: 1,
              time: DateTime.utc(2026),
              source: NetworkSource.webSocket,
              protocol: protocol,
              phase: phase,
              label: 'WebSocket',
              payload: payload,
            ),
          );

      expect(
        socket('{"event":"order.updated","type":"ignored"}').socketEventName,
        'order.updated',
      );
      expect(socket('{"type":"ping"}').socketEventName, 'ping');
      expect(socket('{"action":"chat send"}').socketEventName, 'chat send');
      expect(socket('{"event":"[REDACTED]"}').socketEventName, isNull);
      expect(socket('{"event":"[Truncated]"}').socketEventName, isNull);
      expect(socket('{"data":{"event":"nested"}}').socketEventName, isNull);
      expect(socket('{"event":').socketEventName, isNull);
      expect(socket(null).socketEventName, isNull);
      expect(
        socket('{"event":"ready"}', phase: NetworkPhase.opened).socketEventName,
        isNull,
      );
      expect(
        socket(
          '{"event":"ready"}',
          protocol: NetworkProtocol.mqtt,
        ).socketEventName,
        isNull,
      );
    },
  );

  test('snapshot round trip preserves the displayed local clock', () {
    final utc = DateTime.utc(2026, 12, 2, 12, 10, 2, 417);
    final local = utc.toLocal();
    final event = NetworkEvent(
      id: 1,
      session: 1,
      time: local,
      source: NetworkSource.http,
      protocol: NetworkProtocol.http,
      phase: NetworkPhase.response,
      label: 'GET',
    );

    final restored = decodeEchoTrace(encodeEchoTrace([event])).single;
    expect(restored.time.isUtc, isTrue);
    expect(restored.time, utc);
    expect(eventTime(restored.time), eventTime(local));
    expect(eventTime(restored.time), endsWith('.417'));
  });
}
