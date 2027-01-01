import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/presentation/models/entry_comparison.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('compares transport status and GraphQL outcome independently', () {
    InspectionEntry entry(int code, GraphQlOutcome outcome) => InspectionEntry(
          NetworkEvent(
            id: code,
            session: code,
            time: DateTime.utc(2026, 12, 2),
            source: NetworkSource.http,
            protocol: NetworkProtocol.graphQl,
            phase: NetworkPhase.response,
            label: 'POST',
            statusCode: code,
            graphQlOutcome: outcome,
          ),
        );
    final before = entry(200, GraphQlOutcome.partial);
    expect(compareEntries(before, entry(206, GraphQlOutcome.partial)), {
      'Overview': [(label: 'HTTP status', before: '200', after: '206')],
    });
    expect(compareEntries(before, entry(200, GraphQlOutcome.failure)), {
      'Overview': [
        (label: 'GraphQL outcome', before: 'Partial', after: 'Failed'),
      ],
    });
  });
}
