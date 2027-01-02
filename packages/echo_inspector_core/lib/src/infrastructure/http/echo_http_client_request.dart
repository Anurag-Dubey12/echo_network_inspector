import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'dart_io_call.dart';
import 'echo_http_client_response.dart';

/// Copies a bounded request body while the app writes it.
final class EchoHttpClientRequest implements HttpClientRequest {
  EchoHttpClientRequest(this._inner, this._call);

  final HttpClientRequest _inner;
  final DartIoCall _call;
  final _body = BytesBuilder();
  int _size = 0;
  Future<HttpClientResponse>? _response;

  void _keep(List<int> data) {
    _size += data.length;
    if (_call.keepsBody(_size, headers.value(HttpHeaders.contentTypeHeader))) {
      _body.add(data);
    } else {
      _body.clear();
    }
  }

  @override
  Future<HttpClientResponse> close() => _response ??= _close();

  Future<HttpClientResponse> _close() async {
    // A socket upgrade leaves HTTP, and the WebSocket adapter records it.
    if (headers.value(HttpHeaders.upgradeHeader) != null) {
      return _inner.close();
    }
    final complete = _size == _body.length;
    _call.start(
      headerMap(headers),
      _size,
      complete && _size > 0 ? _body.takeBytes() : null,
      contentType: headers.value(HttpHeaders.contentTypeHeader),
    );
    try {
      return EchoHttpClientResponse(await _inner.close(), _call);
    } catch (error) {
      _call.fail(error);
      rethrow;
    }
  }

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    _call.aborted = true;
    _inner.abort(exception, stackTrace);
  }

  @override
  void add(List<int> data) {
    _keep(data);
    _inner.add(data);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      _inner.addStream(stream.map((data) {
        _keep(data);
        return data;
      }));

  @override
  void write(Object? object) {
    final text = '$object';
    if (text.isEmpty) return;
    _keep(encoding.encode(text));
    _inner.write(text);
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));
  @override
  void writeln([Object? object = '']) => write('$object\n');
  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);
  @override
  Future<void> flush() => _inner.flush();
  @override
  Future<HttpClientResponse> get done => _inner.done;
  @override
  Encoding get encoding => _inner.encoding;
  @override
  set encoding(Encoding value) => _inner.encoding = value;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  set persistentConnection(bool value) => _inner.persistentConnection = value;
  @override
  bool get followRedirects => _inner.followRedirects;
  @override
  set followRedirects(bool value) => _inner.followRedirects = value;
  @override
  int get maxRedirects => _inner.maxRedirects;
  @override
  set maxRedirects(int value) => _inner.maxRedirects = value;
  @override
  int get contentLength => _inner.contentLength;
  @override
  set contentLength(int value) => _inner.contentLength = value;
  @override
  bool get bufferOutput => _inner.bufferOutput;
  @override
  set bufferOutput(bool value) => _inner.bufferOutput = value;
  @override
  String get method => _inner.method;
  @override
  Uri get uri => _inner.uri;
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
}
