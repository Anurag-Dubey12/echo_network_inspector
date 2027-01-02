import 'dart:async';
import 'dart:io';

import 'dart_io_call.dart';

/// Observes a dart:io response while the app consumes it.
final class EchoHttpClientResponse extends StreamView<List<int>>
    implements HttpClientResponse {
  EchoHttpClientResponse(this._inner, this._call)
      : super(_call.observe(_inner));

  final HttpClientResponse _inner;
  final DartIoCall _call;

  @override
  int get statusCode => _inner.statusCode;
  @override
  String get reasonPhrase => _inner.reasonPhrase;
  @override
  int get contentLength => _inner.contentLength;
  @override
  HttpClientResponseCompressionState get compressionState =>
      _inner.compressionState;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  bool get isRedirect => _inner.isRedirect;
  @override
  List<RedirectInfo> get redirects => _inner.redirects;
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  X509Certificate? get certificate => _inner.certificate;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) async {
    // The followed call belongs to this one and keeps its timing.
    final next = await _inner.redirect(method, url, followLoops);
    return EchoHttpClientResponse(next, _call);
  }

  @override
  Future<Socket> detachSocket() {
    _call.finish(_inner, null, null);
    return _inner.detachSocket();
  }
}
