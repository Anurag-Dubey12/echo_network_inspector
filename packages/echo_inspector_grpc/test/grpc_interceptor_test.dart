import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_grpc/echo_inspector_grpc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

List<int> _encode(Map<String, Object?> value) => utf8.encode(jsonEncode(value));
Map<String, Object?> _decode(List<int> bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;

typedef _Json = Map<String, Object?>;

class _Service extends Service {
  _Service() {
    $addMethod(ServiceMethod<_Json, _Json>('Unary', (call, request) async {
      final value = await request;
      if (value['fail'] == true) throw const GrpcError.notFound('missing');
      return {'reply': value['name'], 'token': 'private'};
    }, false, false, _decode, _encode));
    $addMethod(ServiceMethod<_Json, _Json>(
      'Chat',
      (ServiceCall call, Stream<_Json> requests) => requests,
      true,
      true,
      _decode,
      _encode,
    ));
  }

  @override
  String get $name => 'demo.Echo';
}

class _Client extends Client {
  _Client(super.channel, {super.interceptors});

  ResponseFuture<_Json> unary(_Json request) => $createUnaryCall(
      ClientMethod('/demo.Echo/Unary', _encode, _decode), request);

  ResponseStream<_Json> chat(Stream<_Json> requests) => $createStreamingCall(
      ClientMethod('/demo.Echo/Chat', _encode, _decode), requests);
}

void main() {
  late Server server;
  late ClientChannel channel;
  late EchoNetworkInspector inspector;
  late _Client client;

  setUp(() async {
    server = Server.create(services: [_Service()]);
    await server.serve(address: '127.0.0.1', port: 0);
    channel = ClientChannel(
      '127.0.0.1',
      port: server.port!,
      options: const ChannelOptions(credentials: ChannelCredentials.insecure()),
    );
    inspector = EchoNetworkInspector(enabled: true);
    client =
        _Client(channel, interceptors: [InspectorGrpcInterceptor(inspector)]);
  });

  tearDown(() async {
    await channel.shutdown();
    await server.shutdown();
    inspector.dispose();
  });

  List<NetworkPhase> phases() =>
      [for (final event in inspector.events) event.phase];

  test('records a unary call with its secrets hidden', () async {
    final reply = await client.unary({'name': 'Ada'});
    expect(reply['token'], 'private');
    await pumpEventQueue();
    final [request, response] = inspector.events;
    expect(request.label, '/demo.Echo/Unary');
    expect(request.protocol, NetworkProtocol.grpc);
    expect(response.payload, contains('Ada'));
    expect(response.payload, isNot(contains('private')));
    expect(response.elapsed, isNotNull);
  });

  test('records a failure once and passes it on', () async {
    await expectLater(client.unary({'fail': true}), throwsA(isA<GrpcError>()));
    await pumpEventQueue();
    expect(phases(), [NetworkPhase.request, NetworkPhase.error]);
    expect(inspector.events.last.details, contains('NOT_FOUND'));
  });

  test('records both directions of a stream', () async {
    final replies = await client
        .chat(Stream.fromIterable([
          {'n': 1},
          {'n': 2},
        ]))
        .toList();
    expect(replies, hasLength(2));
    expect(phases().where((phase) => phase == NetworkPhase.sent), hasLength(2));
    expect(phases().where((phase) => phase == NetworkPhase.received),
        hasLength(2));
    expect(phases().last, NetworkPhase.closed);
  });

  test('reads one reply through single', () async {
    final reply = await client.chat(Stream.value({'n': 1})).single;
    expect(reply, {'n': 1});
    await pumpEventQueue();
    expect(phases().last, NetworkPhase.closed);
  });
}
