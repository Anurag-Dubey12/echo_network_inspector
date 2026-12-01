import 'dart:io';

import 'demo_fixture.dart';

/// Gives the bundled page a trusted origin on an ephemeral loopback port.
Future<({Uri uri, Future<void> Function() close})> startDemoWebPage() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    try {
      await handleDemoRequest(request);
    } on Object {
      await request.response.close();
    }
  });
  return (
    uri: Uri.http('127.0.0.1:${server.port}', '/'),
    close: () async {
      await server.close(force: true);
    },
  );
}
