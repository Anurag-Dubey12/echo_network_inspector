import '../../application/inspector.dart';

/// The web has no isolates, so nothing is shared.
void Function() shareEchoWithIsolates(EchoNetworkInspector inspector) => () {};

/// The web has no isolates, so the returned inspector keeps its own calls.
EchoNetworkInspector echoForIsolate(
  String name, {
  bool? enabled,
  int maxPayloadBytes = 0,
  bool capturePayloads = true,
  Set<String> sensitiveKeys = const {},
}) =>
    EchoNetworkInspector(
      enabled: enabled ?? false,
      maxPayloadBytes: maxPayloadBytes,
      capturePayloads: capturePayloads,
      sensitiveKeys: sensitiveKeys,
    );
