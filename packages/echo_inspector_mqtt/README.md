# ECHO Inspector for MQTT

See the MQTT messages your app publishes and receives in the ECHO timeline.

## Install

```sh
flutter pub add echo_network_inspector echo_inspector_mqtt mqtt_client
```

Requires Dart 3.3 and Flutter 3.19 or newer. Works with `mqtt_client` 10.2 or newer.

## Quick start

```dart
import 'package:echo_inspector_mqtt/echo_inspector_mqtt.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:mqtt_client/mqtt_client.dart';

final inspector = EchoInspector();

Future<InspectorMqttClient> connect(MqttClient client) async {
  await client.connect();
  return InspectorMqttClient(inspector, client);
}
```

Create `InspectorMqttClient` **after every successful `connect`**, including after a reconnect, because `mqtt_client` opens new streams each time. Call `stop()` before you replace it.

Send messages with `publishMessage` on the returned object. It takes the same values as the one on your client. `mqtt_client` does not report its own QoS 0 messages, so ECHO can only record those when you send them this way. QoS 1 and 2 messages are recorded either way, once the broker confirms them.

Each entry shows the topic and QoS. JSON messages are masked by field name. Plain text needs `EchoInspector(capturePlainText: true)`, and binary messages show only their size.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for search, sharing, and the other integrations.
