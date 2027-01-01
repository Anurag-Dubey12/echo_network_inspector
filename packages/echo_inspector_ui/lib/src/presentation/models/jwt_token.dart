import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// A readable JSON Web Token. Its signature is never checked.
final class JwtToken {
  JwtToken._(this.source, this.header, this.claims);

  /// Reads [token], or returns null when it is not a JSON Web Token.
  static JwtToken? parse(String token, String source) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final header = _decode(parts[0]);
    final claims = _decode(parts[1]);
    return header == null || claims == null
        ? null
        : JwtToken._(source, header, claims);
  }

  /// Where the token was found, such as `authorization header`.
  final String source;
  final Map<String, Object?> header;
  final Map<String, Object?> claims;

  DateTime? get expiresAt => _time('exp');
  DateTime? get issuedAt => _time('iat');

  DateTime? _time(String claim) => switch (claims[claim]) {
        final num seconds when seconds.isFinite && seconds.abs() < 1e11 =>
          DateTime.fromMillisecondsSinceEpoch((seconds * 1000).round()),
        _ => null,
      };

  static Map<String, Object?>? _decode(String part) {
    try {
      final json = utf8.decode(base64Url.decode(base64Url.normalize(part)));
      final decoded = jsonDecode(json);
      return decoded is Map<String, Object?> ? decoded : null;
    } on FormatException {
      return null;
    }
  }
}

final _pattern =
    RegExp(r'eyJ[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]{4,}\.[A-Za-z0-9_-]*');
const _maxBody = 256 * 1024;
final _found = Expando<List<JwtToken>>();

/// Finds tokens in the real values of a live call.
///
/// Nothing found here reaches copies, exports, or saved history.
List<JwtToken> findTokens(
  InspectionEntry entry,
  EchoNetworkInspector inspector,
) =>
    _found[entry] ??= _search(entry, inspector);

List<JwtToken> _search(InspectionEntry entry, EchoNetworkInspector inspector) {
  final tokens = <String, JwtToken>{};
  void search(String text, String source) {
    for (final match in _pattern.allMatches(text)) {
      final value = match[0]!;
      if (tokens.containsKey(value)) continue;
      if (JwtToken.parse(value, source) case final token?) {
        tokens[value] = token;
      }
    }
  }

  for (final (event, side) in [
    (entry.sent, 'Request'),
    (entry.result ?? (entry.isHttp ? null : entry.event), 'Response'),
  ]) {
    if (event == null) continue;
    for (final header in inspector.headersForDisplay(event).entries) {
      search(header.value, '$side header: ${header.key}');
    }
    if ((event.payload?.length ?? 0) > _maxBody) continue;
    search(inspector.payloadForDisplay(event) ?? '', '$side body');
  }
  return tokens.values.toList();
}
