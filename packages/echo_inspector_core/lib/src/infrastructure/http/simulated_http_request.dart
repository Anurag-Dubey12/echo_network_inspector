import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../application/echo_breakpoints.dart';
import '../../application/http_capture_metadata.dart';
import '../../application/inspector.dart';
import '../../domain/echo_mock.dart';
import '../../domain/enums/echo_mock_outcome.dart';
import '../../domain/enums/echo_pause_stage.dart';
import '../../domain/enums/network_protocol.dart';
import 'dart_io_call.dart';
import 'echo_http_client_response.dart';
import 'echo_http_headers.dart';
import 'simulated_http_response.dart';

/// Holds a call back until ECHO knows whether it may reach the network.
///
/// A mock must work offline and a breakpoint can edit the request, so the
/// connection opens only after the app has written the whole request.
final class SimulatedHttpRequest implements HttpClientRequest {
  SimulatedHttpRequest(
    this._inspector,
    this._inner,
    String method,
    this.uri,
  ) : method = method.toUpperCase() {
    // The app can remove these defaults, as it can on a real request.
    if (_inner.userAgent case final agent?) {
      headers.set(HttpHeaders.userAgentHeader, agent);
    }
    if (_inner.autoUncompress) {
      headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
    }
    _done.future.ignore();
  }

  final EchoNetworkInspector _inspector;
  final HttpClient _inner;
  final _body = BytesBuilder();
  final _done = Completer<HttpClientResponse>();
  final _aborted = Completer<Never>()..future.ignore();
  HttpClientRequest? _real;
  Object? _streamError;
  bool _closed = false;

  @override
  final String method;
  @override
  final Uri uri;
  @override
  final EchoHttpHeaders headers = EchoHttpHeaders();
  @override
  final List<Cookie> cookies = [];
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool bufferOutput = true;
  Encoding? _encoding;

  /// Follows the content type's charset, as a real request does.
  @override
  Encoding get encoding =>
      _encoding ??
      Encoding.getByName(headers.contentType?.charset ?? 'iso-8859-1') ??
      latin1;
  @override
  set encoding(Encoding value) => _encoding = value;

  @override
  bool get persistentConnection => headers.persistentConnection;
  @override
  set persistentConnection(bool value) => headers.persistentConnection = value;
  @override
  int get contentLength => headers.contentLength;
  @override
  set contentLength(int value) => headers.contentLength = value;
  @override
  HttpConnectionInfo? get connectionInfo => _real?.connectionInfo;
  @override
  Future<HttpClientResponse> get done => _done.future;

  @override
  Future<HttpClientResponse> close() {
    if (!_closed) {
      _closed = true;
      _done.complete(Future.any([_send(), _aborted.future]));
    }
    return _done.future;
  }

  Future<HttpClientResponse> _send() async {
    if (_streamError case final error?) throw error;
    var body = _body.takeBytes();
    // A socket upgrade leaves HTTP, and the WebSocket adapter records it.
    if (headers[HttpHeaders.upgradeHeader] != null) {
      return (await _open(body)).close();
    }

    var edited = false;
    EchoMock? replacement;
    if (_inspector.shouldPause(EchoPauseStage.request, method, uri)) {
      final decision = await _inspector.pauseCall(
        stage: EchoPauseStage.request,
        method: method,
        uri: uri,
        headers: headerMap(headers),
        body: _text(body),
        cancelled: _whenAborted,
      );
      _apply(decision, headers);
      if (decision.body case final text?) {
        body = utf8.encode(text);
        if (contentLength >= 0) contentLength = body.length;
      }
      edited = decision.edited;
      if (decision.fail) replacement = EchoMock.connectionError(url: '*');
    }

    final type = headers[HttpHeaders.contentTypeHeader]?.first;
    final mock = replacement ?? _mockFor(body, type);
    final call = DartIoCall(_inspector, method, uri)
      ..mocked = edited || mock != null
      ..start(
        headerMap(headers),
        body.length,
        body.isEmpty ? null : body,
        contentType: type,
      );
    unawaited(_whenAborted.then((_) {
      call
        ..aborted = true
        ..fail(const HttpException('Request has been aborted'));
    }));
    try {
      if (mock != null && mock.delay > Duration.zero) {
        await Future<void>.delayed(mock.delay);
      }
      if (_aborted.isCompleted) return await _aborted.future;
      var response = switch (mock?.outcome) {
        EchoMockOutcome.response => SimulatedHttpResponse(
            statusCode: mock!.statusCode,
            headers: EchoHttpHeaders({
              for (final header in mock.headers.entries)
                header.key: [header.value],
            }),
            body: mock.bodyBytes,
          ),
        EchoMockOutcome.connectionError =>
          throw const SocketException('Simulated by ECHO.'),
        _ => await (await _open(body)).close(),
      };
      if (_inspector.shouldPause(EchoPauseStage.response, method, uri) &&
          httpResponseProtocol(
                  response.headers.value(HttpHeaders.contentTypeHeader)) !=
              NetworkProtocol.serverSentEvents) {
        response = await _pauseResponse(response, call);
      }
      return EchoHttpClientResponse(response, call);
    } catch (error) {
      call.fail(error);
      rethrow;
    }
  }

