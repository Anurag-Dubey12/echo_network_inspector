import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_native/echo_inspector_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('native events correlate and never take headers or bodies', () async {
    const channel = 'dev.echo.inspector/native_traffic';
    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel(channel),
      (_) async => null,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    final native = EchoNativeCapture(inspector);
    expect(native.start(), isTrue);
    await Future<void>.delayed(Duration.zero);

    Future<void> emit(Map<String, Object?> data) =>
        messenger.handlePlatformMessage(
          channel,
          codec.encodeSuccessEnvelope(data),
          (_) {},
        );
    final request = {
      'id': 'test',
      'method': 'GET',
      'client': 'OkHttp',
      'phase': 'request',
      'url': 'https://example.test/orders',
      'payload': 'private',
      'headers': {'Authorization': 'private'},
    };
    await emit({
      ...request,
      'id': 'invalid',
      'url': 'https://example.test/?token=private',
    });
    await emit(request);
    await emit({
      ...request,
      'phase': 'response',
      'status': 200,
      'elapsedMs': 4,
    });
    final [start, end] = inspector.events;
    expect(start.source, NetworkSource.http);
    expect(start.client, 'OkHttp');
    expect(start.session, end.session);
    expect(start.payload, isNull);
    expect(start.headers, isEmpty);
    expect(end.statusCode, 200);
    expect(end.isHttpExchange, isTrue);
    await emit({...request, 'id': 'unfinished'});
    await native.stop();
    expect(inspector.events.last.phase, NetworkPhase.cancelled);

    // Headers and bodies are opt-in, and the same redaction applies.
    final arguments = <Object?>[];
    messenger.setMockMethodCallHandler(
      const MethodChannel(channel),
      (call) async {
        if (call.method == 'listen') arguments.add(call.arguments);
        return null;
      },
    );
    inspector.clear();
    final full = EchoNativeCapture(inspector, captureBodies: true)..start();
    await Future<void>.delayed(Duration.zero);
    expect(arguments, [
      {'maxBodyBytes': 1024 * 1024},
    ]);
    await emit({
      ...request,
      'headers': {
        'Authorization': 'private',
        'Content-Type': 'application/json'
      },
      'body': Uint8List.fromList('{"item":1,"password":"private"}'.codeUnits),
    });
    final captured = inspector.events.single;
    expect(captured.headers['Authorization'], '[REDACTED]');
    expect(captured.payload, contains('"item": 1'));
    expect(captured.payload, isNot(contains('private')));
    await full.stop();
    messenger.setMockMethodCallHandler(const MethodChannel(channel), null);
  });
}
