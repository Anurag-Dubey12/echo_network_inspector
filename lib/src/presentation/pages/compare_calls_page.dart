import 'package:flutter/material.dart';

import '../models/activity_query.dart';
import '../models/inspection_entry.dart';

class CompareCallsPage extends StatelessWidget {
  const CompareCallsPage({
    super.key,
    required this.before,
    required this.after,
  });

  final InspectionEntry before;
  final InspectionEntry after;

  @override
  Widget build(BuildContext context) {
    final left = _fields(before);
    final right = _fields(after);
    final changes = {
      ...left.keys,
      ...right.keys,
    }.where((key) => left[key] != right[key]).toList();
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Compare calls')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              '${before.event.label} ${before.title}  vs  ${after.event.label} ${after.title}',
            ),
            const SizedBox(height: 9),
            Text(
              changes.isEmpty
                  ? 'Captured fields match'
                  : '${changes.length} changed ${changes.length == 1 ? 'field' : 'fields'}',
            ),
            for (final field in changes)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(field, style: Theme.of(context).textTheme.titleSmall),
                    _Value(
                      label: 'First call',
                      value: left[field],
                      color: colors.error,
                    ),
                    _Value(
                      label: 'Second call',
                      value: right[field],
                      color: colors.primary,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Map<String, String> _fields(InspectionEntry entry) => {
    'Status': statusLabel(entry),
    if (entry.duration case final duration?)
      'Duration': durationLabel(duration),
    'Address': ?entry.event.url,
    for (final header
        in entry.request?.headers.entries ?? const <MapEntry<String, String>>[])
      'Request header · ${header.key.toLowerCase()}': header.value,
    for (final header in entry.event.headers.entries)
      'Response header · ${header.key.toLowerCase()}': header.value,
    'Request preview': ?entry.sent?.payload,
    'Response preview': ?entry.result?.payload,
    'Details': ?entry.result?.details,
  };
}

class _Value extends StatelessWidget {
  const _Value({required this.label, required this.value, required this.color});

  final String label;
  final String? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
        SelectableText(
          value ?? 'Unavailable',
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      ],
    ),
  );
}
