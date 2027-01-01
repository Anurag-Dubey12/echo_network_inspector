import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/adapter_support.dart';

/// Observes Dio requests and responses for every HTTP method.
///
/// Install this on the Dio instance that issues the requests. Each request
/// keeps its own session even when several requests are active concurrently.
class InspectorDioInterceptor extends Interceptor {
  InspectorDioInterceptor(this.inspector);

  final EchoNetworkInspector inspector;
  final _requests = Expando<
      ({
        int session,
        NetworkTrace? trace,
        Stopwatch stopwatch,
        NetworkProtocol? protocol,
        Uri uri,
        bool mocked,
      })>();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final mock = inspector.mockFor(options.method, options.uri);
    if (inspector.isCapturing) {
      final session = inspector.beginCaptureSession();
      final uri = options.uri;
      final (protocol, payload) = _requestCapture(options, uri);
      final captureUri = httpCaptureUri(uri, protocol);
      _requests[options] = (
        session: session.id,
        trace: session.trace,
        stopwatch: Stopwatch()..start(),
        protocol: protocol,
        uri: captureUri,
        mocked: mock != null,
      );
      inspector.record(
        session: session.id,
        trace: session.trace,
        source: NetworkSource.http,
        phase: NetworkPhase.request,
        label: options.method,
        client: 'Dio',
        bodyBytes: options.data == null ? 0 : null,
        uri: captureUri,
        headers: options.headers,
        protocol: protocol,
        payload: payload,
        contentType: options.contentType,
        mocked: mock != null,
      );
    }
    if (mock == null) {
      handler.next(options);
    } else {
      unawaited(_applyMock(mock, options, handler));
    }
  }

  // Resolving through the following interceptors keeps capture, app
  // interceptors, and error handling the same as for a real response.
  Future<void> _applyMock(
    EchoMock mock,
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (mock.delay > Duration.zero) await Future<void>.delayed(mock.delay);
    switch (mock.outcome) {
      case EchoMockOutcome.latency:
        handler.next(options);
      case EchoMockOutcome.connectionError:
        handler.reject(
          DioException.connectionError(
            requestOptions: options,
            reason: 'Simulated by an ECHO mock.',
          ),
          true,
        );
      case EchoMockOutcome.response:
        final Object? data;
        try {
          data = _mockData(mock, options.responseType);
        } on FormatException catch (error, stack) {
          // Dio reports a body it cannot decode the same way.
          handler.reject(
            DioException(
              requestOptions: options,
              error: error,
              stackTrace: stack,
            ),
            true,
          );
          return;
        }
        final response = Response<dynamic>(
          requestOptions: options,
          statusCode: mock.statusCode,
          headers: Headers.fromMap({
            for (final header in mock.headers.entries)
              header.key: [header.value],
          }),
          data: data,
        );
        if (options.validateStatus(mock.statusCode)) {
          handler.resolve(response, true);
        } else {
          handler.reject(
            DioException.badResponse(
              statusCode: mock.statusCode,
              requestOptions: options,
              response: response,
            ),
            true,
          );
        }
    }
  }

  Object? _mockData(EchoMock mock, ResponseType type) {
    String? contentType;
    for (final header in mock.headers.entries) {
      if (header.key.toLowerCase() == Headers.contentTypeHeader) {
        contentType = header.value;
      }
    }
    return switch (type) {
      ResponseType.bytes => mock.bodyBytes,
      ResponseType.stream => ResponseBody.fromBytes(
          mock.bodyBytes,
          mock.statusCode,
          headers: {
            for (final header in mock.headers.entries)
              header.key: [header.value],
          },
        ),
      ResponseType.json
          when mock.bodyBytes.isNotEmpty &&
              Transformer.isJsonMimeType(contentType) =>
        jsonDecode(mock.bodyText),
      _ => mock.bodyText,
    };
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
      cancelled: err.type == DioExceptionType.cancel,
    );
    handler.next(err);
  }

  (NetworkProtocol?, Object?) _requestCapture(RequestOptions options, Uri uri) {
    final data = options.data;
    final limit = inspector.maxPayloadBytes;
    final protocol = httpRequestProtocol(uri, data, options.contentType, limit);
    if (data is! FormData) {
      return (protocol, httpRequestPreview(data, protocol, limit));
    }

    final fields = <String, List<String>>{};
    for (final field in data.fields) {
      fields.putIfAbsent(field.key, () => []).add(field.value);
    }
    final operations = fields['operations'];
    if (operations != null &&
        (fields.containsKey('map') ||
            operations.any(
              (value) =>
                  httpRequestProtocol(uri, value, options.contentType, limit) ==
                  NetworkProtocol.graphQl,
            ))) {
      // Parse the operations envelope separately from the untouched FormData.
      // Ambiguous or malformed operation fields never enter the preview.
      return (
        NetworkProtocol.graphQl,
        operations.length == 1
            ? httpRequestPreview(
                operations.single,
                NetworkProtocol.graphQl,
                limit,
              )
            : null,
      );
    }
    return (
      protocol,
      httpRequestPreview(
        {'fields': fields, 'fileCount': data.files.length},
        protocol,
        limit,
      ),
    );
  }

  void _recordResult(
    RequestOptions options, {
    Response<dynamic>? response,
    String? error,
    bool cancelled = false,
  }) {
    final request = _requests[options];
    if (request == null) return;
    _requests[options] = null;
    final contentType =
        response?.headers[Headers.contentTypeHeader]?.firstOrNull;
    final protocol = httpResponseProtocol(contentType) ?? request.protocol;
    final data = response?.data;
    final sseHeadersElapsed =
        protocol == NetworkProtocol.serverSentEvents && data is ResponseBody
            ? request.stopwatch.elapsed
            : null;

    void recordResult(
      NetworkPhase phase, {
      String? details,
      Uint8List? streamedPayload,
      int? streamedBytes,
    }) {
      final elapsed = request.stopwatch.elapsed;
      inspector.record(
        session: request.session,
        trace: request.trace,
        source: NetworkSource.http,
        phase: phase,
        requiresRetainedRequest: true,
        label: options.method,
        client: 'Dio',
        bodyBytes: streamedBytes ??
            (options.responseType == ResponseType.bytes && data is List<int>
                ? data.length
                : null),
        uri: request.uri,
        statusCode: response?.statusCode,
        elapsed: elapsed,
        headersElapsed: sseHeadersElapsed,
        streamElapsed:
            sseHeadersElapsed != null && phase != NetworkPhase.response
                ? elapsed - sseHeadersElapsed
                : null,
        headers: response?.headers.map ?? const {},
        details: details,
        protocol: protocol,
        payload: protocol == NetworkProtocol.grpcWeb
            ? null
            : data is ResponseBody
                ? streamedPayload
                : data,
        contentType: contentType,
        mocked: request.mocked,
      );
    }

    if (data is ResponseBody && error == null && inspector.isCapturing) {
      final decoder = protocol == NetworkProtocol.serverSentEvents &&
              inspector.capturePayloads
          ? SseDecoder(inspector.maxPayloadBytes, (name, message) {
              inspector.record(
                session: request.session,
                trace: request.trace,
                source: NetworkSource.http,
                protocol: NetworkProtocol.serverSentEvents,
                phase: NetworkPhase.received,
                label: 'SSE',
                uri: request.uri,
                details: name,
                payload: message,
              );
            })
          : null;
      final limit = inspector.maxPayloadBytes;
      final shouldBuffer = protocol == NetworkProtocol.graphQl ||
          (limit == 0 &&
              inspector.capturePayloads &&
              protocol != NetworkProtocol.serverSentEvents &&
              protocol != NetworkProtocol.grpcWeb);
      final capturedBody = shouldBuffer ? BytesBuilder() : null;
      var capturedBytes = 0;
      var failed = false;
      // Observe bytes and terminal errors as the caller consumes the stream.
      final observed = data.stream.transform(
        StreamTransformer<Uint8List, Uint8List>.fromHandlers(
          handleData: (chunk, sink) {
            if (!failed) {
              decoder?.add(chunk);
              if (capturedBody != null) {
                capturedBytes += chunk.length;
                if ((limit == 0 || capturedBytes <= limit)) {
                  capturedBody.add(chunk);
                } else if (capturedBody.isNotEmpty) {
                  capturedBody.clear();
                }
              }
            }
            sink.add(chunk);
          },
          handleError: (error, stack, sink) {
            if (!failed) {
              failed = true;
              capturedBody?.clear();
              recordResult(
                error is DioException && error.type == DioExceptionType.cancel
                    ? NetworkPhase.cancelled
                    : NetworkPhase.error,
                details: error.runtimeType.toString(),
              );
            }
            sink.addError(error, stack);
          },
          handleDone: (sink) {
            if (!failed && capturedBody != null) {
              // Update the headers-only row when the caller finishes the body.
              recordResult(
                NetworkPhase.response,
                streamedPayload: (limit == 0 || capturedBytes <= limit)
                    ? capturedBody.takeBytes()
                    : null,
                streamedBytes: capturedBytes,
              );
            }
            sink.close();
          },
        ),
      );
      data.stream = observeResponseCancellation(observed, () {
        if (failed) return;
        failed = true;
        capturedBody?.clear();
        recordResult(NetworkPhase.cancelled);
      });
    }
    recordResult(
      cancelled
          ? NetworkPhase.cancelled
          : error == null
              ? NetworkPhase.response
              : NetworkPhase.error,
      details: error,
    );
  }
}
