import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_network_inspector_example/demo/demo_auth_client.dart';
import 'package:echo_network_inspector_example/go_router_main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Dio captures the 401 before the auth interceptor logs out', () async {
    final inspector = EchoNetworkInspector();
    addTearDown(inspector.dispose);
    List<NetworkEvent>? atLogout;
    final dio = createDemoAuthClient(
      inspector,
      onLogout: () => atLogout = inspector.events.toList(),
    );
    addTearDown(dio.close);

    await expectLater(
      dio.get<Object?>('/account'),
      throwsA(isA<DioException>().having(
        (error) => error.response?.statusCode,
        'HTTP status',
        401,
      )),
    );

    expect(atLogout, hasLength(2));
    final events = atLogout!;
    expect(events.map((event) => event.phase), [
      NetworkPhase.request,
      NetworkPhase.error,
    ]);
    expect(events.last.session, events.first.session);
    expect(events.last.statusCode, 401);
    expect(events.last.payload, contains('session_expired'));
  });

  testWidgets('the bubble opens the captured 401 after GoRouter logs out', (
    tester,
  ) async {
    await tester.pumpWidget(const EchoGoRouterDemo());
    await tester.pumpAndSettle();
    final launcher = find.byKey(const ValueKey('echo-inspector-launcher'));
    expect(launcher.hitTestable(), findsOneWidget);

    await tester.tap(find.text('Send expired-session request'));
    await tester.pumpAndSettle();
    expect(find.text('Session expired'), findsOneWidget);
    expect(launcher.hitTestable(), findsOneWidget);

    await tester.tap(launcher);
    await tester.pumpAndSettle();
    expect(find.text('GET  /account'), findsOneWidget);
    expect(find.text('401'), findsOneWidget);
  });
}
