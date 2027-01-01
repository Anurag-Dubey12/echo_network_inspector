import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';

/// Builds a Dio client for the offline expired-session demo.
Dio createDemoAuthClient(
  EchoNetworkInspector inspector, {
  required void Function() onLogout,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://auth.example.test'));
  dio.httpClientAdapter = _ExpiredSessionAdapter();
  dio.interceptors.addAll([
    // Dio runs error interceptors in registration order. Capture the
    // response before the auth interceptor terminates the chain.
    InspectorDioInterceptor(inspector),
    InterceptorsWrapper(
      onError: (error, handler) {
        if (error.response?.statusCode == 401) {
          onLogout();
          handler.reject(error);
          return;
        }
        handler.next(error);
      },
    ),
  ]);
  return dio;
}

class _ExpiredSessionAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        '{"error":"session_expired"}',
        401,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
