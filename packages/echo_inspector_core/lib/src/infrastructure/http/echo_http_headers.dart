import 'dart:io';

/// Headers that exist before, or without, a real connection.
///
/// dart:io has no public constructor for its own headers.
final class EchoHttpHeaders implements HttpHeaders {
  EchoHttpHeaders([Map<String, List<String>> values = const {}]) {
    values.forEach((name, items) => set(name, items));
  }

  final _values = <String, List<String>>{};
  final _names = <String, String>{};
  @override
  bool persistentConnection = true;

  /// Header names as the app wrote them, for a faithful copy.
  void copyTo(HttpHeaders target) {
    for (final MapEntry(key: name, value: items) in _values.entries) {
      // dart:io derives the framing headers from the body it sends.
      if (name == HttpHeaders.contentLengthHeader ||
          name == HttpHeaders.transferEncodingHeader) {
        continue;
      }
      target.set(
        _names[name] ?? name,
        items.length == 1 ? items.single : items,
        preserveHeaderCase: _names.containsKey(name),
      );
    }
  }

  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];

  @override
  String? value(String name) {
    final items = this[name];
    if (items == null || items.isEmpty) return null;
    if (items.length > 1) {
      throw HttpException('More than one value for header $name');
    }
    return items.single;
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = name.toLowerCase();
    if (preserveHeaderCase && name != key) {
      _names[key] = name;
    } else {
      _names.remove(key);
    }
    final items = _values.putIfAbsent(key, () => []);
    if (value is Iterable) {
      items.addAll([for (final item in value) _text(item as Object)]);
    } else {
      items.add(_text(value));
    }
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values.remove(name.toLowerCase());
    add(name, value, preserveHeaderCase: preserveHeaderCase);
  }

  @override
  void remove(String name, Object value) {
    final items = this[name];
    if (items == null) return;
    items.remove(_text(value));
    if (items.isEmpty) removeAll(name);
  }

  @override
  void removeAll(String name) {
    _values.remove(name.toLowerCase());
    _names.remove(name.toLowerCase());
  }

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _values.forEach((name, items) => action(_names[name] ?? name, items));

  @override
  void noFolding(String name) {}

  @override
  void clear() {
    _values.clear();
    _names.clear();
  }

  @override
  int get contentLength =>
      int.tryParse(_values[HttpHeaders.contentLengthHeader]?.first ?? '') ?? -1;
  @override
  set contentLength(int value) => value < 0
      ? removeAll(HttpHeaders.contentLengthHeader)
      : set(HttpHeaders.contentLengthHeader, value);

  @override
  bool get chunkedTransferEncoding =>
      _values[HttpHeaders.transferEncodingHeader]?.contains('chunked') ?? false;
  @override
  set chunkedTransferEncoding(bool value) => value
      ? set(HttpHeaders.transferEncodingHeader, 'chunked')
      : removeAll(HttpHeaders.transferEncodingHeader);

  @override
  ContentType? get contentType {
    final text = _values[HttpHeaders.contentTypeHeader]?.first;
    return text == null ? null : ContentType.parse(text);
  }

  @override
  set contentType(ContentType? value) =>
      _setOrRemove(HttpHeaders.contentTypeHeader, value);

  @override
  String? get host => _values[HttpHeaders.hostHeader]?.first.split(':').first;
  @override
  set host(String? value) => _setHost(value, port);
  @override
  int? get port {
    final parts = _values[HttpHeaders.hostHeader]?.first.split(':');
    return parts == null || parts.length < 2 ? null : int.tryParse(parts.last);
  }

  @override
  set port(int? value) => _setHost(host, value);

  void _setHost(String? host, int? port) => _setOrRemove(
        HttpHeaders.hostHeader,
        host == null || port == null ? host : '$host:$port',
      );

  @override
  DateTime? get date => _date(HttpHeaders.dateHeader);
  @override
  set date(DateTime? value) => _setOrRemove(HttpHeaders.dateHeader, value);
  @override
  DateTime? get expires => _date(HttpHeaders.expiresHeader);
  @override
  set expires(DateTime? value) =>
      _setOrRemove(HttpHeaders.expiresHeader, value);
  @override
  DateTime? get ifModifiedSince => _date(HttpHeaders.ifModifiedSinceHeader);
  @override
  set ifModifiedSince(DateTime? value) =>
      _setOrRemove(HttpHeaders.ifModifiedSinceHeader, value);

  DateTime? _date(String name) {
    final text = _values[name]?.first;
    if (text == null) return null;
    try {
      return HttpDate.parse(text);
    } on HttpException {
      return null;
    }
  }

  void _setOrRemove(String name, Object? value) =>
      value == null ? removeAll(name) : set(name, value);

  static String _text(Object value) =>
      value is DateTime ? HttpDate.format(value) : '$value';

  @override
  String toString() => [
        for (final entry in _values.entries)
          '${_names[entry.key] ?? entry.key}: ${entry.value.join(', ')}',
      ].join('\n');
}
