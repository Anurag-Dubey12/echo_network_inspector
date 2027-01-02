import 'dart:async';
import 'dart:io';

import '../../application/http_call_claims.dart';
import '../../application/inspector.dart';
import 'dart_io_call.dart';
import 'echo_http_client_request.dart';
import 'simulated_http_request.dart';

/// Delegates to a dart:io client and observes calls no adapter has claimed.
final class EchoHttpClient implements HttpClient {
  EchoHttpClient(this._inspector, this._inner, this._active);

  final EchoNetworkInspector _inspector;
  final HttpClient _inner;
  final bool Function() _active;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    if (!_active() ||
        !_inspector.isCapturing ||
        httpCallClaims(_inspector).take(method, url)) {
      return _inner.openUrl(method, url);
    }
    if (_inspector.canSimulate(method, url)) {
      return SimulatedHttpRequest(_inspector, _inner, method, url);
    }
    final call = DartIoCall(_inspector, method, url);
    final HttpClientRequest request;
    try {
      request = await _inner.openUrl(method, url);
    } catch (error) {
      call
        ..start(const {}, null, null)
        ..fail(error);
      rethrow;
    }
    call.connected();
    return EchoHttpClientRequest(request, call);
  }

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) {
    // Match dart:io, which accepts a query and a fragment inside the path.
    final parts = Uri.parse(path.startsWith('/') ? path : '/$path');
    return openUrl(
      method,
      Uri(
        scheme: 'http',
        host: host,
        port: port,
        path: parts.path,
        query: parts.hasQuery ? parts.query : null,
      ),
    );
  }

  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('get', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('get', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('post', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('post', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('put', host, port, path);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('put', url);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('delete', host, port, path);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('delete', url);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('patch', host, port, path);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('patch', url);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('head', host, port, path);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('head', url);

  @override
  Duration get idleTimeout => _inner.idleTimeout;
  @override
  set idleTimeout(Duration value) => _inner.idleTimeout = value;
  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;
  @override
  set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;
  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;
  @override
  bool get autoUncompress => _inner.autoUncompress;
  @override
  set autoUncompress(bool value) => _inner.autoUncompress = value;
  @override
  String? get userAgent => _inner.userAgent;
  @override
  set userAgent(String? value) => _inner.userAgent = value;
  @override
  set authenticate(
          Future<bool> Function(Uri url, String scheme, String? realm)?
              value) =>
      _inner.authenticate = value;
  @override
  set authenticateProxy(
          Future<bool> Function(
                  String host, int port, String scheme, String? realm)?
              value) =>
      _inner.authenticateProxy = value;
  @override
  set connectionFactory(
          Future<ConnectionTask<Socket>> Function(
                  Uri url, String? proxyHost, int? proxyPort)?
              value) =>
      _inner.connectionFactory = value;
  @override
  set findProxy(String Function(Uri url)? value) => _inner.findProxy = value;
  @override
  set badCertificateCallback(
          bool Function(X509Certificate cert, String host, int port)? value) =>
      _inner.badCertificateCallback = value;
  @override
  set keyLog(void Function(String line)? value) => _inner.keyLog = value;
  @override
  void addCredentials(
    Uri url,
    String realm,
    HttpClientCredentials credentials,
  ) =>
      _inner.addCredentials(url, realm, credentials);
  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) =>
      _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  void close({bool force = false}) => _inner.close(force: force);
}
