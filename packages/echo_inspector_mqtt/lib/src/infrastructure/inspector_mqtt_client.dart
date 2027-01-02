import 'dart:async';
import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:typed_data/typed_data.dart';

/// Records the messages of a connected [MqttClient].
///
/// Create this after every successful `connect`, because mqtt_client opens new
/// streams for each connection. The client keeps working on its own.
final class InspectorMqttClient {
  InspectorMqttClient(this.inspector, this.client)
      : _connection = inspector.isCapturing
            ? inspector.recorder(
                protocol: NetworkProtocol.mqtt,
                label: 'MQTT',
                uri: Uri(
                  scheme: 'mqtt',
                  host: client.server,
                  port: client.port,
                ),
              )
            : null {
    if (_connection == null) return;
    _connection.record(NetworkPhase.opened);
    _received = client.updates?.listen(
      (messages) {
        for (final received in messages) {
          final message = received.payload;
          if (message is! MqttPublishMessage) continue;
          _record(
            NetworkPhase.received,
            received.topic,
            message.header?.qos,
            message.payload.message,
          );
        }
      },
      onDone: () => _connection.record(NetworkPhase.closed),
    );
    _published = client.published?.listen(
      (message) => _record(
        NetworkPhase.sent,
        message.variableHeader?.topicName ?? '',
        message.header?.qos,
        message.payload.message,
      ),
    );
  }

  final EchoNetworkInspector inspector;
  final MqttClient client;
  final NetworkRecorder? _connection;
  StreamSubscription<Object?>? _received;
  StreamSubscription<Object?>? _published;
  bool _stopped = false;

  /// Publishes through [client] and records the message.
  ///
  /// mqtt_client never reports its own QoS 0 messages, so ECHO only sees those
  /// when they are sent here. Other messages are seen either way, once the
  /// broker has confirmed them.
  int publishMessage(
    String topic,
    MqttQos qualityOfService,
    Uint8Buffer data, {
    bool retain = false,
  }) {
    final id =
        client.publishMessage(topic, qualityOfService, data, retain: retain);
    if (qualityOfService == MqttQos.atMostOnce && !_stopped) {
      _record(NetworkPhase.sent, topic, qualityOfService, data);
    }
    return id;
  }

  void _record(
    NetworkPhase phase,
    String topic,
    MqttQos? qos,
    List<int> message,
  ) =>
      _connection?.record(
        phase,
        details: '$topic · QoS ${qos?.index ?? 0}',
        payload: _payload(message),
      );

  /// Stops recording and leaves the connection open.
  Future<void> stop() async {
    _stopped = true;
    await _received?.cancel();
    await _published?.cancel();
  }
}

/// Sends JSON as data so its secrets are hidden by key.
Object? _payload(List<int> bytes) {
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    return {'binaryBytes': bytes.length};
  }
  try {
    return jsonDecode(text);
  } on FormatException {
    return text;
  }
}
