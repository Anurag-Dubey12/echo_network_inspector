import 'dart:convert';
import 'dart:io';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_websocket/echo_inspector_websocket.dart';
import 'package:echo_network_inspector_example/demo/demo_socket_feed.dart';
import 'package:echo_network_inspector_example/demo/web_page_host.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled fixture serves the page and captures named socket traffic',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final fixture = await startDemoWebPage();
      addTearDown(fixture.close);
      final client = HttpClient();
      addTearDown(client.close);
      final inspector = EchoNetworkInspector(capturePayloads: false);
      addTearDown(inspector.dispose);

      for (final (path, marker) in [
        ('/', 'Named WebSocket events'),
        ('/socket_demo.js', '/ws/events'),
        ('/account_demo.js', '/auth/refresh'),
        ('/web_checks.js', '/auth/login'),
      ]) {
        final response = await (await client.getUrl(
          fixture.uri.resolve(path),
        ))
            .close();
        expect(response.statusCode, HttpStatus.ok);
        expect(await utf8.decoder.bind(response).join(), contains(marker));
      }

      final socket = InspectorWebSocketChannel.connect(
        inspector,
        fixture.uri.resolve('/ws/events').replace(scheme: 'ws'),
      );
      addTearDown(() => socket.sink.close());
      await socket.ready;
      final replies =
          socket.stream.take(3).toList().timeout(const Duration(seconds: 3));
      for (final (id, event) in [
        (1, 'order.updated.42'),
        (2, 'chat.message_79'),
      ]) {
        socket.sink.add(
          jsonEncode({
            'id': id,
            'event': event,
            'data': {'token': 'demo-token'},
          }),
        );
      }
      expect(
        (await replies).map(
          (reply) => (jsonDecode(reply as String) as Map)['event'],
        ),
        ['server.ready', 'server.order.updated.42', 'server.chat.message_79'],
      );

      final sent = inspector.events
          .where((event) => event.phase == NetworkPhase.sent)
          .toList();
      final received = inspector.events
          .where((event) => event.phase == NetworkPhase.received)
          .toList();
      expect(sent, hasLength(2));
      expect(received, hasLength(3));
      expect(sent.map((event) => event.socketEventName), [
        'order.updated.42',
        'chat.message_79',
      ]);
      expect(received.last.socketEventName, 'server.chat.message_79');
      expect(
        [...sent, ...received].map((event) => event.payload),
        everyElement(isNull),
      );
    }, _LocalHttpOverrides()),
  );

  test(
    'the live socket stays idle and sends only requested events',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final inspector = EchoNetworkInspector();
      addTearDown(inspector.dispose);
      final feed = DemoSocketFeed(inspector);
      addTearDown(feed.dispose);
      await feed.start();

      expect(feed.connected, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 3300));
      expect(feed.sent, 0);
      expect(feed.lastReceived, 'server.ready');

      feed.send();
      for (var attempt = 0; feed.received < 2 && attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      expect(feed.sent, 1);
      expect(feed.lastReceived, 'server.${feed.lastSent}');
      feed.sendChat('Where is my order?');
      for (var attempt = 0; feed.chat.length < 2 && attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      expect(feed.chat.map((message) => message.text), [
        'Where is my order?',
        'Store support received: Where is my order?',
      ]);
      final sent = inspector.events.where(
        (event) => event.phase == NetworkPhase.sent,
      );
      expect(sent, hasLength(2));
      expect(sent.first.payload, contains('items'));
      expect(sent.first.payload, isNot(contains('demo-socket-token')));
      expect(
        sent.map((event) => event.payload).toSet(),
        hasLength(sent.length),
      );
    }, _LocalHttpOverrides()),
  );
}

/// Enables real connections to the loopback fixture for these tests.
class _LocalHttpOverrides extends HttpOverrides {}
