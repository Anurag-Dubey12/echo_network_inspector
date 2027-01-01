import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';
import 'package:echo_inspector_http/echo_inspector_http.dart';
import 'package:http/http.dart' as http;

/// Exercises the same adapters against public APIs or the local test fixture.
class DemoNetwork {
  DemoNetwork(this.inspector, {this.fixture})
      : _dio = Dio(
          BaseOptions(connectTimeout: _timeout, receiveTimeout: _timeout),
        )..interceptors.add(InspectorDioInterceptor(inspector)),
        _http = InspectorHttpClient(inspector, http.Client());

  static const _timeout = Duration(seconds: 10);
  static final _rest = Uri.https('jsonplaceholder.typicode.com');
  static final _graphqlZero = Uri.https('graphqlzero.almansi.me', '/api');
  static final _spaceX = Uri.https('spacex-production.up.railway.app', '/');

  final EchoNetworkInspector inspector;
  final Uri? fixture;
  final Dio _dio;
  final InspectorHttpClient _http;

  Future<String> getPost() async {
    final url = fixture?.resolve('/orders') ?? _rest.resolve('/posts/1');
    final response = await _http.get(url).timeout(_timeout);
    if (response.statusCode != 200) {
      throw StateError('The server returned HTTP ${response.statusCode}.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return '200 · item #${data['id'] ?? data['orderId']}';
  }

  Future<String> checkHttpMethod(String method) async {
    final url = fixture?.resolve('/orders') ??
        (method == 'HEAD'
            ? Uri.https('httpbingo.org', '/head')
            : _rest.resolve('/posts'));
    final response = await _http
        .send(http.Request(method, url))
        .then(http.Response.fromStream)
        .timeout(_timeout);
    if (response.statusCode ~/ 100 != 2) {
      throw StateError('The server returned HTTP ${response.statusCode}.');
    }
    return '${response.statusCode} · headers received';
  }

  Future<String> getMissingPost() async {
    final uri =
        fixture?.resolve('/missing') ?? _rest.resolve('/posts/99999999');
    final response = await _http.get(uri).timeout(_timeout);
    if (response.statusCode != 404) {
      throw StateError('Expected a 404, received ${response.statusCode}.');
    }
    return '404 · expected error';
  }

  Future<String> sendHttpPostMethod(String method) async {
    final path = method == 'POST' ? '/posts' : '/posts/1';
    final request = http.Request(
      method,
      fixture?.resolve('/orders') ?? _rest.resolve(path),
    );
    final String? body = switch (method) {
      'POST' || 'PUT' => jsonEncode({
          'title': 'ECHO HTTP sample',
          'body': 'A demo post',
          'userId': 1,
        }),
      'PATCH' => jsonEncode({'title': 'Patched with package:http'}),
      _ => null,
    };
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = body;
    }
    final response = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(_timeout);
    if (response.statusCode ~/ 100 != 2) {
      throw StateError('The server returned HTTP ${response.statusCode}.');
    }
    if (method == 'DELETE') {
      return '${response.statusCode} · deleted';
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return '${response.statusCode} · item #${data['id'] ?? data['orderId']}';
  }

  /// Reads the cart and submits a simulated order over the same Dio client.
  Future<String> checkout() async {
    final cartUrl = fixture?.resolve('/orders') ?? _rest.resolve('/posts/1');
    final orderUrl = fixture?.resolve('/orders') ?? _rest.resolve('/posts');

    await _dio.getUri<Object?>(cartUrl);
    final response = await _dio.postUri<Object?>(
      orderUrl,
      data: {
        'items': [
          {'sku': 'ECHO-DEMO', 'quantity': 1},
        ],
        'token': 'demo-checkout-token',
      },
    );
    return 'Cart loaded · HTTP ${response.statusCode} order';
  }

  Future<String> createPost() async {
    final url = fixture?.resolve('/orders') ?? _rest.resolve('/posts');
    final response = await _dio.postUri<Map<String, dynamic>>(
      url,
      data: {
        'title': 'Echo sample',
        'body': 'A demo post',
        'userId': 1,
        'token': 'demo-token-for-redaction',
      },
    );
    return '${response.statusCode} · item #${response.data?['id'] ?? response.data?['orderId']}';
  }

  Future<String> updatePost() async {
    final response = await _dio.patchUri<Map<String, dynamic>>(
      _rest.resolve('/posts/1'),
      data: {'title': 'Updated by Echo'},
    );
    return '${response.statusCode} · item #${response.data?['id']}';
  }

  Future<String> missingPost() async {
    final url =
        fixture?.resolve('/missing') ?? _rest.resolve('/posts/99999999');
    try {
      final response = await _dio.getUri<void>(url);
      throw StateError('Expected a 404, received ${response.statusCode}.');
    } on DioException catch (error) {
      if (error.response?.statusCode != 404) rethrow;
      return '404 · expected error';
    }
  }

  Future<String> queryGraphql() async {
    final local = fixture != null;
    final response = await _dio.postUri<Map<String, dynamic>>(
      fixture?.resolve('/graphql') ?? _graphqlZero,
      data: local
          ? {
              'operationName': 'FindOrder',
              'query': 'query FindOrder { order { id } }',
            }
          : {
              'operationName': 'FindPost',
              'query':
                  r'query FindPost($id: ID!) { post(id: $id) { id title } }',
              'variables': {'id': '1'},
            },
    );
    final data = _graphqlData(response.data);
    final display = local
        ? 'order #${data['order']?['id']}'
        : 'post #${data['post']?['id']}';
    return '${response.statusCode} · $display';
  }

  Future<String> querySpaceX() async {
    final response = await _dio.postUri<Map<String, dynamic>>(
      fixture?.resolve('/graphql/spacex') ?? _spaceX,
      data: {
        'operationName': 'RecentLaunch',
        'query':
            'query RecentLaunch { launchesPast(limit: 1) { mission_name } }',
      },
    );
    final launches = _graphqlData(response.data)['launchesPast'];
    if (launches is! List || launches.isEmpty || launches.first is! Map) {
      throw StateError('The SpaceX API returned no launches.');
    }
    return '${response.statusCode} · ${launches.first['mission_name']}';
  }

  Map<String, dynamic> _graphqlData(Map<String, dynamic>? payload) {
    final data = payload?['data'];
    if (payload?['errors'] != null || data is! Map<String, dynamic>) {
      throw StateError('The server returned a GraphQL error.');
    }
    return data;
  }

  Future<String> readEvents() async {
    final server = fixture;
    if (server == null) throw StateError('SSE requires fixture mode.');
    final response = await _http
        .send(http.Request('GET', server.resolve('/events')))
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw StateError('The server returned HTTP ${response.statusCode}.');
    }
    final body = await response.stream.bytesToString().timeout(_timeout);
    return 'Received ${RegExp('event:').allMatches(body).length} SSE events';
  }

  void close() {
    _dio.close(force: true);
    _http.close();
  }
}
