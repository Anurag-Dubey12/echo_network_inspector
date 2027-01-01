import 'dart:io';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_mqtt/echo_inspector_mqtt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

/// Accepts one client, grants subscriptions, and returns its own messages.
Future<ServerSocket> startBroker() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((socket) {
    final buffer = <int>[];
    socket.listen((data) {
      buffer.addAll(data);
      // Test packets stay under 128 bytes, so their length is one byte.
      while (buffer.length >= 2 && buffer.length >= buffer[1] + 2) {
        final packet = buffer.sublist(0, buffer[1] + 2);
        buffer.removeRange(0, packet.length);
        switch (packet[0] >> 4) {
          case 1:
            socket.add([0x20, 2, 0, 0]);
          case 3:
            socket.add(packet);
          case 8:
            socket.add([0x90, 3, packet[2], packet[3], 0]);
        }
      }
    }, onError: (_) {});
  });
  return server;
}

void main() {
  test('records published and received messages', () async {
    final broker = await startBroker();
    final inspector = EchoNetworkInspector(enabled: true);
    final client =
        MqttServerClient.withPort('127.0.0.1', 'echo-test', broker.port);
    addTearDown(() async {
      client.disconnect();
      await broker.close();
      inspector.dispose();
    });
    await client.connect();
    final echo = InspectorMqttClient(inspector, client);
    client.subscribe('orders', MqttQos.atMostOnce);
    final received = client.updates!.first;

    void publish(String text) => echo.publishMessage(
          'orders',
          MqttQos.atMostOnce,
          (MqttClientPayloadBuilder()..addString(text)).payload!,
        );
    publish('{"id":7,"token":"private"}');
    await received;
    await pumpEventQueue();

    final sent = inspector.events
        .firstWhere((event) => event.phase == NetworkPhase.sent);
    final reply = inspector.events
        .firstWhere((event) => event.phase == NetworkPhase.received);
    for (final event in [sent, reply]) {
      expect(event.protocol, NetworkProtocol.mqtt);
      expect(event.details, 'orders · QoS 0');
      expect(event.payload, contains('7'));
      expect(event.payload, isNot(contains('private')));
    }

    await echo.stop();
    final count = inspector.events.length;
    publish('{"id":8}');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(inspector.events, hasLength(count));
  });
}
