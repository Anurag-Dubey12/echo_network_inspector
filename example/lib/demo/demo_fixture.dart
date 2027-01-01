import 'dart:convert';
import 'dart:io';

import 'demo_socket.dart';

/// Serves the example's synthetic traffic on the local fixture.
Future<void> handleDemoRequest(
  HttpRequest request,
  Map<String, String> webAssets,
) async {
  if (request.uri.path == '/ws/events' &&
      WebSocketTransformer.isUpgradeRequest(request)) {
    await handleDemoSocket(request);
    return;
  }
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
  } else if (webAssets[request.uri.path] case final asset?) {
    response.headers.contentType = request.uri.path == '/'
        ? ContentType.html
        : ContentType('text', 'javascript', charset: 'utf-8');
    response.write(asset);
  } else if (request.uri.path.startsWith('/auth/')) {
    await _auth(request);
  } else if (request.uri.path == '/products' ||
      request.uri.path == '/products/1') {
    response.headers.contentType = ContentType.json;
    const product = {
      'id': 1,
      'title': 'Canvas daypack',
      'price': 39.95,
      'category': 'accessories',
      'description': 'A compact bag for daily commutes.',
      'image': '',
    };
    response.write(
        jsonEncode(request.uri.path == '/products' ? [product] : product));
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
  final signedIn = const {
    'Bearer demo-access-token',
    'Bearer demo-access-token-refreshed',
  }.contains(authorization);

  // These values are public fixtures and are valid only on this loopback demo.
  final accepted = switch (mode) {
    'login' => request.method == 'POST' && body.contains('demo-password'),
    'bearer' || 'profile' || 'orders' => signedIn,
    'refresh' =>
      request.method == 'POST' && body.contains('demo-refresh-token'),
    'logout' => request.method == 'POST' && signedIn,
    'basic' => authorization ==
        'Basic ${base64Encode(utf8.encode('demo:demo-password'))}',
    'api-key' => request.headers.value('x-api-key') == 'demo-api-key',
    'cookie' => request.cookies.any(
        (cookie) =>
            cookie.name == 'echo_demo' && cookie.value == 'demo-session',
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
  if (mode == 'logout') {
    response.cookies.add(
      Cookie('echo_demo', '')
        ..httpOnly = true
        ..path = '/auth/'
        ..maxAge = 0,
    );
  }
  response.write(
    jsonEncode({
      'accepted': true,
      'mode': mode,
      if (mode == 'login' || mode == 'refresh') ...{
        'accessToken': mode == 'login'
            ? 'demo-access-token'
            : 'demo-access-token-refreshed',
        'refreshToken': 'demo-refresh-token',
      },
      if (mode == 'profile') 'name': 'Demo Customer',
      if (mode == 'orders')
        'orders': [
          {'reference': 'ORD-1042', 'status': 'Shipped'},
          {'reference': 'ORD-1051', 'status': 'Processing'},
        ],
    }),
  );
}
