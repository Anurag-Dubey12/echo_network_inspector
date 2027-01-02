import 'dart:convert';
import 'dart:typed_data';

import '../domain/resource_id.dart';
import 'json_preview.dart';
import 'socket_event_fields.dart';
import 'xml_preview.dart';

/// Applies capture policy before data reaches the timeline or an export.
final class CaptureSanitizer {
  CaptureSanitizer({
    required this.maxPayloadBytes,
    required this.capturePlainText,
    required Set<String> sensitiveKeys,
    bool redactSensitiveValues = true,
    this.metadataOnly = false,
  })  : _redacts = redactSensitiveValues,
        _sensitiveKeys = {
          if (redactSensitiveValues)
            for (final key in {..._defaultKeys, ...sensitiveKeys})
              _normalize(key),
        };

  final int maxPayloadBytes;

  /// Leaves out headers, queries, and record IDs, for apps in real use.
  final bool metadataOnly;
  bool get _limited => maxPayloadBytes > 0;
  final bool capturePlainText;
  final Set<String> _sensitiveKeys;
  final bool _redacts;

  Map<String, String> headers(Map<String, Object?> values) {
    if (metadataOnly) return const {};
    return Map.unmodifiable({
      for (final entry in values.entries.take(64))
        _limit(entry.key, 128): _isSensitive(entry.key)
            ? redactedValue
            : _limit(_headerValue(entry.value), 512),
    });
  }

  String? socketEventName(Object? message) {
    for (final entry in socketEventFields(message).entries) {
      if (_isSensitive(entry.key)) continue;
      if (validatedSocketEventName(entry.value) case final name?) return name;
    }
    return null;
  }

  String? restoredSocketEventName(String value) =>
      const ['event', 'type', 'action'].any(_isSensitive)
          ? null
          : validatedSocketEventName(value);

  String label(String value) => _limit(value, 128);

  String details(String value) => _limit(value, 256);
  static final _logKey = RegExp(r'''([A-Za-z0-9_-]+)["']?\s*[:=]\s*''');
  static final _logValue = RegExp(
    r'''"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|(?:Bearer|Basic)\s+[^\s"',;]+|[^\s"',;&}\])]+''',
    caseSensitive: false,
  );
  static final _bearer =
      RegExp(r'\bBearer\s+[A-Za-z0-9._~+/=-]{8,}', caseSensitive: false);

