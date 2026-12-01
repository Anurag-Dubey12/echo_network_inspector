import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core.dart';
import 'http_capture_metadata.dart';
import 'sse_decoder.dart';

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

    final session = inspector.newSession();
    final stopwatch = Stopwatch()..start();
    final body = request is http.Request ? request.bodyBytes : null;
    final requestContentType = request.headers['content-type'];
    final requestProtocol = httpRequestProtocol(
      request.url,
      body,
      requestContentType,
      inspector.maxPayloadBytes,
    );
    final uri = httpCaptureUri(request.url, requestProtocol);
    inspector.record(
      session: session,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      label: request.method,
      client: 'package:http',
      bodyBytes: request.contentLength,
      uri: uri,
      headers: request.headers,
      protocol: requestProtocol,
      payload: httpRequestPreview(
        body,
        requestProtocol,
        inspector.maxPayloadBytes,
      ),
      contentType: requestContentType,
    );

    void recordResult(
      http.StreamedResponse? response, {
      Object? payload,
      Object? error,
      NetworkProtocol? protocol,
      int? bodyBytes,
    }) {
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: error == null ? NetworkPhase.response : NetworkPhase.error,
        label: request.method,
        client: 'package:http',
        bodyBytes: bodyBytes,
        uri: uri,
        elapsed: stopwatch.elapsed,
        statusCode: response?.statusCode,
        protocol: protocol ?? requestProtocol,
        headers: response?.headers ?? const {},
        contentType: response?.headers['content-type'],
        details: error?.runtimeType.toString(),
        payload: payload,
      );
    }

    final http.StreamedResponse response;
    try {
      response = await _client.send(request);
    } catch (error) {
      recordResult(null, error: error);
      rethrow;
    }

    final protocol =
        httpResponseProtocol(response.headers['content-type']) ??
        requestProtocol;
    if (!inspector.isCapturing ||
        !inspector.capturePayloads ||
        protocol == NetworkProtocol.grpcWeb) {
      recordResult(response, protocol: protocol);
      return response;
    }

    final sse = protocol == NetworkProtocol.serverSentEvents;
    final decoder = sse
        ? SseDecoder(inspector.maxPayloadBytes, (name, data) {
            inspector.record(
              session: session,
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
    var failed = false;
    final stream = response.stream.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          size += chunk.length;
          if (!failed && decoder != null) {
            decoder.add(chunk);
          } else if (!failed && size <= inspector.maxPayloadBytes) {
            bytes.add(chunk);
          } else if (bytes.isNotEmpty) {
            bytes.clear();
          }
          sink.add(chunk);
        },
        handleError: (error, stack, sink) {
          if (!failed) recordResult(response, error: error, protocol: protocol);
          failed = true;
          bytes.clear();
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (!failed && !sse) {
            recordResult(
              response,
              protocol: protocol,
              bodyBytes: size,
              payload: size <= inspector.maxPayloadBytes
                  ? bytes.takeBytes()
                  : {'bodyBytes': size, 'preview': 'Capture limit exceeded'},
            );
          }
          sink.close();
        },
      ),
    );
    if (response case http.BaseResponseWithUrl(:final url)) {
      return _StreamedResponseWithUrl(stream, response, url);
    }
    return http.StreamedResponse(
      stream,
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _client.close();
}

class _StreamedResponseWithUrl extends http.StreamedResponse
    implements http.BaseResponseWithUrl {
  _StreamedResponseWithUrl(
    Stream<List<int>> stream,
    http.StreamedResponse response,
    this.url,
  ) : super(
        stream,
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );

  @override
  final Uri url;
}
