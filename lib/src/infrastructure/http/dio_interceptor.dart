import 'package:dio/dio.dart';

import '../../../core.dart';
import 'http_capture_metadata.dart';
import 'sse_decoder.dart';

/// Observes Dio requests and responses for every HTTP method.
///
/// Install this on the Dio instance that issues the requests. Each request
/// keeps its own session even when several requests are active concurrently.
class InspectorDioInterceptor extends Interceptor {
  InspectorDioInterceptor(this.inspector);

  final EchoNetworkInspector inspector;
  final _requests =
      Expando<
        ({int session, Stopwatch stopwatch, NetworkProtocol? protocol, Uri uri})
      >();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (inspector.isCapturing) {
      final session = inspector.newSession();
      final uri = options.uri;
      final protocol = httpRequestProtocol(
        uri,
        options.data,
        options.contentType,
        inspector.maxPayloadBytes,
      );
      final captureUri = httpCaptureUri(uri, protocol);
      _requests[options] = (
        session: session,
        stopwatch: Stopwatch()..start(),
        protocol: protocol,
        uri: captureUri,
      );
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: options.method,
        client: 'Dio',
        bodyBytes: options.data == null ? 0 : null,
        uri: captureUri,
        headers: options.headers,
        protocol: protocol,
        payload: httpRequestPreview(
          _requestPayload(options.data),
          protocol,
          inspector.maxPayloadBytes,
        ),
        contentType: options.contentType,
      );
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _recordResult(response.requestOptions, response: response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _recordResult(
      err.requestOptions,
      response: err.response,
      error: err.type.name,
    );
    handler.next(err);
  }

  Object? _requestPayload(Object? data) {
    if (data is! FormData) return data;
    final fields = <String, List<String>>{};
    for (final field in data.fields) {
      fields.putIfAbsent(field.key, () => []).add(field.value);
    }
    return {'fields': fields, 'fileCount': data.files.length};
  }

  void _recordResult(
    RequestOptions options, {
    Response<dynamic>? response,
    String? error,
  }) {
    final request = _requests[options];
    if (request == null) return;
    _requests[options] = null;
    final contentType =
        response?.headers[Headers.contentTypeHeader]?.firstOrNull;
    final protocol = httpResponseProtocol(contentType) ?? request.protocol;
    final data = response?.data;
    if (protocol == NetworkProtocol.serverSentEvents &&
        data is ResponseBody &&
        inspector.isCapturing &&
        inspector.capturePayloads) {
      final decoder = SseDecoder(inspector.maxPayloadBytes, (name, message) {
        inspector.record(
          session: request.session,
          source: NetworkSource.http,
          protocol: NetworkProtocol.serverSentEvents,
          phase: NetworkPhase.received,
          label: 'SSE',
          uri: request.uri,
          details: name,
          payload: message,
        );
      });
      // ResponseType.stream gives us the application-owned stream without
      // buffering it. Observe chunks only as the caller consumes them.
      data.stream = data.stream.map((chunk) {
        decoder.add(chunk);
        return chunk;
      });
    }
    inspector.record(
      session: request.session,
      source: NetworkSource.http,
      phase: error == null ? NetworkPhase.response : NetworkPhase.error,
      label: options.method,
      client: 'Dio',
      bodyBytes: options.responseType == ResponseType.bytes && data is List<int>
          ? data.length
          : null,
      uri: request.uri,
      statusCode: response?.statusCode,
      elapsed: request.stopwatch.elapsed,
      headers: response?.headers.map ?? const {},
      details: error,
      protocol: protocol,
      payload: protocol == NetworkProtocol.grpcWeb || data is ResponseBody
          ? null
          : data,
      contentType: contentType,
    );
  }
}
