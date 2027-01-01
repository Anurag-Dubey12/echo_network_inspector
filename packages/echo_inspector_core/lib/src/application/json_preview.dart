import 'dart:convert';

/// A value masked in a preview, with its readable form and position.
typedef HiddenJson = ({int start, int end, String value});

/// Writes indented JSON and masks sensitive keys in a single pass.
///
/// The output matches `JsonEncoder.withIndent('  ')`. Values JSON cannot hold
/// are replaced by a notice and reported through [onIncomplete].
final class JsonPreviewWriter {
  JsonPreviewWriter({
    required this.isSensitive,
    required this.mask,
    required this.onIncomplete,
    this.hidden,
  });

  final bool Function(String key) isSensitive;
  final String mask;
  final void Function() onIncomplete;

  /// Collects masked values for live display when provided.
  final List<HiddenJson>? hidden;
  final _out = StringBuffer();

  static const _maxDepth = 64;
  static final _indents = [
    for (var depth = 0; depth <= _maxDepth + 1; depth++) '\n${'  ' * depth}',
  ];

  String write(Object? value, [int depth = 0]) {
    _value(value, depth);
    return _out.toString();
  }

  void _value(Object? value, int depth) {
    if (depth > _maxDepth) {
      _notice('[Truncated]');
    } else if (value is String) {
      _string(value);
    } else if (value is num) {
      if (value.isFinite) {
        _out.write(value);
      } else {
        _notice('$value');
      }
    } else if (value == null || value is bool) {
      _out.write(value);
    } else if (value is Map) {
      _map(value, depth);
    } else if (value is List) {
      if (value.isEmpty) {
        _out.write('[]');
        return;
      }
      final indent = _indents[depth + 1];
      var separator = '[';
      for (final item in value) {
        _out
          ..write(separator)
          ..write(indent);
        separator = ',';
        _value(item, depth + 1);
      }
      _out
        ..write(_indents[depth])
        ..write(']');
    } else {
      _notice('[Value omitted]');
    }
  }

  void _map(Map<Object?, Object?> value, int depth) {
    final indent = _indents[depth + 1];
    var separator = '{';
    for (final MapEntry(:key, value: item) in value.entries) {
      if (key is! String) {
        onIncomplete();
        continue;
      }
      _out
        ..write(separator)
        ..write(indent);
      separator = ',';
      _string(key);
      _out.write(': ');
      if (isSensitive(key)) {
        _hide(item, depth + 1);
      } else {
        _value(item, depth + 1);
      }
    }
    if (separator == '{') {
      _out.write('{}');
    } else {
      _out
        ..write(_indents[depth])
        ..write('}');
    }
  }

  void _hide(Object? value, int depth) {
    final start = _out.length;
    _string(mask);
    hidden?.add((
      start: start,
      end: _out.length,
      value: JsonPreviewWriter(
        isSensitive: (_) => false,
        mask: mask,
        onIncomplete: () {},
      ).write(value, depth),
    ));
  }

  void _notice(String text) {
    onIncomplete();
    _string(text);
  }

  void _string(String text) {
    for (var index = 0; index < text.length; index++) {
      final unit = text.codeUnitAt(index);
      if (unit < 0x20 ||
          unit == 0x22 ||
          unit == 0x5c ||
          unit >= 0xd800 && unit <= 0xdfff) {
        _out.write(jsonEncode(text));
        return;
      }
    }
    _out
      ..write('"')
      ..write(text)
      ..write('"');
  }
}

/// Puts masked values back into [preview] for a live detail screen.
String revealJson(String preview, List<HiddenJson> hidden) {
  final out = StringBuffer();
  var copied = 0;
  for (final item in hidden) {
    out
      ..write(preview.substring(copied, item.start))
      ..write(item.value);
    copied = item.end;
  }
  out.write(preview.substring(copied));
  return out.toString();
}
