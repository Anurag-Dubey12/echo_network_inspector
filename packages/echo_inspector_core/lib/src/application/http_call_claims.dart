import 'inspector.dart';

/// Calls an adapter already records, so automatic capture can skip them.
final class HttpCallClaims {
  final _pending = <String, List<HttpCallClaim>>{};

  /// Announces a call just before its client opens the connection.
  HttpCallClaim add(String method, Uri uri) {
    final claim = HttpCallClaim._(this, _key(method, uri));
    _pending.putIfAbsent(claim._id, () => []).add(claim);
    return claim;
  }

  /// Uses up one matching claim. A later identical call is independent.
  bool take(String method, Uri uri) {
    final key = _key(method, uri);
    final claims = _pending[key];
    if (claims == null) return false;
    claims.removeAt(0);
    if (claims.isEmpty) _pending.remove(key);
    return true;
  }

  static String _key(String method, Uri uri) =>
      '${method.toUpperCase()} ${uri.removeFragment()}';
}

final class HttpCallClaim {
  HttpCallClaim._(this._owner, this._id);

  final HttpCallClaims _owner;
  final String _id;

  /// Drops the claim when its call finished without using dart:io.
  void release() {
    final claims = _owner._pending[_id];
    if (claims == null) return;
    claims.remove(this);
    if (claims.isEmpty) _owner._pending.remove(_id);
  }
}

final _claims = Expando<HttpCallClaims>();

HttpCallClaims httpCallClaims(EchoNetworkInspector inspector) =>
    _claims[inspector] ??= HttpCallClaims();
