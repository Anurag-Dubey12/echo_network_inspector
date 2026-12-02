import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
