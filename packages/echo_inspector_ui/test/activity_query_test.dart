import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/presentation/models/activity_query.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  NetworkEvent event(int id, NetworkPhase phase, {String? payload}) =>
      NetworkEvent(
        id: id,
        session: 1,
        time: DateTime.utc(2026),
        source: NetworkSource.http,
        protocol: NetworkProtocol.http,
        phase: phase,
        label: 'GET',
        url: 'https://api.example.test/orders',
        headers: const {'X-Region': 'Mumbai'},
        payload: payload,
        statusCode: phase == NetworkPhase.response ? 200 : null,
        elapsed: phase == NetworkPhase.response
            ? const Duration(milliseconds: 700)
            : null,
      );
  final events = [
    event(1, NetworkPhase.request, payload: '{"coupon": "WELCOME"}'),
    event(2, NetworkPhase.response, payload: '{"order": "ORD-1042"}'),
  ];
  final entry = buildInspectionEntries(events).single;

  test('matches bodies, headers, durations, and exclusions', () {
    for (final (query, expected) in [
      ('ord-1042', true),
      ('welcome', true),
      ('mumbai', true),
      ('body:"ORD-1042"', true),
      ('body:mumbai', false),
      ('header:mumbai', true),
      ('header:x-region', true),
      ('duration:>500', true),
      ('duration:<500', false),
      ('duration:>abc', false),
      ('is:mocked', false),
      ('-is:mocked status:2xx', true),
      ('-host:example', false),
      ('-status:', true),
      ('-', true),
      ('missing', false),
    ]) {
      expect(compileActivityQuery(query)(entry), expected, reason: query);
    }
  });

  test('live rebuilds reuse unchanged rows', () {
    final pending = buildInspectionEntries([events.first]).single;
    expect(pending.pending, isTrue);
    final rebuilt = buildInspectionEntries(events).single;
    expect(rebuilt.pending, isFalse);
    expect(buildInspectionEntries(events).single, same(rebuilt));
  });
}