  /// Saved responses advance on each match, so this runs once per call.
  EchoMock? _mockFor(Uint8List body, String? type) {
    final limit = _inspector.maxPayloadBytes;
    final protocol = httpRequestProtocol(uri, body, type, limit);
    return _inspector.mockFor(
      method,
      uri,
      operation: protocol == NetworkProtocol.graphQl
          ? graphQlOperation(httpRequestPreview(body, protocol, limit))
          : null,
    );
  }

  Future<HttpClientRequest> _open(Uint8List body) async {
    final request = await _inner.openUrl(method, uri);
    if (_aborted.isCompleted) {
      request.abort();
      return _aborted.future;
    }
    _real = request;
    for (final name in const [
      HttpHeaders.userAgentHeader,
      HttpHeaders.acceptEncodingHeader,
    ]) {
      request.headers.removeAll(name);
    }
    headers.copyTo(request.headers);
    request
      ..followRedirects = followRedirects
      ..maxRedirects = maxRedirects
      ..persistentConnection = persistentConnection
      ..bufferOutput = bufferOutput
      ..cookies.addAll(cookies);
    if (contentLength >= 0) request.contentLength = contentLength;
    if (body.isNotEmpty) request.add(body);
    return request;
  }

  Future<HttpClientResponse> _pauseResponse(
    HttpClientResponse response,
    DartIoCall call,
  ) async {
    final bytes = BytesBuilder(copy: false);
    await response.forEach(bytes.add);
    var body = bytes.takeBytes();
    final compressed = response.compressionState ==
        HttpClientResponseCompressionState.compressed;
    // The wait belongs to the person, so keep it out of the call's timing.
    call.pauseClock();
    final decision = await _inspector.pauseCall(
      stage: EchoPauseStage.response,
      method: method,
      uri: uri,
      headers: headerMap(response.headers),
      body: compressed ? null : _text(body),
      statusCode: response.statusCode,
      cancelled: _whenAborted,
    );
    call.resumeClock();
    if (decision.fail) {
      call.mocked = true;
      throw const SocketException('Stopped at an ECHO breakpoint.');
    }
    call.mocked = call.mocked || decision.edited;
    final copy = EchoHttpHeaders();
    response.headers.forEach((name, values) => copy.set(name, values));
    _apply(decision, copy);
    if (decision.body case final text?) {
      body = utf8.encode(text);
      copy
        ..contentLength = body.length
        ..chunkedTransferEncoding = false
        ..removeAll(HttpHeaders.contentEncodingHeader);
    }
    return SimulatedHttpResponse(
      statusCode: decision.statusCode ?? response.statusCode,
      headers: copy,
      body: body,
      original: response,
    );
  }

  static void _apply(EchoPauseDecision decision, HttpHeaders headers) {
    for (final MapEntry(:key, :value) in decision.headers.entries) {
      value == null ? headers.removeAll(key) : headers.set(key, value);
    }
  }

  /// Returns null for binary data, which cannot be edited as text.
  static String? _text(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  }

  late final Future<void> _whenAborted =
      _aborted.future.then<void>((_) {}, onError: (_) {});

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (_aborted.isCompleted) return;
    final error = exception ?? const HttpException('Request has been aborted');
    _aborted.completeError(error, stackTrace);
    _real?.abort(exception, stackTrace);
    if (!_closed) {
      _closed = true;
      _done.completeError(error, stackTrace);
    }
  }

  @override
  void add(List<int> data) {
    if (_closed) throw StateError('StreamSink is closed');
    _body.add(data);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(add);
  @override
  void write(Object? object) => add(encoding.encode('$object'));
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));
  @override
  void writeln([Object? object = '']) => write('$object\n');
  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));
  @override
  void addError(Object error, [StackTrace? stackTrace]) => _streamError = error;
  @override
  Future<void> flush() async {}
}
