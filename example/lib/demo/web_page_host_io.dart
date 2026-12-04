import 'dart:io';

import 'package:flutter/services.dart';

import 'demo_fixture.dart';
import 'demo_web_assets.dart';

/// Gives the bundled page a trusted origin on an ephemeral loopback port.
Future<({Uri uri, Future<void> Function() close})> startDemoWebPage() async {
  final assets = await loadDemoWebAssets(rootBundle.loadString);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    try {
      await handleDemoRequest(request, assets);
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
