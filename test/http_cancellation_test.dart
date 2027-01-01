import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('package:http aborts retain their cancelled outcome', () async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    const errors = {
      'Request aborted by `abortTrigger`': NetworkPhase.cancelled,
      'Could not connect': NetworkPhase.error,
    };
    for (final entry in errors.entries) {
      final error = http.ClientException(entry.key);
      final client = InspectorHttpClient(inspector, MockClient((_) async {
        throw error;
      }));
      addTearDown(client.close);
      await expectLater(
          client.get(Uri.https('example.test')), throwsA(same(error)));
      expect(inspector.events.last.phase, entry.value);
    }
  });
}
