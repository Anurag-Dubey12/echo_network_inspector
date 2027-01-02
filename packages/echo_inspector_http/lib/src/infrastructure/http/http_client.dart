import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/adapter_support.dart';

import 'streamed_response_with_url.dart';

/// Wraps any package:http client without restricting the HTTP method.
///
/// The delegate owns the request and response streams. Closing this wrapper
/// also closes the delegate.
class InspectorHttpClient extends http.BaseClient {
  InspectorHttpClient(this.inspector, this._client);

  final EchoNetworkInspector inspector;
  final http.Client _client;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!inspector.isCapturing) return _client.send(request);

    var edited = false;
    EchoMock? replacement;
    if (inspector.shouldPause(
        EchoPauseStage.request, request.method, request.url)) {
      final decision = await _pauseRequest(request);
      edited = decision.edited;
      if (decision.fail) replacement = EchoMock.connectionError(url: '*');
    }

    final session = inspector.beginCaptureSession();
    final stopwatch = Stopwatch()..start();
    final body = request is http.Request ? request.bodyBytes : null;
    final requestContentType = _contentType(request.headers);
    final requestProtocol = httpRequestProtocol(
      request.url,
      body,
      requestContentType,
      inspector.maxPayloadBytes,
    );
    final uri = httpCaptureUri(request.url, requestProtocol);
    final preview =
        httpRequestPreview(body, requestProtocol, inspector.maxPayloadBytes);
    final mock = replacement ??
        inspector.mockFor(
          request.method,
          request.url,
          operation: requestProtocol == NetworkProtocol.graphQl
              ? graphQlOperation(preview)
              : null,
        );
    inspector.record(
      session: session.id,
      trace: session.trace,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: request.method,
      client: 'package:http',
      bodyBytes: request.contentLength,
      uri: uri,
      headers: request.headers,
      protocol: requestProtocol,
      payload: preview,
      contentType: requestContentType,
      mocked: edited || mock != null,
    );

    Duration? sseHeadersElapsed;
    String? responseContentType;

    void recordResult(
      http.StreamedResponse? response, {
      Object? payload,
      Object? error,
      NetworkPhase? phase,
      NetworkProtocol? protocol,
      int? bodyBytes,
    }) {
      final resultPhase = phase ??
          switch (error) {
            null => NetworkPhase.response,
            // Current package:http versions report aborts through ClientException.
            http.ClientException(
              message: 'Request aborted by `abortTrigger`'
            ) =>
              NetworkPhase.cancelled,
            _ => NetworkPhase.error,
          };
      final elapsed = stopwatch.elapsed;
      final headersElapsed = sseHeadersElapsed;
      inspector.record(
        session: session.id,
        trace: session.trace,
        source: NetworkSource.http,
        phase: resultPhase,
        requiresRetainedRequest: true,
        label: request.method,
        client: 'package:http',
        bodyBytes: bodyBytes,
        uri: uri,
        elapsed: elapsed,
        headersElapsed: headersElapsed,
        streamElapsed:
            headersElapsed != null && resultPhase != NetworkPhase.response
                ? elapsed - headersElapsed
                : null,
        statusCode: response?.statusCode,
        protocol: protocol ?? requestProtocol,
        headers: response?.headers ?? const {},
        contentType: responseContentType,
        details: error?.runtimeType.toString(),
        payload: payload,
        mocked: edited || mock != null,
      );
    }

    // Automatic capture sees the same call below and must not repeat it.
    final claim = httpCallClaims(inspector).add(request.method, request.url);
    http.StreamedResponse response;
    try {
      response = mock == null
          ? await _client.send(request)
          : await _sendMock(request, mock);
      if (inspector.shouldPause(
              EchoPauseStage.response, request.method, request.url) &&
          httpResponseProtocol(_contentType(response.headers)) !=
              NetworkProtocol.serverSentEvents) {
        final result = await _pauseResponse(request, response, stopwatch);
        edited = edited || result.edited;
        response = result.response ??
            (throw http.ClientException(
                'Stopped at an ECHO breakpoint.', request.url));
      }
    } catch (error) {
      recordResult(null, error: error);
      rethrow;
    } finally {
      claim.release();
    }

    responseContentType = _contentType(response.headers);
    final protocol =
        httpResponseProtocol(responseContentType) ?? requestProtocol;
    if (!inspector.isCapturing) return response;

    final captureBody =
        inspector.capturePayloads && protocol != NetworkProtocol.grpcWeb;
    // GraphQL status needs the bounded envelope even when previews are off.
    final inspectBody = captureBody || protocol == NetworkProtocol.graphQl;
    final sse = protocol == NetworkProtocol.serverSentEvents;
    if (sse) sseHeadersElapsed = stopwatch.elapsed;
    final decoder = sse && captureBody
        ? SseDecoder(inspector.maxPayloadBytes, (name, data) {
            inspector.record(
              session: session.id,
              trace: session.trace,
              source: NetworkSource.http,
              protocol: NetworkProtocol.serverSentEvents,
              phase: NetworkPhase.received,
              label: 'SSE',
              uri: uri,
              details: name,
              payload: data,
            );
          })
        : null;
    // SSE responses can remain open indefinitely. Record headers as soon
    // as they arrive and publish each complete event while the stream runs.
    if (sse) recordResult(response, protocol: protocol);

    final bytes = BytesBuilder();
    var size = 0;
    final limit = inspector.maxPayloadBytes;
    var settled = false;
    final stream = response.stream.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          size += chunk.length;
          if (!settled && decoder != null) {
            decoder.add(chunk);
          } else if (inspectBody && !settled && (limit == 0 || size <= limit)) {
            bytes.add(chunk);
          } else if (bytes.isNotEmpty) {
            bytes.clear();
          }
          sink.add(chunk);
        },
        handleError: (error, stack, sink) {
          if (!settled) {
            settled = true;
            recordResult(
              response,
              error: error,
              protocol: protocol,
              bodyBytes: size,
            );
          }
          bytes.clear();
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (!settled && !sse) {
            recordResult(
              response,
              protocol: protocol,
              bodyBytes: size,
              payload: !inspectBody
                  ? null
                  : (limit == 0 || size <= limit)
                      ? bytes.takeBytes()
                      : {
                          'bodyBytes': size,
                          'preview': 'Capture limit exceeded'
                        },
            );
          }
          settled = true;
          sink.close();
        },
      ),
    );
    final observedStream = observeResponseCancellation(stream, () {
      if (settled) return;
      settled = true;
      bytes.clear();
      recordResult(
        response,
        protocol: protocol,
        phase: NetworkPhase.cancelled,
        bodyBytes: size,
      );
    });
    if (response case http.BaseResponseWithUrl(:final url)) {
      return StreamedResponseWithUrl(observedStream, response, url);
    }
    return http.StreamedResponse(
      observedStream,
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  Future<EchoPauseDecision> _pauseRequest(http.BaseRequest request) async {
    final body = request is http.Request ? _text(request.bodyBytes) : null;
    final decision = await inspector.pauseCall(
      stage: EchoPauseStage.request,
      method: request.method,
      uri: request.url,
      headers: {...request.headers},
      body: body,
    );
    _applyHeaders(request.headers, decision);
    if (decision.body case final text? when request is http.Request) {
      request.bodyBytes = utf8.encode(text);
    }
    return decision;
  }

  /// The response is null when the person chose to fail the call.
  Future<({http.StreamedResponse? response, bool edited})> _pauseResponse(
    http.BaseRequest request,
    http.StreamedResponse response,
    Stopwatch stopwatch,
  ) async {
    var bytes = await response.stream.toBytes();
    // The wait belongs to the person, so keep it out of the call's timing.
    stopwatch.stop();
    final decision = await inspector.pauseCall(
      stage: EchoPauseStage.response,
      method: request.method,
      uri: request.url,
      headers: response.headers,
      body: _text(bytes),
      statusCode: response.statusCode,
    );
    stopwatch.start();
    if (decision.fail) return (response: null, edited: true);
    final headers = {...response.headers};
    _applyHeaders(headers, decision);
    if (decision.body case final text?) {
      bytes = utf8.encode(text);
      headers
        ..remove('content-length')
        ..remove('content-encoding');
    }
    final result = http.StreamedResponse(
      http.ByteStream.fromBytes(bytes),
      decision.statusCode ?? response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: decision.statusCode == null ? response.reasonPhrase : null,
    );
    return (
      response: switch (response) {
        http.BaseResponseWithUrl(:final url) =>
          StreamedResponseWithUrl(result.stream, result, url),
        _ => result,
      },
      edited: decision.edited,
    );
  }

  static void _applyHeaders(
    Map<String, String> headers,
    EchoPauseDecision decision,
  ) {
    for (final MapEntry(:key, :value) in decision.headers.entries) {
      if (value == null) {
        headers.remove(key);
      } else {
        headers[key] = value;
      }
    }
  }

  /// Returns null for binary data, which cannot be edited as text.
  static String? _text(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  }

  Future<http.StreamedResponse> _sendMock(
    http.BaseRequest request,
    EchoMock mock,
  ) async {
    if (mock.delay > Duration.zero) await Future<void>.delayed(mock.delay);
    if (mock.outcome == EchoMockOutcome.latency) return _client.send(request);

    // Consume the body so streamed uploads finish as they would on a socket.
    await request.finalize().drain<void>();
    if (mock.outcome == EchoMockOutcome.connectionError) {
      throw http.ClientException('Simulated by an ECHO mock.', request.url);
    }
    return http.StreamedResponse(
      http.ByteStream.fromBytes(mock.bodyBytes),
      mock.statusCode,
      contentLength: mock.bodyBytes.length,
      request: request,
      headers: {
        for (final header in mock.headers.entries)
          header.key.toLowerCase(): header.value,
      },
    );
  }

  @override
  void close() => _client.close();
}

String? _contentType(Map<String, String> headers) {
  if (headers['content-type'] case final value?) return value;
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == 'content-type') return entry.value;
  }
  return null;
}
