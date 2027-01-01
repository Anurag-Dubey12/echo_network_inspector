/// Matches a method and endpoint for mocks and breakpoints.
///
/// `*` matches any text. A leading slash matches the path on every host, and
/// a host without a path matches all its paths. Scheme and query are ignored.
final class EndpointPattern {
  EndpointPattern(this.url, String? method)
      : method = method?.toUpperCase(),
        _pathOnly = url.trimLeft().startsWith('/'),
        _pattern = _compile(url);

  final String url;

  /// The HTTP method to match, or null for every method.
  final String? method;
  final bool _pathOnly;
  final RegExp _pattern;

  bool matches(String method, Uri uri) {
    if (this.method case final expected?
        when expected != method.toUpperCase()) {
      return false;
    }
    final path = uri.path.isEmpty ? '/' : uri.path;
    return _pattern.hasMatch(_pathOnly ? path : '${endpointHost(uri)}$path');
  }

  static RegExp _compile(String url) {
    var target = url
        .trim()
        .replaceFirst(
            RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false), '')
        .split(RegExp('[?#]'))
        .first;
    if (target.isEmpty) throw ArgumentError.value(url, 'url');
    final slash = target.indexOf('/');
    if (slash < 0) {
      target = '${target.toLowerCase()}/*';
    } else {
      // Hosts are case-insensitive. Paths are not.
      target =
          target.substring(0, slash).toLowerCase() + target.substring(slash);
    }
    return RegExp('^${target.split('*').map(RegExp.escape).join('.*')}\$');
  }
}

/// Host and explicit port, without credentials.
String endpointHost(Uri uri) =>
    uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
