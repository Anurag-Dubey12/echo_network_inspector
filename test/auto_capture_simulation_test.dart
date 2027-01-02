import 'dart:convert';
import 'dart:io';

import 'package:echo_inspector_core/auto_capture.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  late HttpServer server;
  late Uri base;
  late EchoNetworkInspector inspector;
  late void Function() stop;
  late http.Client client;
  var served = 0;

  setUp(() async {
    served = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((request) async {
      if (request.uri.path == '/socket') {
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen(socket.add);
        return;
      }
      served++;
      final body = await utf8.decodeStream(request);
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({
          'path': request.uri.path,
          'echo': body,
          'token': request.headers.value('x-test'),
          'agent': request.headers.value('user-agent'),
          'length': request.headers.contentLength,
          'cookies': request.cookies.length,
        }));
      await request.response.close();
    });
    inspector = EchoNetworkInspector(enabled: true);
    stop = attachEchoAutoCapture(inspector);
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    stop();
    inspector.dispose();
    await server.close(force: true);
  });

  Future<Map<String, Object?>> post(String path, String body) async {
    final response = await client.post(base.resolve(path),
        headers: {'x-test': 'one', 'content-type': 'application/json'},
        body: body);
    return jsonDecode(response.body) as Map<String, Object?>;
  }

  test('a mock answers an unconnected client without the network', () async {
    inspector.mocks.add(EchoMock(
      url: '/orders',
      statusCode: 201,
      headers: {'set-cookie': 'a=1'},
      body: {'mocked': true},
    ));
    final response = await client.get(base.resolve('/orders'));
    expect(response.statusCode, 201);
    expect(jsonDecode(response.body), {'mocked': true});
    expect(served, 0);
    final [request, result] = inspector.events;
    expect(request.mocked && result.mocked, isTrue);
    expect(result.payload, contains('mocked'));

    final raw =
        await (await HttpClient().getUrl(base.resolve('/orders'))).close();
    expect(raw.cookies.single.value, '1');
    await raw.drain<void>();
  });

  test('offline fails, and a delay still sends the whole request', () async {
    inspector.mocks.network = EchoNetworkPreset.offline;
    await expectLater(client.get(base), throwsA(isA<http.ClientException>()));
    expect(served, 0);
    expect(inspector.events.last.phase, NetworkPhase.error);

    inspector.mocks
      ..network = EchoNetworkPreset.normal
      ..add(EchoMock.latency(
          url: '/orders', delay: const Duration(milliseconds: 60)));
    final request = await HttpClient().postUrl(base.resolve('/orders'));
    request
      ..headers.contentType = ContentType.json
      ..headers.set('X-Test', 'one')
      ..cookies.add(Cookie('a', '1'))
      ..write('{"item":"ü"}');
    final answer = jsonDecode(await utf8.decodeStream(await request.close()));
    expect(answer, {
      'path': '/orders',
      'echo': '{"item":"ü"}',
      'token': 'one',
      'agent': startsWith('Dart/'),
      'length': -1,
      'cookies': 1,
    });
    expect(inspector.events.last.elapsed!.inMilliseconds,
        greaterThanOrEqualTo(60));
  });

  test('large readable bodies are kept in full', () async {
    final value = 'x' * (6 * 1024 * 1024);
    await post('/orders', jsonEncode({'item': value, 'end': 'last'}));
    final [request, response] = inspector.events;
    for (final event in [request, response]) {
      expect(event.payloadIncomplete, isNot(isTrue));
      expect(event.payload!.length, greaterThan(value.length));
      expect(event.payload, contains('last'));
    }
  });

  test('calls no rule matches keep their normal path', () async {
    inspector.mocks.add(EchoMock(url: '/other'));
    await post('/orders', '{}');
    expect(inspector.events.first.details, startsWith('Connected in'));
  });

  test('breakpoints edit the request and the response', () async {
    inspector.breakpoints.add(EchoBreakpoint(
      url: '/orders',
      onRequest: true,
      onResponse: true,
    ));
    final answer = post('/orders', '{"item":1}');
    Future<EchoPausedCall> paused(EchoPauseStage stage) async {
      while (true) {
        final call = inspector.breakpoints.paused.firstOrNull;
        if (call?.stage == stage) return call!;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    final request = await paused(EchoPauseStage.request);
    expect(served, 0);
    request.resume(
      headers: {...request.headers, 'x-test': 'two'},
      body: '{"item":22}',
    );
    final response = await paused(EchoPauseStage.response);
    final body = jsonDecode(response.body!) as Map;
    expect(body['echo'], '{"item":22}');
    expect(body['token'], 'two');
    expect(body['length'], 11);
    response.resume(body: '{"edited":true}');
    expect(await answer, {'edited': true});
    expect(inspector.events.every((event) => event.mocked), isTrue);
  });

  test('sockets, aborts, and connected clients stay correct', () async {
    inspector.mocks.add(
        EchoMock.latency(url: '*', delay: const Duration(milliseconds: 200)));
    final socket =
        await WebSocket.connect('ws://127.0.0.1:${server.port}/socket');
    socket.add('hi');
    expect(await socket.first, 'hi');
    await socket.close();
    expect(inspector.events, isEmpty);

    final request = await HttpClient().getUrl(base);
    final failure = expectLater(request.close(), throwsA(isA<HttpException>()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    request.abort();
    await failure;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(inspector.events.last.phase, NetworkPhase.cancelled);
    expect(served, 0);

    // The adapter already applied the delay, so it must not happen twice.
    inspector.clear();
    final watch = Stopwatch()..start();
    final connected = InspectorHttpClient(inspector, http.Client());
    await connected.get(base);
    expect(watch.elapsedMilliseconds, lessThan(390));
    expect(inspector.entryCount, 1);
    connected.close();
  });
}
