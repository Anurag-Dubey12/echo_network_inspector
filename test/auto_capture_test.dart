import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/auto_capture.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

void main() {
  late HttpServer server;
  late Uri base;
  late EchoNetworkInspector inspector;
  late void Function() stop;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((request) async {
      final response = request.response;
      switch (request.uri.path) {
        case '/socket':
          final socket = await WebSocketTransformer.upgrade(request);
          socket.listen(socket.add);
          return;
        case '/moved':
          response
            ..statusCode = 302
            ..headers.set('location', '/orders');
        case '/big':
          response.headers.contentType = ContentType('video', 'mp4');
          final chunk = List.filled(1024 * 1024, 65);
          for (var i = 0; i < 6; i++) {
            response.add(chunk);
          }
        case '/slow':
          response
            ..bufferOutput = false
            ..write('partial');
          await response.flush();
          return;
        default:
          final body = await utf8.decodeStream(request);
          response
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'path': request.uri.path, 'echo': body}));
      }
      await response.close();
    });
    inspector = EchoNetworkInspector(enabled: true);
    stop = attachEchoAutoCapture(inspector);
  });

  tearDown(() async {
    stop();
    inspector.dispose();
    await server.close(force: true);
  });

  List<NetworkEvent> requests() => [
        for (final event in inspector.events)
          if (event.phase == NetworkPhase.request) event,
      ];

  Future<String> send(HttpClient client, String method, String path,
      [String? body]) async {
    final request = await client.openUrl(method, base.resolve(path));
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(body);
    }
    return utf8.decodeStream(await request.close());
  }

  test('records a plain dart:io call with both bodies', () async {
    final client = HttpClient();
    addTearDown(client.close);
    final text =
        await send(client, 'post', '/orders', '{"item":"ü","token":"s3cret"}');

    expect(jsonDecode(text), containsPair('path', '/orders'));
    final [request, response] = inspector.events;
    expect(request.client, 'dart:io');
    expect(request.label, 'POST');
    expect(request.details, startsWith('Connected in'));
    expect(request.payload, contains('ü'));
    expect(request.payload, isNot(contains('s3cret')));
    expect(response.statusCode, 200);
    expect(response.payload, contains('/orders'));
    expect(response.session, request.session);
  });

  test('records calls from connected clients only once', () async {
    final plain = http.Client();
    final wrapped = InspectorHttpClient(inspector, http.Client());
    final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));
    addTearDown(plain.close);
    addTearDown(wrapped.close);
    addTearDown(dio.close);

    await wrapped.get(base.resolve('/a'));
    await dio.getUri<Object?>(base.resolve('/b'));
    await plain.get(base.resolve('/a'));
    await plain.get(base.resolve('/b'));

    expect(
      [for (final event in requests()) '${event.client} ${event.url}'],
      [
        'package:http ${base.resolve('/a')}',
        'Dio ${base.resolve('/b')}',
        'dart:io ${base.resolve('/a')}',
        'dart:io ${base.resolve('/b')}',
      ],
    );
  });

  test('a mocked call leaves no claim that hides the next real one', () async {
    inspector.mocks.add(EchoMock(url: '/a', body: 'mocked'));
    final wrapped = InspectorHttpClient(inspector, http.Client());
    final dio = Dio()..interceptors.add(InspectorDioInterceptor(inspector));
    final plain = http.Client();
    addTearDown(wrapped.close);
    addTearDown(dio.close);
    addTearDown(plain.close);
    await wrapped.get(base.resolve('/a'));
    await dio.getUri<Object?>(base.resolve('/a'));
    await plain.get(base.resolve('/a'));
    expect(requests().last.client, 'dart:io');
    expect(requests(), hasLength(3));
  });

  test('follows redirects as one call and keeps large files out', () async {
    final client = HttpClient();
    addTearDown(client.close);
    await send(client, 'get', '/moved');
    final size = (await send(client, 'get', '/big')).length;
    expect(requests(), hasLength(2));
    final result = inspector.events.last;
    expect(size, 6 * 1024 * 1024);
    expect(result.bodyBytes, size);
    expect(result.payload, contains('Capture limit exceeded'));
  });

  test('records failures and cancelled responses', () async {
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    await expectLater(
      client.getUrl(Uri.parse('http://127.0.0.1:1/down')),
      throwsA(isA<SocketException>()),
    );
    expect(inspector.events.last.phase, NetworkPhase.error);

    final request = await client.getUrl(base.resolve('/slow'));
    final response = await request.close();
    await response.first;
    expect(inspector.events.last.phase, NetworkPhase.cancelled);
  });

  test('leaves WebSocket upgrades working and unrecorded', () async {
    final socket =
        await WebSocket.connect('ws://127.0.0.1:${server.port}/socket');
    socket.add('hello');
    expect(await socket.first, 'hello');
    await socket.close();
    expect(inspector.events, isEmpty);
  });

  test('adds simulated messages to an open WebSocket', () async {
    final channel = InspectorWebSocketChannel.connect(
      inspector,
      Uri.parse('ws://127.0.0.1:${server.port}/socket?token=private'),
    );
    final received = <Object?>[];
    final done = Completer<void>();
    channel.stream.listen(received.add, onDone: done.complete);
    await channel.ready;
    final connection = inspector.sockets.connections.single;
    expect(connection.url, isNot(contains('private')));

    connection.receive('{"event":"simulated"}');
    channel.sink.add('{"event":"real"}');
    while (received.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(received, ['{"event":"simulated"}', '{"event":"real"}']);
    final messages = inspector.events
        .where((event) => event.phase == NetworkPhase.received)
        .toList();
    expect([for (final event in messages) event.mocked], [true, false]);

    await channel.sink.close();
    await done.future;
    await pumpEventQueue();
    expect(inspector.sockets.connections, isEmpty);
  });

  test('keeps an earlier override and stops cleanly', () async {
    stop();
    final custom = _CountingOverrides();
    HttpOverrides.global = custom;
    addTearDown(() => HttpOverrides.global = null);
    stop = attachEchoAutoCapture(inspector);
    final client = IOClient(HttpClient());
    addTearDown(client.close);
    expect(custom.created, 1);

    stop();
    expect(HttpOverrides.current, same(custom));
    await client.get(base.resolve('/after'));
    expect(inspector.events, isEmpty);
  });
}

final class _CountingOverrides extends HttpOverrides {
  int created = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    return super.createHttpClient(context);
  }
}
