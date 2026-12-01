import 'dart:io';

import 'package:echo_network_inspector_example/demo/demo_fixture.dart';

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8765);
  stdout.writeln('Demo server listening at http://127.0.0.1:${server.port}');
  await for (final request in server) {
    handleDemoRequest(request).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      stderr.writeln('Demo request failed: $error');
    });
  }
}
