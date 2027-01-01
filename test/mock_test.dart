import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late EchoNetworkInspector inspector;
  late _Server server;
  late Dio dio;

  setUp(() {
    inspector = EchoNetworkInspector();
    server = _Server();
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
      ..httpClientAdapter = server
      ..interceptors.add(InspectorDioInterceptor(inspector));
  });
  tearDown(() {
    dio.close();
    inspector.dispose();
  });

  group('matching', () {
    bool matches(String url, String uri, {String? method}) =>
        EchoMock(url: url, method: method).matches('GET', Uri.parse(uri));

    test('supports paths, hosts, wildcards, and ports', () {
      const call = 'https://api.example.test/orders/42?page=1';
      expect(matches('/orders/*', call), isTrue);
      expect(matches('/orders', call), isFalse);
      expect(matches('api.example.test', call), isTrue);
      expect(matches('HTTPS://API.example.test/orders/42?x=2', call), isTrue);
      expect(matches('other.test/orders/42', call), isFalse);
      expect(matches('*/42', call), isTrue);
      expect(matches('/Orders/42', call), isFalse);
      expect(matches('/orders/42', call, method: 'post'), isFalse);
      expect(matches('localhost:8080/a', 'http://localhost:8080/a'), isTrue);
      expect(matches('localhost/a', 'http://localhost:8080/a'), isFalse);
      expect(matches('/a.b', 'https://x.test/aXb'), isFalse);
      expect(matches('/', 'https://x.test'), isTrue);
    });

    test('rejects values that no response could carry', () {
      expect(() => EchoMock(url: ' '), throwsArgumentError);
      expect(() => EchoMock(url: '/a', statusCode: 99), throwsArgumentError);
      expect(
        () => EchoMock.latency(url: '/a', delay: const Duration(seconds: -1)),
        throwsArgumentError,
      );
    });

    test('the newest enabled rule wins and edits keep their place', () {
      final first = EchoMock(url: '/a', statusCode: 201);
      final second = EchoMock(url: '/a', statusCode: 202);
      inspector.mocks
        ..add(first)
        ..add(second);
      final uri = Uri.parse('https://x.test/a');
      expect(inspector.mockFor('GET', uri), same(second));
      inspector.mocks.replace(second, second.withEnabled(false));
      expect(inspector.mockFor('GET', uri), same(first));
      expect(inspector.mocks.activeCount, 1);
      expect(inspector.mocks.rules.first.statusCode, 202);
    });
  });

  group('Dio', () {
    test('answers without the network in every response type', () async {
      inspector.mocks.add(EchoMock(url: '/orders', body: {'id': 42}));
      final json = await dio.get<Map<String, dynamic>>('/orders');
      expect(json.data, {'id': 42});
      Options as(ResponseType type) => Options(responseType: type);
      expect(
        (await dio.get<String>('/orders', options: as(ResponseType.plain)))
            .data,
        '{"id":42}',
      );
      expect(
        utf8.decode((await dio.get<List<int>>('/orders',
                options: as(ResponseType.bytes)))
            .data!),
        '{"id":42}',
      );
      final stream = await dio.get<ResponseBody>('/orders',
          options: as(ResponseType.stream));
      expect(
        await utf8.decodeStream(stream.data!.stream.cast<List<int>>()),
        '{"id":42}',
      );
      expect(server.calls, 0);

      final result = inspector.events
          .lastWhere((event) => event.phase == NetworkPhase.response);
      expect(result.mocked, isTrue);
      expect(result.payload, contains('42'));
    });

    test('error statuses, broken JSON, and lost connections fail normally',
        () async {
      inspector.mocks
        ..add(EchoMock(url: '/denied', statusCode: 401, body: {'e': 1}))
        ..add(EchoMock(
          url: '/broken',
          headers: {'Content-Type': 'application/json'},
          body: '{"id":',
        ))
        ..add(EchoMock.connectionError(url: '/offline'));
      Future<DioException> failure(String path) async {
        try {
          await dio.get<Object?>(path);
        } on DioException catch (error) {
          return error;
        }
        fail('Expected $path to fail');
      }

      final denied = await failure('/denied');
      expect(denied.type, DioExceptionType.badResponse);
      expect(denied.response?.data, {'e': 1});
      expect((await failure('/broken')).error, isA<FormatException>());
      expect(
        (await failure('/offline')).type,
        DioExceptionType.connectionError,
      );
      expect(server.calls, 0);
      expect(
        inspector.events.where((event) => event.phase == NetworkPhase.error),
        everyElement(
            isA<NetworkEvent>().having((e) => e.mocked, 'mocked', true)),
      );
      expect(inspector.entryCount, 3);
    });

    test('latency reaches the server and cancellation ends the wait', () async {
      inspector.mocks.add(EchoMock.latency(
        url: '/orders',
        delay: const Duration(milliseconds: 40),
      ));
      final clock = Stopwatch()..start();
      expect((await dio.get<Object?>('/orders')).data, {'real': true});
      expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(38));
      expect(server.calls, 1);

      final token = CancelToken();
      final pending = dio.get<Object?>('/orders', cancelToken: token);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      token.cancel();
      await expectLater(
        pending,
        throwsA(isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.cancel)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(server.calls, 1);
    });

    test('unmatched calls and disabled capture use the server', () async {
      inspector.mocks.add(EchoMock(url: '/orders', body: const {}));
      expect((await dio.get<Object?>('/users')).data, {'real': true});
      expect(inspector.events.last.mocked, isFalse);

      final off = EchoNetworkInspector(enabled: false);
      addTearDown(off.dispose);
      off.mocks.add(EchoMock(url: '/users', body: const {}));
      final plain = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
        ..httpClientAdapter = server
        ..interceptors.add(InspectorDioInterceptor(off));
      expect((await plain.get<Object?>('/users')).data, {'real': true});
    });
  });

  test('package:http returns mocks, failures, and streamed uploads', () async {
    var calls = 0;
    final client = InspectorHttpClient(
      inspector,
      MockClient((_) async {
        calls++;
        return http.Response('real', 200);
      }),
    );
    addTearDown(client.close);
    inspector.mocks
      ..add(EchoMock(url: '/orders', statusCode: 503, body: {'down': true}))
      ..add(EchoMock.connectionError(url: '/offline'));
    final response = await client.get(Uri.https('x.test', '/orders'));
    expect(response.statusCode, 503);
    expect(jsonDecode(response.body), {'down': true});
    expect(inspector.events.last.mocked, isTrue);
    await expectLater(
      client.get(Uri.https('x.test', '/offline')),
      throwsA(isA<http.ClientException>()),
    );
    final upload = http.StreamedRequest('POST', Uri.https('x.test', '/orders'));
    final sent = client.send(upload);
    upload.sink.add([1, 2, 3]);
    await upload.sink.close();
    expect((await sent).statusCode, 503);
    expect(calls, 0);
  });

  test('mocked calls stay marked in exported captures', () async {
    inspector.mocks.add(EchoMock(url: '/orders', body: {'id': 42}));
    await dio.get<Object?>('/orders');
    final restored = decodeEchoTrace(encodeEchoTrace(inspector.events));
    expect(restored.map((event) => event.mocked), [true, true]);
    expect(
      formatEchoCaptureReport(inspector.events),
      contains('Mocked by ECHO: true'),
    );
  });
}

class _Server implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString('{"real":true}', 200, headers: {
      'content-type': ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}
