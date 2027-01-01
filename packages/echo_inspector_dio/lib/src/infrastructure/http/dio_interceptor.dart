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
    if (inspector.shouldPause(
        EchoPauseStage.request, options.method, options.uri)) {
      unawaited(_pauseRequest(options, handler));
    } else {
      _start(options, handler);
    }
  }

  void _start(
    RequestOptions options,
    RequestInterceptorHandler handler, {
    bool edited = false,
    EchoMock? replacement,
  }) {
    if (!inspector.isCapturing) {
      handler.next(options);
      return;
    }
    final session = inspector.beginCaptureSession();
    final uri = options.uri;
    final (protocol, payload) = _requestCapture(options, uri);
    final mock = replacement ??
        inspector.mockFor(
          options.method,
          uri,
          operation: protocol == NetworkProtocol.graphQl
              ? graphQlOperation(payload)
              : null,
        );
    final captureUri = httpCaptureUri(uri, protocol);
    final mocked = edited || mock != null;
    _requests[options] = (
      session: session.id,
      trace: session.trace,
      stopwatch: Stopwatch()..start(),
      protocol: protocol,
      uri: captureUri,
      mocked: mocked,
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
      mocked: mocked,
    );
    if (mock == null) {
      handler.next(options);
    } else {
      unawaited(_applyMock(mock, options, handler));
    }
  }

  Future<void> _pauseRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final data = options.data;
    final decision = await inspector.pauseCall(
      stage: EchoPauseStage.request,
      method: options.method,
      uri: options.uri,
      headers: {
        for (final header in options.headers.entries)
          header.key: '${header.value}',
      },
      body: _editableText(data),
      cancelled: options.cancelToken?.whenCancel,
    );
    // Dio has already failed a call that was cancelled while it waited.
    if (options.cancelToken?.isCancelled ?? false) return;
    for (final MapEntry(:key, :value) in decision.headers.entries) {
      if (value == null) {
        options.headers.remove(key);
      } else {
        options.headers[key] = value;
      }
    }
    if (decision.body case final body?) {
      options.data = data is String ? body : _decodeEdited(body);
      options.headers.remove(Headers.contentLengthHeader);
    }
    _start(
      options,
      handler,
      edited: decision.edited,
      replacement: decision.fail ? EchoMock.connectionError(url: '*') : null,
    );
  }

  /// Text a person can edit, or null for streams, forms, and binary data.
  static String? _editableText(Object? data) {
    if (data == null) return '';
    if (data is String) return data;
    if (data is List<int>) {
      return null;
    }
    if (data is! Map && data is! List) return null;
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } on JsonUnsupportedObjectError {
      return null;
    }
  }

  // Invalid JSON goes through as text, which is a useful test in itself.
  static Object? _decodeEdited(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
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
    if (_shouldPauseResponse(response)) {
      unawaited(_pauseResponse(
        response,
        null,
        succeed: handler.next,
        fail: (error) => handler.reject(error, true),
      ));
      return;
    }
    _recordResult(response.requestOptions, response: response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final response = err.response;
    if (err.type == DioExceptionType.badResponse &&
        response != null &&
        _shouldPauseResponse(response)) {
      unawaited(_pauseResponse(
        response,
        err,
        succeed: handler.resolve,
        fail: handler.next,
      ));
      return;
    }
    _recordResult(
      err.requestOptions,
      response: response,
      error: err.type.name,
      cancelled: err.type == DioExceptionType.cancel,
    );
    handler.next(err);
  }

  bool _shouldPauseResponse(Response<dynamic> response) =>
      _requests[response.requestOptions] != null &&
      response.data is! ResponseBody &&
      inspector.shouldPause(
        EchoPauseStage.response,
        response.requestOptions.method,
        response.requestOptions.uri,
      );

  Future<void> _pauseResponse(
    Response<dynamic> response,
    DioException? original, {
    required void Function(Response<dynamic>) succeed,
    required void Function(DioException) fail,
  }) async {
    final options = response.requestOptions;
    final request = _requests[options]!;
    // The wait belongs to the person, so keep it out of the call's timing.
    request.stopwatch.stop();
    final data = response.data;
    final decision = await inspector.pauseCall(
      stage: EchoPauseStage.response,
      method: options.method,
      uri: options.uri,
      headers: {
        for (final header in response.headers.map.entries)
          header.key: header.value.join(', '),
      },
      body: _editableText(data),
      statusCode: response.statusCode,
      cancelled: options.cancelToken?.whenCancel,
    );
    request.stopwatch.start();
    if (options.cancelToken?.isCancelled ?? false) {
      _recordResult(options, cancelled: true);
      return;
    }
    if (decision.fail) {
      final error = DioException.connectionError(
        requestOptions: options,
        reason: 'Stopped at an ECHO breakpoint.',
      );
      _recordResult(options, error: error.type.name, edited: true);
      fail(error);
      return;
    }
    for (final MapEntry(:key, :value) in decision.headers.entries) {
      if (value == null) {
        response.headers.removeAll(key);
      } else {
        response.headers.set(key, value);
      }
    }
    if (decision.body case final body?) {
      response.data = data is String ? body : _decodeEdited(body);
    }
    response.statusCode = decision.statusCode ?? response.statusCode;
    final accepted = decision.statusCode == null
        ? original == null
        : options.validateStatus(response.statusCode);
    _recordResult(
      options,
      response: response,
      error: accepted ? null : DioExceptionType.badResponse.name,
      edited: decision.edited,
    );
    if (accepted) {
      succeed(response);
    } else {
      fail(decision.statusCode == null && original != null
          ? original
          : DioException.badResponse(
              statusCode: response.statusCode!,
              requestOptions: options,
              response: response,
            ));
    }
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
    bool edited = false,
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
        mocked: request.mocked || edited,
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
