import 'dart:io';

import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('writes a test that serves the captured calls in order', () async {
    final inspector = EchoNetworkInspector(enabled: true);
    addTearDown(inspector.dispose);
    final client = InspectorHttpClient(inspector, http.Client());
    inspector.mocks.serve(EchoCaptureServer.fromMocks([
      EchoMock(url: 'api.shop.test/cart', method: 'GET', body: {'n': 1}),
      EchoMock(url: 'api.shop.test/cart', method: 'GET', body: {'n': 2}),
      EchoMock(
        url: 'api.shop.test/pay',
        method: 'POST',
        statusCode: 402,
        body: {'reason': "it's \$5 '''"},
      ),
    ]));
    final cart = Uri.parse('https://api.shop.test/cart');
    expect((await client.get(cart)).body, '{"n":1}');
    expect((await client.get(cart)).body, '{"n":2}');
    await client.post(Uri.parse('https://api.shop.test/pay'));
    await expectLater(
      client.get(Uri.parse('https://api.shop.test/other')),
      throwsA(isA<http.ClientException>()),
    );

    final code = encodeEchoFlowTest(inspector.events);
    expect(code, contains('InspectorHttpClient('));
    expect(code, contains("'GET /cart'"));
    expect(code, contains('statusCode: 402'));
    expect(code, contains('EchoMock.connectionError('));
    if (Platform.environment['ECHO_WRITE_TEST'] case final path?) {
      File(path).writeAsStringSync(code);
    }
  });

  test('explains when nothing can be reproduced', () {
    expect(() => encodeEchoFlowTest([]), throwsFormatException);
  });
}
