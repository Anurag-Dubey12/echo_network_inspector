import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cURL omits incomplete JSON after export and import', () {
    final inspector = EchoNetworkInspector(maxPayloadBytes: 128);
    addTearDown(inspector.dispose);
    inspector.record(
      session: inspector.newSession(),
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'POST',
      uri: Uri.https('example.test', '/orders'),
      headers: {'content-type': 'application/json'},
      payload: {'note': 'x' * 400},
    );
    final events = decodeEchoTrace(encodeEchoTrace(inspector.events));
    expect(events.single.payload, contains('[Truncated]'));
    expect(events.single.payloadIncomplete, isTrue);
    final report = formatEchoCaptureReport(events);
    expect(report, isNot(contains('--data-binary')));
    expect(report, contains('Body omitted from cURL'));
  });

  test('report groups an exchange and formats sanitized data and cURL', () {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final session = inspector.newSession();
    final uri = Uri.parse('https://example.com/orders');
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: 'POST',
      uri: uri,
      client: 'Dio',
      headers: {
        'content-type': 'application/json',
        'content-length': '99',
        'authorization': 'secret-header',
      },
      payload: {'name': "O'Neil", 'password': 'secret-body'},
    );
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.response,
      label: 'POST',
      uri: uri,
      statusCode: 201,
      elapsed: const Duration(milliseconds: 125),
      bodyBytes: 11,
      payload: {'id': 42},
    );

    final report = formatEchoCaptureReport(
      inspector.events,
      appName: 'Sample',
      packageName: 'com.example.sample',
      buildNumber: '1',
      generatedAt: DateTime.utc(2026, 11, 30),
    );
    expect(report, contains('App name: Sample'));
    expect(report, contains('Session: $session'));
    expect(report, contains('Duration: 125 ms'));
    expect(report, contains('Response\n'));
    expect(report, contains('Status: 201\nBody size: 11 B'));
    expect(report, contains('Body: {\n  "id": 42\n}'));
    expect(report, isNot(contains('secret-header')));
    expect(report, isNot(contains('secret-body')));
    final curl = report.split('curl -X').last;
    expect(curl, contains('--data-binary'));
    expect(curl, contains('O\'"\'"\'Neil'));
    expect(curl, isNot(contains('content-length')));
  });
}
