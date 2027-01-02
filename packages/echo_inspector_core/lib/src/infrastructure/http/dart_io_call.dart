import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../application/http_capture_metadata.dart';
import '../../application/inspector.dart';
import '../../domain/enums/network_phase.dart';
import '../../domain/enums/network_protocol.dart';
import '../../domain/enums/network_source.dart';
import '../../domain/network_trace.dart';
import 'response_stream.dart';
import 'sse_decoder.dart';

Map<String, String> headerMap(HttpHeaders headers) {
  final values = <String, String>{};
  headers.forEach((name, value) => values[name] = value.join(', '));
  return values;
}

/// Records one dart:io call from its connection to the end of its response.
final class DartIoCall {
  DartIoCall(this._inspector, String method, this._uri)
      : _method = method.toUpperCase(),
        _session = _inspector.beginCaptureSession(),
        _startedAt = DateTime.now();

  /// Files such as videos have no readable body, so they are not held in
  /// memory past this size. Text has no limit here.
  static const _maxFileBytes = 5 * 1024 * 1024;
  static final _fileType = RegExp(
    r'^\s*((image/(?!svg)|video/|audio/|font/)|'
    r'application/(octet-stream|pdf|zip|gzip|x-tar|x-7z-compressed|'
    r'vnd\.android\.package-archive)\b)',
    caseSensitive: false,
  );
  static const _client = 'dart:io';

  final EchoNetworkInspector _inspector;
  final String _method;
  final Uri _uri;
  final ({int id, NetworkTrace? trace}) _session;
  final DateTime _startedAt;
  final _stopwatch = Stopwatch()..start();
  Duration? _connection;
  NetworkProtocol? _protocol;
  bool _finished = false;
  bool aborted = false;

  /// Whether ECHO answered, delayed, or edited this call.
  bool mocked = false;

  /// Marks the end of DNS lookup, connecting, and TLS. Reused connections
  /// take almost no time.
  void connected() => _connection = _stopwatch.elapsed;

  void pauseClock() => _stopwatch.stop();
  void resumeClock() => _stopwatch.start();

  bool keepsBody(int size, String? contentType) =>
      _inspector.capturePayloads &&
      (size <= _maxFileBytes || !_fileType.hasMatch(contentType ?? '')) &&
      (_inspector.maxPayloadBytes == 0 || size <= _inspector.maxPayloadBytes);

  Uri get _captureUri => httpCaptureUri(_uri, _protocol);

  void start(
    Map<String, String> headers,
    int? bodyBytes,
    Uint8List? body, {
    String? contentType,
  }) {
    _protocol = httpRequestProtocol(
      _uri,
      body,
      contentType,
      _inspector.maxPayloadBytes,
    );
    final connection = _connection;
    _inspector.record(
      session: _session.id,
      trace: _session.trace,
      source: NetworkSource.http,
      phase: NetworkPhase.request,
      time: _startedAt,
      label: _method,
      client: _client,
      uri: _captureUri,
      headers: headers,
      bodyBytes: bodyBytes,
      protocol: _protocol,
      payload: httpRequestPreview(body, _protocol, _inspector.maxPayloadBytes),
      contentType: contentType,
      details: connection == null
          ? null
          : 'Connected in ${connection.inMilliseconds} ms',
      mocked: mocked,
    );
  }

  void fail(Object error) => _record(
        aborted ? NetworkPhase.cancelled : NetworkPhase.error,
        details: error.runtimeType.toString(),
      );

  void finish(HttpClientResponse response, int? size, Uint8List? body) =>
      _record(
        NetworkPhase.response,
        response: response,
        bodyBytes: size,
        payload: body,
      );

  /// Forwards every byte and records the result when the stream ends.
  Stream<List<int>> observe(HttpClientResponse response) {
    final type = response.headers.value(HttpHeaders.contentTypeHeader);
    _protocol = httpResponseProtocol(type) ?? _protocol;
    final sse = _protocol == NetworkProtocol.serverSentEvents;
    final readable = _protocol != NetworkProtocol.grpcWeb &&
        // The app asked for compressed bytes, which are not readable text.
        response.compressionState !=
            HttpClientResponseCompressionState.compressed;
    final decoder = sse && readable && _inspector.capturePayloads
        ? SseDecoder(_inspector.maxPayloadBytes, _recordStreamEvent)
        : null;
    Duration? headersElapsed;
    if (sse) {
      // A stream can stay open indefinitely, so publish its headers now.
      headersElapsed = _stopwatch.elapsed;
      _record(
        NetworkPhase.response,
        response: response,
        headersElapsed: headersElapsed,
        last: false,
      );
    }

    final body = BytesBuilder();
    var size = 0;
    final stream = response.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          size += chunk.length;
          if (decoder != null) {
            decoder.add(chunk);
          } else if (readable && !sse && keepsBody(size, type)) {
            body.add(chunk);
          } else {
            body.clear();
          }
          sink.add(chunk);
        },
        handleError: (error, stack, sink) {
          _record(
            aborted ? NetworkPhase.cancelled : NetworkPhase.error,
            response: response,
            details: error.runtimeType.toString(),
            bodyBytes: size,
            headersElapsed: headersElapsed,
          );
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (sse) {
            _finished = true;
          } else {
            final complete = body.length == size;
            _record(
              NetworkPhase.response,
              response: response,
              bodyBytes: size,
              payload: complete
                  ? body.takeBytes()
                  : _inspector.capturePayloads && readable
                      ? {
                          'bodyBytes': size,
                          'preview': 'Capture limit exceeded',
                        }
                      : null,
            );
          }
          sink.close();
        },
      ),
    );
    return observeResponseCancellation(
      stream,
      () => _record(
        NetworkPhase.cancelled,
        response: response,
        bodyBytes: size,
        headersElapsed: headersElapsed,
      ),
    );
  }

  void _recordStreamEvent(String? name, String data) => _inspector.record(
        session: _session.id,
        trace: _session.trace,
        source: NetworkSource.http,
        protocol: NetworkProtocol.serverSentEvents,
        phase: NetworkPhase.received,
        label: 'SSE',
        uri: _captureUri,
        details: name,
        payload: data,
      );

  void _record(
    NetworkPhase phase, {
    HttpClientResponse? response,
    String? details,
    int? bodyBytes,
    Object? payload,
    Duration? headersElapsed,
    bool last = true,
  }) {
    if (_finished) return;
    _finished = last;
    final elapsed = _stopwatch.elapsed;
    _inspector.record(
      session: _session.id,
      trace: _session.trace,
      source: NetworkSource.http,
      phase: phase,
      requiresRetainedRequest: true,
      label: _method,
      client: _client,
      uri: _captureUri,
      elapsed: elapsed,
      headersElapsed: headersElapsed,
      streamElapsed:
          headersElapsed != null && last ? elapsed - headersElapsed : null,
      statusCode: response?.statusCode,
      protocol: _protocol,
      headers: response == null ? const {} : headerMap(response.headers),
      contentType: response?.headers.value(HttpHeaders.contentTypeHeader),
      details: details,
      bodyBytes: bodyBytes,
      payload: payload,
      mocked: mocked,
    );
  }
}
