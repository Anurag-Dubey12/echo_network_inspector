import 'dart:convert';

/// Extracts bounded event previews from a copy of an HTTP response stream.
///
/// Parsing happens at the byte level so a large or unterminated line cannot
/// make the inspector buffer the full response. The caller forwards every
/// original byte independently of this decoder.
final class SseDecoder {
  SseDecoder(this.limit, this.onEvent);

  final int limit;
  final void Function(String? name, String data) onEvent;
  final _line = <int>[];
  final _data = StringBuffer();
  String? _name;
  bool _hasData = false;
  bool _overflow = false;
  bool _skipLf = false;
  bool _firstLine = true;
  bool _commentLine = false;
  int _size = 0;

  void add(List<int> chunk) {
    for (final byte in chunk) {
      if (_skipLf) {
        _skipLf = false;
        if (byte == 10) continue;
      }
      if (byte == 10 || byte == 13) {
        _endLine();
        _skipLf = byte == 13;
      } else if (!_commentLine) {
        // Comments carry no event data. Keep only enough prefix to recognize
        // a colon, including after a UTF-8 BOM split across chunks.
        if (byte == 58 &&
            (_line.isEmpty ||
                _firstLine &&
                    _line.length == 3 &&
                    _line[0] == 239 &&
                    _line[1] == 187 &&
                    _line[2] == 191)) {
          _commentLine = true;
        } else if (limit == 0 ||
            _line.length <= limit ||
            _firstLine && _line.length < 3) {
          _line.add(byte);
        }
      }
    }
  }

  void _endLine() {
    if (_commentLine) {
      _commentLine = false;
      _firstLine = false;
      _line.clear();
      return;
    }
    if (_line.isEmpty) {
      if (_hasData && !_overflow) onEvent(_name, _data.toString());
      _data.clear();
      _name = null;
      _hasData = false;
      _overflow = false;
      _size = 0;
      _firstLine = false;
      return;
    }
    if (limit > 0 && _line.length > limit) {
      _overflow = true;
      _line.clear();
      _firstLine = false;
      return;
    }

    var line = utf8.decode(_line, allowMalformed: true);
    final byteLength = _line.length;
    _line.clear();
    if (_firstLine && line.startsWith('\uFEFF')) line = line.substring(1);
    _firstLine = false;
    final separator = line.indexOf(':');
    final field = separator < 0 ? line : line.substring(0, separator);
    var value = separator < 0 ? '' : line.substring(separator + 1);
    if (value.startsWith(' ')) value = value.substring(1);

    if (field == 'event') {
      _name = value;
    } else if (field == 'data') {
      _size += byteLength + 1;
      if (limit > 0 && _size > limit) {
        _overflow = true;
        return;
      }
      if (_hasData) _data.write('\n');
      _data.write(value);
      _hasData = true;
    }
  }
}
