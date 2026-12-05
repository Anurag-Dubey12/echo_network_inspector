import 'dart:io';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_network_inspector_example/demo/demo_fixture.dart';
import 'package:echo_network_inspector_example/demo/demo_network.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Dio checkout captures the two fixture calls in one flow', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) => handleDemoRequest(request, const {}));

    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final network = DemoNetwork(
      inspector,
      fixture: Uri.http('127.0.0.1:${server.port}'),
    );
    addTearDown(network.close);
    final flow = inspector.createTrace('Checkout');

    final result = await inspector.runInTrace(flow, network.checkout);

    expect(result, contains('HTTP 201'));
    expect(inspector.events.map((event) => event.label), [
      'GET',
      'GET',
      'POST',
      'POST',
    ]);
    expect(inspector.events.map((event) => event.trace), everyElement(flow));
    expect(inspector.events[2].payload, contains('[REDACTED]'));
    expect(inspector.events[2].payload, isNot(contains('demo-checkout-token')));
  });
}
