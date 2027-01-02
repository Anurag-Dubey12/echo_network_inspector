import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'echo_http_headers.dart';

/// A response whose bytes come from a mock or an edited breakpoint.
final class SimulatedHttpResponse extends StreamView<List<int>>
    implements HttpClientResponse {
  SimulatedHttpResponse({
    required this.statusCode,
    required this.headers,
    required Uint8List body,
    HttpClientResponse? original,
  })  : contentLength = body.length,
        _original = original,
        super(body.isEmpty ? const Stream.empty() : Stream.value(body));

  final HttpClientResponse? _original;

  @override
  final int statusCode;
  @override
  final EchoHttpHeaders headers;
  @override
  final int contentLength;

  @override
  String get reasonPhrase =>
      _original?.statusCode == statusCode ? _original!.reasonPhrase : '';
  @override
  HttpClientResponseCompressionState get compressionState =>
      _original?.compressionState ??
      HttpClientResponseCompressionState.notCompressed;
  @override
  bool get persistentConnection => _original?.persistentConnection ?? false;
  @override
  bool get isRedirect => _original?.isRedirect ?? false;
  @override
  List<RedirectInfo> get redirects => _original?.redirects ?? const [];
  @override
  X509Certificate? get certificate => _original?.certificate;
  @override
  HttpConnectionInfo? get connectionInfo => _original?.connectionInfo;

  @override
  late final List<Cookie> cookies = [
    for (final value in headers[HttpHeaders.setCookieHeader] ?? const [])
      if (_cookie(value) case final cookie?) cookie,
  ];

  static Cookie? _cookie(String value) {
    try {
      return Cookie.fromSetCookieValue(value);
    } on Exception {
      return null;
    }
  }

  @override
  Future<HttpClientResponse> redirect([
    String? method,
    Uri? url,
    bool? followLoops,
  ]) =>
      _original?.redirect(method, url, followLoops) ??
      Future.error(const RedirectException('A mock has no redirect.', []));

  @override
  Future<Socket> detachSocket() =>
      _original?.detachSocket() ??
      Future.error(const SocketException('A mock has no socket.'));
}
