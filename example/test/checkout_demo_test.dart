import 'dart:io';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_network_inspector_example/demo/demo_fixture.dart';
import 'package:echo_network_inspector_example/demo/demo_network.dart';
import 'package:echo_network_inspector_example/store/store_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('store uses the same Dio inspector for catalog and product detail',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) => handleDemoRequest(request, const {}));
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final store =
        StoreClient(inspector, fixture: Uri.http('127.0.0.1:${server.port}'));
    addTearDown(store.close);
    final catalog = await store.loadCatalog();
    expect(catalog.single.priceLabel, r'$39.95');
    expect(
        (await store.loadProduct(catalog.single.id)).title, 'Canvas daypack');
    expect(inspector.events.map((event) => event.url).toSet(), {
      'http://127.0.0.1:${server.port}/products',
      'http://127.0.0.1:${server.port}/products/1',
    });
  });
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
