import 'dart:convert';

import 'package:echo_inspector_core/adapter_support.dart'
    show graphQlOperation, isResourceId;
import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// Responses from one endpoint whose fields differ from earlier responses.
typedef ApiChange = ({
  String endpoint,
  List<String> changes,
  InspectionEntry call,
});

/// A body above this size takes too long to read while the list is open.
const _maxBody = 1024 * 1024;

/// An optional field is often missing once, so wait for more evidence.
const _enoughResponses = 2;

/// Finds fields that disappeared, changed type, or became null.
///
/// Each successful JSON response is compared with the earlier ones in the
/// capture, including restored history. Every change is reported once.
List<ApiChange> findApiChanges(List<InspectionEntry> entries) {
  final known = <String, _Shape>{};
  final found = <ApiChange>[];
  for (final entry in entries) {
    if (!entry.isHttp ||
        entry.mocked ||
        entry.pending ||
        entry.failed ||
        (entry.event.statusCode ?? 0) ~/ 100 != 2) {
      continue;
    }
    final endpoint = _endpoint(entry);
    final shape = _shapeOf(entry.event);
    if (endpoint == null || shape == null) continue;
    final baseline = known.putIfAbsent(endpoint, _Shape.new);
    final changes = baseline.changesIn(shape);
    if (changes.isNotEmpty) {
      found.add((endpoint: endpoint, changes: changes, call: entry));
    }
    baseline.learn(shape, reset: changes.isNotEmpty);
  }
  return found;
}

/// Query names and GraphQL operations can select different fields.
String? _endpoint(InspectionEntry entry) {
  final uri = entry.uri;
  if (uri == null || uri.host.isEmpty) return null;
  final path = endpointPath(uri.path);
  String? operation;
  if (entry.event.protocol == NetworkProtocol.graphQl) {
    try {
      operation = graphQlOperation(jsonDecode(entry.sent?.payload ?? ''));
    } on FormatException {
      operation = null;
    }
    if (operation == null || operation.isEmpty) return null;
  }
  final names = uri.queryParametersAll.keys.toList()..sort();
  return [
    '${entry.event.label} ${uri.host}$path',
    if (names.isNotEmpty) '?${names.join('&')}',
    if (operation != null) ' · $operation',
  ].join();
}

/// A path with record IDs replaced, so calls for different records match.
String endpointPath(String path) => path
    .split('/')
    .map((segment) => isResourceId(segment) ? '{id}' : segment)
    .join('/');

final _shapes = Expando<_Shape>();
final _unreadable = Expando<bool>();

/// Live updates reuse events, so each body is parsed once.
_Shape? _shapeOf(NetworkEvent event) {
  final known = _shapes[event];
  if (known != null || _unreadable[event] == true) return known;
  final body = event.payload;
  if (body != null &&
      body.length <= _maxBody &&
      event.payloadIncomplete != true &&
      (body.startsWith('{') || body.startsWith('['))) {
    try {
      return _shapes[event] = _Shape()..read(jsonDecode(body));
    } on FormatException {
      // Not JSON after all.
    }
  }
  _unreadable[event] = true;
  return null;
}

/// How often each object and field appears, and with which types.
final class _Shape {
  final _objects = <String, int>{};
  final _fields = <String, _Field>{};
  int _responses = 0;

  void read(Object? value) {
    _responses = 1;
    _read(value, '');
  }

  void _read(Object? value, String path) {
    if (value is List) {
      for (final item in value) {
        _read(item, '$path[]');
      }
    } else if (value is Map) {
      _objects.update(path, (count) => count + 1, ifAbsent: () => 1);
      for (final MapEntry(:key, value: item) in value.entries) {
        // Objects keyed by record have no fixed field names.
        if (isResourceId('$key')) continue;
        final name = path.isEmpty ? '$key' : '$path.$key';
        _fields.putIfAbsent(name, () => _Field(path))
          ..count += 1
          ..add(item);
        _read(item, name);
      }
    }
  }

  List<String> changesIn(_Shape next) {
    final changes = <String>[];
    for (final MapEntry(key: name, value: field) in _fields.entries) {
      final now = next._fields[name];
      final settled = _responses >= _enoughResponses;
      if (now == null) {
        final always = field.count == _objects[field.parent];
        if (settled && always && next._objects.containsKey(field.parent)) {
          changes.add('$name is missing');
        }
        continue;
      }
      final added = now.types.difference(field.types);
      if (field.types.isNotEmpty && added.isNotEmpty) {
        changes.add(
            '$name was ${field.types.join(' or ')}, now ${added.join(' or ')}');
      } else if (settled && now.hasNull && !field.hasNull) {
        changes.add('$name is null');
      }
    }
    return changes;
  }

  /// After a change the new response becomes the expected one.
  void learn(_Shape next, {required bool reset}) {
    if (reset) {
      _responses = 0;
      _objects.clear();
      _fields.clear();
    }
    _responses++;
    next._objects.forEach((path, count) =>
        _objects.update(path, (known) => known + count, ifAbsent: () => count));
    next._fields.forEach((name, field) =>
        _fields.putIfAbsent(name, () => _Field(field.parent)).merge(field));
  }
}

final class _Field {
  _Field(this.parent);

  final String parent;
  final types = <String>{};
  int count = 0;
  bool hasNull = false;

  void add(Object? value) {
    final type = switch (value) {
      null => null,
      // A masked value hides its original type.
      '[REDACTED]' => null,
      num() => 'a number',
      bool() => 'true or false',
      String() => 'text',
      List() => 'a list',
      _ => 'an object',
    };
    if (type != null) types.add(type);
    hasNull = hasNull || value == null;
  }

  void merge(_Field other) {
    types.addAll(other.types);
    count += other.count;
    hasNull = hasNull || other.hasNull;
  }
}