  /// Formats console arguments the way a browser prints them, with secrets
  /// masked in both text and objects.
  String consoleText(Object? value, {required void Function() onIncomplete}) {
    if (value is List) {
      return value
          .map((item) => item is List
              ? payload(item, null, onIncomplete: onIncomplete)
              : consoleText(item, onIncomplete: onIncomplete))
          .join(' ');
    }
    if (value is Map) {
      return payload(value, null, onIncomplete: onIncomplete) ?? '';
    }
    final text = '$value';
    if (value is String && (text.startsWith('{') || text.startsWith('['))) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map || decoded is List) {
          return payload(decoded, null, onIncomplete: onIncomplete) ?? '';
        }
      } on FormatException {
        // Ordinary text can start with a bracket too.
      }
    }
    return logText(text, onIncomplete: onIncomplete);
  }

  /// Keeps readable log text and masks `key: value` pairs and bearer tokens.
  ///
  /// Free text has no reliable structure, so a secret without a recognized key
  /// stays in the log.
  String logText(String text, {required void Function() onIncomplete}) {
    if (_limited && text.length > maxPayloadBytes) {
      text = '${text.substring(0, maxPayloadBytes)}…';
      onIncomplete();
    }
    if (!_redacts) return text;
    final safe = StringBuffer();
    var copied = 0;
    for (final key in _logKey.allMatches(text)) {
      if (key.start < copied || !_isSensitive(key[1]!)) continue;
      final value = _logValue.matchAsPrefix(text, key.end);
      if (value == null) continue;
      safe
        ..write(text.substring(copied, key.end))
        ..write(redactedValue);
      copied = value.end;
    }
    safe.write(text.substring(copied));
    return safe.toString().replaceAll(_bearer, redactedValue);
  }

  static const _defaultKeys = {
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'api_key',
    'password',
    'passwd',
    'token',
    'access_token',
    'refresh_token',
    'id_token',
    'secret',
    'client_secret',
    'credential',
    'credentials',
    'session',
    'session_id',
    'signature',
    'code',
    'auth',
  };
  static const redactedValue = '[REDACTED]';

  static final _separators = RegExp('[^a-z0-9]');

  static String _normalize(String key) =>
      key.toLowerCase().replaceAll(_separators, '');

  // Apps repeat a small set of names, so each is checked once. The limit keeps
  // bodies with generated keys from growing this forever.
  final _checkedKeys = <String, bool>{};

  bool _isSensitive(String key) {
    if (!_redacts) return false;
    final known = _checkedKeys[key];
    if (known != null) return known;
    if (_checkedKeys.length >= 2000) _checkedKeys.clear();
    return _checkedKeys[key] = _sensitiveKeys.contains(_normalize(key));
  }

  bool _exceedsLimit(String text) =>
      _limited &&
      (text.length > maxPayloadBytes ||
          // UTF-8 needs at most three bytes for each code unit.
          text.length * 3 > maxPayloadBytes &&
              utf8.encode(text).length > maxPayloadBytes);

  /// Replaces path segments that can identify a person or a record.
  String path(String value) => value.split('/').map((segment) {
        final personal = isResourceId(segment) ||
            segment.contains('@') ||
            segment.contains('%') ||
            segment.length > 24;
        return personal ? '{id}' : segment;
      }).join('/');

  String url(Uri uri) {
    if (metadataOnly) {
      final origin = uri.host.isEmpty
          ? ''
          : '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
      return _limit('$origin${path(uri.path)}', 2048);
    }
    try {
      final hasSecret = uri.userInfo.isNotEmpty ||
          uri.hasQuery && uri.queryParametersAll.keys.any(_isSensitive);
      if (!hasSecret) return _limit(uri.removeFragment().toString(), 2048);
      final parameters = uri.queryParametersAll.map(
        (key, values) =>
            MapEntry(key, _isSensitive(key) ? [redactedValue] : values),
      );
      final safe = uri
          .replace(
            userInfo: '',
            queryParameters: parameters.isEmpty ? null : parameters,
            fragment: '',
          )
          .removeFragment();
      return _limit(safe.toString(), 2048);
    } on FormatException {
      return '[URL omitted]';
    } on ArgumentError {
      return '[URL omitted]';
    }
  }

  String _headerValue(Object? value) => switch (value) {
        String text => text,
        num number => number.toString(),
        List<String> values =>
          values.take(8).map((item) => _limit(item, 512)).join(', '),
        _ => '',
      };

  String? payload(
    Object? value,
    String? contentType, {
    required void Function() onIncomplete,
    List<HiddenJson>? hidden,
  }) {
    if (value == null) return null;
    String incomplete(String preview) {
      onIncomplete();
      return preview;
    }

    final mediaType = contentType?.split(';').first.trim().toLowerCase() ?? '';
    if (value is Uint8List || value is List<int> && mediaType.isEmpty) {
      final bytes = value as List<int>;
      if (bytes.isEmpty) return null;
      if (mediaType.isEmpty ||
          !(mediaType.startsWith('text/') ||
              mediaType.contains('json') ||
              mediaType == 'application/x-www-form-urlencoded' ||
              mediaType.contains('xml'))) {
        return incomplete('[Binary · ${bytes.length} bytes]');
      }
      if (_limited && bytes.length > maxPayloadBytes) {
        return incomplete('[Payload exceeds capture limit]');
      }
      if (!_limited && mediaType.contains('json')) {
        try {
          final decoded = _jsonBytes.convert(bytes);
          if (decoded is Map || decoded is List) {
            return _formatJson(decoded, onIncomplete, hidden);
          }
        } on FormatException {
          // The text path below reports what was wrong with the body.
        }
      }
      return payload(
        utf8.decode(bytes, allowMalformed: true),
        mediaType,
        onIncomplete: onIncomplete,
        hidden: hidden,
      );
    }
    if (value is String) {
      if (value.isEmpty) return null;
      if (_exceedsLimit(value)) {
        return incomplete('[Payload exceeds capture limit]');
      }
      if (mediaType == 'application/x-www-form-urlencoded') {
        try {
          if (!_limited) {
            return Uri.splitQueryString(value)
                .entries
                .map((entry) =>
                    '${entry.key}=${_isSensitive(entry.key) ? redactedValue : entry.value}')
                .join('\n');
          }
          return incomplete(
            _limit(
              Uri.splitQueryString(value).entries.map((entry) {
                final safe =
                    _isSensitive(entry.key) ? redactedValue : entry.value;
                return '${entry.key}=$safe';
              }).join('\n'),
              maxPayloadBytes,
            ),
          );
        } on FormatException {
          return incomplete('[Invalid form payload omitted]');
        } on ArgumentError {
          return incomplete('[Invalid form payload omitted]');
        }
      }
      if (mediaType.contains('xml') && !mediaType.contains('xhtml')) {
        final xml =
            formatXml(value, isSensitive: _isSensitive, mask: redactedValue);
        if (xml != null) {
          return _exceedsLimit(xml)
              ? incomplete('[Payload exceeds capture limit]')
              : xml;
        }
      }
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map || decoded is List) {
          return _formatJson(decoded, onIncomplete, hidden);
        }
      } on FormatException {
        // Plain-text capture is opt-in.
      }
      return capturePlainText ? value : incomplete('[Text payload omitted]');
    }
    if (value is Map || value is List) {
      return _formatJson(value, onIncomplete, hidden);
    }
    return incomplete('[Payload type omitted]');
  }

  static final _jsonBytes =
      const Utf8Decoder(allowMalformed: true).fuse(const JsonDecoder());

  /// Masked values are added to [hidden] only when bodies have no limit.
  String _formatJson(
    Object? value,
    void Function() onIncomplete,
    List<HiddenJson>? hidden,
  ) {
    if (!_limited) {
      return JsonPreviewWriter(
        isSensitive: _isSensitive,
        mask: redactedValue,
        onIncomplete: onIncomplete,
        hidden: hidden,
      ).write(value);
    }
    return _formatLimitedJson(value, onIncomplete);
  }

  String _formatLimitedJson(Object? value, void Function() onIncomplete) {
    var remaining = maxPayloadBytes;
    String incomplete(String preview) {
      onIncomplete();
      return preview;
    }

    Object? sanitize(Object? item, int depth) {
      if (depth > 12 || remaining <= 0) {
        return incomplete('[Truncated]');
      }
      remaining--;
      if (item is Map) {
        final result = <String, Object?>{};
        for (final entry in item.entries) {
          if (remaining <= 0) {
            onIncomplete();
            break;
          }
          final key = entry.key;
          if (key is! String) {
            onIncomplete();
            continue;
          }
          if (key.length > 128) onIncomplete();
          remaining -= key.length;
          result[_limit(key, 128)] = _isSensitive(key)
              ? redactedValue
              : sanitize(entry.value, depth + 1);
        }
        return result;
      }
      if (item is List) {
        final result = <Object?>[];
        for (final entry in item) {
          if (remaining <= 0) {
            onIncomplete();
            break;
          }
          result.add(sanitize(entry, depth + 1));
        }
        return result;
      }
      if (item is String) {
        if (item.length > remaining) {
          remaining = 0;
          return incomplete('[Truncated]');
        }
        remaining -= item.length;
        return item;
      }
      if (item is num && !item.isFinite) return incomplete(item.toString());
      if (item is num || item is bool || item == null) return item;
      return incomplete('[Value omitted]');
    }

    final json = const JsonEncoder.withIndent('  ').convert(sanitize(value, 0));
    if (_exceedsLimit(json)) {
      return incomplete('[Payload exceeds capture limit]');
    }
    return json;
  }

  static String _limit(String text, int length) =>
      text.length <= length ? text : '${text.substring(0, length)}…';
}
