import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'inspection_entry.dart';

/// A short burst of calls to one endpoint or to a family of resource IDs.
final class TrafficInsight {
  TrafficInsight({
    required this.possibleNPlusOne,
    required this.endpoint,
    required List<InspectionEntry> calls,
  }) : calls = List.unmodifiable(calls);

  final bool possibleNPlusOne;
  final String endpoint;
  final List<InspectionEntry> calls;
}

final _resourceId = RegExp(
  r'^(?:\d+|[0-9a-f]{24}|[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$',
  caseSensitive: false,
);
final _idKey = RegExp(r'(?:^id$|[_-]id$|Id$|ID$)');
const _window = Duration(seconds: 2);

/// Whether a path segment looks like a record ID.
bool isResourceId(String segment) => _resourceId.hasMatch(segment);

/// Finds repeated successful reads and likely fan-out within the same context.
List<TrafficInsight> findTrafficInsights(List<InspectionEntry> entries) {
  final buckets = <({Object context, String endpoint, bool fanOut}),
      List<({InspectionEntry call, String identity})>>{};
  for (final call in entries) {
    final request = call.sent;
    if (request == null ||
        call.pending ||
        call.failed ||
        call.cancelled ||
        request.protocol != NetworkProtocol.http ||
        request.isNative ||
        call.event.protocol != NetworkProtocol.http ||
        !const {'GET', 'HEAD'}.contains(request.label) ||
        (call.event.statusCode ?? 0) ~/ 100 != 2 ||
        request.payload != null ||
        (request.bodyBytes ?? 0) > 0) {
      continue;
    }
    final uri = Uri.tryParse(request.url ?? '');
    if (uri == null ||
        uri.host.isEmpty ||
        !const {'https', 'http'}.contains(uri.scheme)) {
      continue;
    }
    final parameters = uri.queryParametersAll;
    if (parameters.values.expand((values) => values).any(
          (value) =>
              value.contains('[REDACTED]') || value.contains('[OMITTED]'),
        )) {
      continue;
    }
    final names = parameters.keys.toList()..sort();
    final sorted = {for (final name in names) name: parameters[name]!};
    final context = (request.source, request.client, request.trace?.id);
    void add(Uri address, {String? identity}) {
      final endpoint = '${request.label} $address'.replaceAll(
        '%7Bid%7D',
        '{id}',
      );
      final key = (
        context: context,
        endpoint: endpoint,
        fanOut: identity != null,
      );
      buckets.putIfAbsent(key, () => []).add((
        call: call,
        identity: identity ?? '',
      ));
    }

    final normalized = uri.replace(
      queryParameters: sorted.isEmpty ? null : sorted,
    );
    add(normalized);
    final segments = normalized.pathSegments;
    for (var index = 0; index < segments.length; index++) {
      final id = segments[index];
      if (!_resourceId.hasMatch(id)) continue;
      final template = [...segments]..[index] = '{id}';
      add(normalized.replace(pathSegments: template), identity: id);
    }
    for (final name in names) {
      final values = sorted[name]!;
      if (values.length != 1 ||
          !_idKey.hasMatch(name) ||
          !_resourceId.hasMatch(values.single)) {
        continue;
      }
      add(
        normalized.replace(
          queryParameters: {
            ...sorted,
            name: ['{id}'],
          },
        ),
        identity: values.single,
      );
    }
  }

  final insights = <TrafficInsight>[];
  for (final MapEntry(key: key, value: matches) in buckets.entries) {
    matches.sort((a, b) => a.call.start.compareTo(b.call.start));
    var first = 0;
    while (first < matches.length) {
      var end = first + 1;
      while (end < matches.length &&
          matches[end].call.start.difference(matches[first].call.start) <=
              _window) {
        end++;
      }
      final burst = matches.getRange(first, end);
      if (key.fanOut
          ? burst.map((match) => match.identity).toSet().length >= 3
          : end - first >= 2) {
        insights.add(
          TrafficInsight(
            possibleNPlusOne: key.fanOut,
            endpoint: key.endpoint,
            calls: burst.map((match) => match.call).toList(),
          ),
        );
      }
      first = end;
    }
  }
  insights.sort((a, b) => b.calls.last.start.compareTo(a.calls.last.start));
  return insights;
}
