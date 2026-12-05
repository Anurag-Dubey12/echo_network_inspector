import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:echo_inspector_ui/src/presentation/models/traffic_insight.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds repeated reads and a burst of distinct IDs', () {
    final findings = findTrafficInsights([
      _call(0, '/products/1/reviews'),
      _call(1, '/products/2/reviews'),
      _call(2, '/products/2/reviews'),
      _call(3, '/products/3/reviews'),
      _call(4, '/products/4/reviews', ms: 10000),
    ]);
    final repeated = findings.singleWhere(
      (finding) => !finding.possibleNPlusOne,
    );
    final fanOut = findings.singleWhere((finding) => finding.possibleNPlusOne);
    expect(repeated.calls, hasLength(2));
    expect(fanOut.endpoint, 'GET https://example.test/products/{id}/reviews');
    expect(fanOut.calls, hasLength(4));
  });

  test(
    'does not merge traces, failed calls, or redacted request parameters',
    () {
      final findings = findTrafficInsights([
        _call(0, '/products/1', trace: 1),
        _call(1, '/products/2', trace: 1),
        _call(2, '/products/3', trace: 2),
        _call(3, '/products/4', trace: 1, status: 404),
        _call(4, '/products/1?token=%5BREDACTED%5D', trace: 1),
        _call(5, '/products/1?token=%5BREDACTED%5D', trace: 1),
      ]);
      expect(findings, isEmpty);
    },
  );
}

InspectionEntry _call(
  int id,
  String path, {
  int? trace,
  int? ms,
  int status = 200,
}) {
  final start = DateTime.utc(2026).add(Duration(milliseconds: ms ?? id * 100));
  NetworkEvent event(NetworkPhase phase) => NetworkEvent(
        id: id * 2 + (phase == NetworkPhase.request ? 0 : 1),
        session: id,
        time: start,
        label: 'GET',
        source: NetworkSource.http,
        protocol: NetworkProtocol.http,
        phase: phase,
        statusCode: status,
        trace: trace == null ? null : NetworkTrace(trace, 'Flow'),
        url: 'https://example.test$path',
      );
  return InspectionEntry(
    event(NetworkPhase.response),
    request: event(NetworkPhase.request),
  );
}
