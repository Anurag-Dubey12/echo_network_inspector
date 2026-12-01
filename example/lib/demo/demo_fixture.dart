import 'dart:convert';
import 'dart:io';

import 'live_web_page.dart';

/// Serves the example's synthetic traffic on the local fixture.
Future<void> handleDemoRequest(HttpRequest request) async {
  if (request.uri.path == '/ws' &&
      WebSocketTransformer.isUpgradeRequest(request)) {
    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen((message) async {
      socket.add(message);
      await socket.close(WebSocketStatus.normalClosure);
    });
    return;
  }

  final response = request.response;
  response.headers
    ..set('access-control-allow-origin', '*')
    ..set(
      'access-control-allow-methods',
      'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    )
    ..set('access-control-allow-headers', 'Authorization, Content-Type')
    ..set('cache-control', 'no-store');
  if (request.method == 'OPTIONS') {
    response.statusCode = HttpStatus.noContent;
  } else if (request.uri.path == '/') {
    response.headers.contentType = ContentType.html;
    response.write(liveWebPage);
  } else if (request.uri.path.startsWith('/auth/')) {
    await _auth(request);
  } else if (request.uri.path == '/binary') {
    response.headers.contentType = ContentType.binary;
    response.add([0, 1, 2, 3]);
  } else if (request.uri.path == '/graphql/spacex' &&
      request.method == 'POST') {
    await request.drain<void>();
    response.headers.contentType = ContentType(
      'application',
      'graphql-response+json',
    );
    response.write(
      '{"data":{"launchesPast":[{"mission_name":"Demo launch"}]}}',
    );
  } else if (request.uri.path == '/graphql' && request.method == 'POST') {
    await request.drain<void>();
    response.headers.contentType = ContentType(
      'application',
      'graphql-response+json',
    );
    response.write('{"data":{"order":{"id":42}}}');
  } else if (request.uri.path == '/events') {
    response.headers.contentType = ContentType('text', 'event-stream');
    response.bufferOutput = false;
    response.write('event: order\ndata: {"orderId":42,"status":"queued"}\n\n');
    await response.flush();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    response.write(
      'event: order\ndata: {"orderId":42,"status":"confirmed"}\n\n',
    );
  } else if (request.uri.path == '/orders') {
    if (const {'POST', 'PUT', 'PATCH'}.contains(request.method)) {
      await request.drain<void>();
      if (request.method == 'POST') response.statusCode = HttpStatus.created;
    }
    if (request.method == 'DELETE') {
      response.statusCode = HttpStatus.noContent;
    } else {
      response.headers.contentType = ContentType.json;
      response.write(
        '{"orderId":42,"status":"confirmed","accessToken":"demo-token"}',
      );
    }
  } else {
    response.statusCode = HttpStatus.notFound;
    response.headers.contentType = ContentType.json;
    response.write('{"error":"Order endpoint not found"}');
  }
  await response.close();
}

Future<void> _auth(HttpRequest request) async {
  final body = await utf8.decoder.bind(request).join();
  final response = request.response;
  response.headers.contentType = ContentType.json;
  final authorization = request.headers.value(HttpHeaders.authorizationHeader);
  final mode = request.uri.pathSegments.last;

  // These values are public fixtures and are valid only on this loopback demo.
  final accepted = switch (mode) {
    'login' => request.method == 'POST' && body.contains('demo-password'),
    'bearer' => authorization == 'Bearer demo-access-token',
    'basic' =>
      authorization ==
          'Basic ${base64Encode(utf8.encode('demo:demo-password'))}',
    'api-key' => request.headers.value('x-api-key') == 'demo-api-key',
    'cookie' => request.cookies.any(
      (cookie) => cookie.name == 'echo_demo' && cookie.value == 'demo-session',
    ),
    'form' => Uri.splitQueryString(body)['password'] == 'demo-password',
    'query' => request.uri.queryParameters['token'] == 'demo-access-token',
    _ => false,
  };

  if (!accepted) {
    response.statusCode = HttpStatus.unauthorized;
    response.write(jsonEncode({'accepted': false, 'mode': mode}));
    return;
  }
  if (mode == 'login') {
    response.cookies.add(
      Cookie('echo_demo', 'demo-session')
        ..httpOnly = true
        ..path = '/auth/',
    );
  }
  response.write(
    jsonEncode({
      'accepted': true,
      'mode': mode,
      if (mode == 'login') 'accessToken': 'demo-access-token',
      if (mode == 'login') 'refreshToken': 'demo-refresh-token',
    }),
  );
}
