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
  late Dio dio;
  late InspectorHttpClient client;
  late List<
      ({
        String method,
        Uri url,
        Map<String, Object?> headers,
        Object? body
      })> sent;
  late int status;
  late String reply;

  setUp(() {
    inspector = EchoNetworkInspector(showSensitiveValues: false);
    sent = [];
    status = 200;
    reply = '{"from":"server"}';
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
      ..httpClientAdapter = _Adapter((options) {
        sent.add((
          method: options.method,
          url: options.uri,
          headers: options.headers,
          body: options.data,
        ));
        return ResponseBody.fromString(reply, status, headers: {
          'content-type': ['application/json'],
        });
      })
      ..interceptors.add(InspectorDioInterceptor(inspector));
    client = InspectorHttpClient(
      inspector,
      MockClient((request) async {
        sent.add((
          method: request.method,
          url: request.url,
          headers: request.headers,
          body: request.body,
        ));
        return http.Response(reply, status,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDown(() {
    dio.close();
    client.close();
    inspector.dispose();
  });

  Future<EchoPausedCall> waitForPause() async {
    while (inspector.breakpoints.paused.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return inspector.breakpoints.paused.single;
  }

  group('network presets', () {
    test('offline fails calls without reaching the server', () async {
      inspector.mocks.network = EchoNetworkPreset.offline;
      await expectLater(
        dio.get<Object?>('/a'),
        throwsA(isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.connectionError)),
      );
      await expectLater(client.get(Uri.https('api.example.test', '/a')),
          throwsA(isA<http.ClientException>()));
      expect(sent, isEmpty);
      inspector.mocks.network = EchoNetworkPreset.normal;
      expect((await dio.get<Object?>('/a')).statusCode, 200);
    });

    test('a matching mock still answers while offline', () async {
      inspector.mocks
        ..network = EchoNetworkPreset.offline
        ..add(EchoMock(url: '/a', body: {'id': 1}));
      expect((await dio.get<Object?>('/a')).data, {'id': 1});
    });

    test('unstable both fails and passes calls', () {
      inspector.mocks.network = EchoNetworkPreset.unstable;
      final outcomes = {
        for (var i = 0; i < 200; i++)
          inspector.mockFor('GET', Uri.https('a.test'))!.outcome,
      };
      expect(
          outcomes, {EchoMockOutcome.connectionError, EchoMockOutcome.latency});
    });
  });

  group('saved capture as server', () {
    Future<EchoCaptureServer> saved(Future<void> Function() traffic) async {
      await traffic();
      final json = encodeEchoTrace(inspector.events);
      inspector.clear();
      sent.clear();
      return EchoCaptureServer(decodeEchoTrace(json));
    }

    test('repeats responses in order and blocks unknown calls', () async {
      final server = await saved(() async {
        for (final step in [1, 2]) {
          reply = '{"step":$step}';
          await dio.get<Object?>('/steps');
        }
        status = 404;
        reply = '{"missing":true}';
        await dio
            .get<Object?>('/gone')
            .then<void>((_) {}, onError: (Object _) {});
      });
      expect((server.responseCount, server.skippedCount), (3, 0));
      inspector.mocks.serve(server);
      Future<Object?> step() async => (await dio.get<Object?>('/steps')).data;
      expect(await step(), {'step': 1});
      expect(await step(), {'step': 2});
      expect(await step(), {'step': 2});
      server.restart();
      expect(await step(), {'step': 1});
      final gone = await client.get(Uri.https('api.example.test', '/gone'));
      expect(gone.statusCode, 404);
      expect(jsonDecode(gone.body), {'missing': true});
      await expectLater(
          dio.get<Object?>('/other'), throwsA(isA<DioException>()));
      expect(sent, isEmpty);

      status = 200;
      inspector.mocks.serve(server, allowUnmatched: true);
      await dio.get<Object?>('/other');
      expect(sent.single.url.path, '/other');
    });

    test('separates queries and accepts any value for a redacted one',
        () async {
      final server = await saved(() async {
        for (final page in ['1', '2']) {
          reply = '{"page":$page}';
          await dio.get<Object?>('/list',
              queryParameters: {'page': page, 'token': 'secret'});
        }
      });
      Object? body(Map<String, String> query) => server
          .next('GET', Uri.https('api.example.test', '/list', query))
          ?.bodyText;
      expect(body({'page': '2', 'token': 'new'}), contains('2'));
      expect(body({'page': '1', 'token': 'new'}), contains('1'));
      expect(body({'page': '3', 'token': 'new'}), isNull);
      expect(body({'page': '1'}), isNull);
    });

    test('separates GraphQL operations at one endpoint', () async {
      Map<String, Object?> query(String name) => {
            'operationName': name,
            'query': 'query $name { id }',
            'variables': const <String, Object?>{},
          };
      final server = await saved(() async {
        for (final name in ['Orders', 'Profile']) {
          reply = '{"data":{"name":"$name"}}';
          await dio.post<Object?>('/graphql', data: query(name));
        }
      });
      inspector.mocks.serve(server);
      for (final name in ['Profile', 'Orders']) {
        final response = await dio.post<Object?>('/graphql', data: query(name));
        expect(response.data, {
          'data': {'name': name},
        });
      }
      inspector.mocks.add(
          EchoMock(url: '/graphql', operation: 'Orders', body: {'mock': 1}));
      expect((await dio.post<Object?>('/graphql', data: query('Orders'))).data,
          {'mock': 1});
      expect((await dio.post<Object?>('/graphql', data: query('Profile'))).data,
          isNot({'mock': 1}));
      expect(sent, isEmpty);
    });

    test('leaves out pending calls', () async {
      final server = EchoCaptureServer([
        for (final event in await () async {
          inspector.record(
            session: inspector.newSession(),
            source: NetworkSource.http,
            phase: NetworkPhase.request,
            label: 'GET',
            uri: Uri.https('api.example.test', '/pending'),
          );
          return inspector.events;
        }())
          event,
      ]);
      expect((server.responseCount, server.skippedCount), (0, 1));
    });
  });

  group('breakpoints', () {
    test('Dio sends the edited request', () async {
      inspector.breakpoints.add(EchoBreakpoint(url: '/orders', method: 'POST'));
      final call = dio.post<Object?>(
        '/orders',
        data: {'id': 1},
        options: Options(headers: {'x-old': 'a', 'Authorization': 'Bearer t'}),
      );
      final paused = await waitForPause();
      expect(sent, isEmpty);
      expect(paused.stage, EchoPauseStage.request);
      expect(jsonDecode(paused.body!), {'id': 1});
      expect(paused.headers['Authorization'], isNot(contains('Bearer t')));
      paused.resume(
        headers: {...paused.headers, 'x-new': 'b'}..remove('x-old'),
        body: '{"id":2}',
      );
      expect((await call).statusCode, 200);
      expect(sent.single.body, {'id': 2});
      expect(sent.single.headers, containsPair('x-new', 'b'));
      expect(sent.single.headers, isNot(contains('x-old')));
      // An untouched masked header keeps its real value.
      expect(sent.single.headers, containsPair('Authorization', 'Bearer t'));
      expect(inspector.events.first.mocked, isTrue);
      expect(inspector.breakpoints.paused, isEmpty);
    });

    test('package:http sends the edited request and gets the edited response',
        () async {
      inspector.breakpoints.add(EchoBreakpoint(url: '/a', onResponse: true));
      final call = client.post(Uri.https('api.example.test', '/a'), body: 'x');
      (await waitForPause()).resume(body: 'changed');
      while (sent.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      final response = await waitForPause();
      expect(response.stage, EchoPauseStage.response);
      response.resume(body: '{"edited":true}', statusCode: 503);
      final result = await call;
      expect(sent.single.body, 'changed');
      expect(result.statusCode, 503);
      expect(result.body, '{"edited":true}');
      expect(inspector.events.last.statusCode, 503);
      expect(inspector.events.last.mocked, isTrue);
    });

    test('Dio applies its status rules to an edited response', () async {
      inspector.breakpoints
          .add(EchoBreakpoint(url: '/a', onRequest: false, onResponse: true));
      var call = dio.get<Object?>('/a');
      (await waitForPause()).resume(statusCode: 500, body: '{"bad":1}');
      await expectLater(
        call,
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 500)
            .having((e) => e.response?.data, 'data', {'bad': 1})),
      );
      status = 500;
      call = dio.get<Object?>('/a');
      (await waitForPause()).resume(statusCode: 200);
      expect((await call).statusCode, 200);
      // Each call records one result.
      expect(inspector.entryCount, 2);
      expect(inspector.events, hasLength(4));
    });

    test('a held call can fail, be cancelled, or time out', () async {
      inspector.breakpoints.add(EchoBreakpoint(url: '/a'));
      final failed = dio.get<Object?>('/a');
      (await waitForPause()).fail();
      await expectLater(failed, throwsA(isA<DioException>()));

      final token = CancelToken();
      final cancelled = dio.get<Object?>('/a', cancelToken: token);
      final paused = await waitForPause();
      token.cancel();
      await expectLater(
        cancelled,
        throwsA(isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.cancel)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(paused.isWaiting, isFalse);
      expect(inspector.breakpoints.paused, isEmpty);
      expect(sent, isEmpty);

      inspector.breakpoints.timeout = const Duration(milliseconds: 20);
      await dio.get<Object?>('/a');
      expect(sent, hasLength(1));
    });

    test('hides a body with sensitive values unless the app shows them',
        () async {
      inspector.breakpoints.add(EchoBreakpoint(url: '/login'));
      final call = dio.post<Object?>('/login', data: {'password': 'hunter2'});
      final paused = await waitForPause();
      expect(paused.body, isNull);
      paused.resume(body: 'ignored');
      await call;
      expect(sent.single.body, {'password': 'hunter2'});
    });

    test('shows real values by default and saves them masked', () async {
      final local = EchoNetworkInspector();
      addTearDown(local.dispose);
      final client = Dio()
        ..httpClientAdapter = dio.httpClientAdapter
        ..interceptors.add(InspectorDioInterceptor(local));
      local.breakpoints.add(EchoBreakpoint(url: '/login'));
      final call = client.post<Object?>('https://api.example.test/login',
          data: {'password': 'hunter2'});
      while (local.breakpoints.paused.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      final paused = local.breakpoints.paused.single;
      expect(paused.body, contains('hunter2'));
      paused.resume(body: '{"password":"hunter3"}');
      await call;
      expect(sent.single.body, {'password': 'hunter3'});
      expect(encodeEchoTrace(local.events), isNot(contains('hunter')));
    });

    test('disposing releases held calls', () async {
      final local = EchoNetworkInspector();
      local.breakpoints.add(EchoBreakpoint(url: '/a'));
      final held = local.pauseCall(
        stage: EchoPauseStage.request,
        method: 'GET',
        uri: Uri.https('a.test', '/a'),
        headers: const {},
      );
      local.dispose();
      expect((await held).edited, isFalse);
    });
  });

  group('previews', () {
    String? record(Object body, String type) {
      inspector.record(
        session: inspector.newSession(),
        source: NetworkSource.http,
        phase: NetworkPhase.response,
        label: 'GET',
        uri: Uri.https('api.example.test', '/x'),
        statusCode: 200,
        payload: body,
        contentType: type,
      );
      return inspector.events.last.payload;
    }

    test('XML is indented and masked by name', () {
      expect(
        record(
          '<?xml version="1.0"?><!-- token 1 --><a token="t1" n="1">'
              '<s:password><v>secret</v></s:password><b>hi</b><c/></a>',
          'application/xml; charset=utf-8',
        ),
        '<?xml version="1.0"?>\n'
        '<a token="[REDACTED]" n="1">\n'
        '  <s:password>[REDACTED]</s:password>\n'
        '  <b>hi</b>\n'
        '  <c/>\n'
        '</a>',
      );
    });

    test('broken XML stays under the plain text policy', () {
      for (final text in ['<a><password>x</a>', 'password x', '<a>x</a']) {
        expect(record(text, 'text/xml') ?? '', isNot(contains('x</')));
      }
    });

    test('images stay out of exports and count toward the memory budget', () {
      final image = Uint8List.fromList(List.filled(900, 7));
      record(image, 'image/png');
      final event = inspector.events.last;
      expect(inspector.imageForDisplay(event), image);
      expect(encodeEchoTrace([event]), isNot(contains('BwcH')));
      inspector.clear();
      expect(inspector.imageForDisplay(event), isNull);

      final small = EchoNetworkInspector(maxRetainedBytes: 1500);
      addTearDown(small.dispose);
      for (var i = 0; i < 3; i++) {
        small.record(
          session: small.newSession(),
          source: NetworkSource.http,
          phase: NetworkPhase.response,
          label: 'GET',
          statusCode: 200,
          payload: image,
          contentType: 'image/png',
        );
      }
      expect(small.events, hasLength(1));
    });
  });
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      respond(options);

  @override
  void close({bool force = false}) {}
}
