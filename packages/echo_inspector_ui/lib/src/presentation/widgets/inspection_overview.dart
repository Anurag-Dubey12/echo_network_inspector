import 'dart:math' as math;

import 'package:echo_inspector_core/echo_inspector_core.dart'
    show GraphQlOutcome;
import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import '../models/inspection_entry.dart';
import 'entry_tile.dart';

class CaptureWaterfall extends StatelessWidget {
  const CaptureWaterfall({
    super.key,
    required this.entries,
    required this.onTap,
  });

  final List<InspectionEntry> entries;
  final ValueChanged<InspectionEntry> onTap;

  @override
  Widget build(BuildContext context) {
    final ordered = [...entries]..sort((a, b) => a.start.compareTo(b.start));
    final origin = ordered.first.start;
    final range = ordered.fold<int>(
      1,
      (latest, row) => math.max(
        latest,
        row.start.difference(origin).inMicroseconds +
            (row.duration?.inMicroseconds ?? 0),
      ),
    );
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Capture time'),
              Text('0 ms to ${durationLabel(Duration(microseconds: range))}'),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            itemCount: ordered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final entry = ordered[index];
              final accent = entryAccent(context, entry);
              final start =
                  (entry.start.difference(origin).inMicroseconds / range).clamp(
                    0.0,
                    1.0,
                  );
              final span = ((entry.duration?.inMicroseconds ?? 0) / range)
                  .clamp(0.0, 1.0);
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onTap(entry),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final width = box.maxWidth;
                            final thickness = span == 0 ? 7.0 : 11.0;
                            return Container(
                              height: 16,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  Positioned(
                                    left: math.min(
                                      width * start,
                                      math.max(0.0, width - thickness),
                                    ),
                                    width: math.min(
                                      width,
                                      math.max(thickness, width * span),
                                    ),
                                    height: thickness,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: accent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          entry.duration == null
                              ? '—'
                              : durationLabel(entry.duration!),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class CaptureStatistics extends StatelessWidget {
  const CaptureStatistics({super.key, required this.entries});

  final List<InspectionEntry> entries;

  @override
  Widget build(BuildContext context) {
    final calls = entries.where((entry) => entry.isHttp).toList();
    final completed = calls
        .where((call) => !call.pending && !call.cancelled)
        .toList();
    final outcomeKnown = completed.where(
      (call) => !call.graphQlOutcomeUnavailable,
    );
    final timings =
        completed.map((call) => call.duration?.inMicroseconds).nonNulls.toList()
          ..sort();
    final average = timings.isEmpty
        ? null
        : timings.reduce((a, b) => a + b) ~/ timings.length;
    final p95 = timings.isEmpty
        ? null
        : timings[(timings.length * .95).ceil() - 1];
    final successes = outcomeKnown
        .where(
          (call) =>
              !call.failed &&
              !call.partial &&
              (call.event.statusCode ?? 0) ~/ 100 == 2,
        )
        .length;
    final statuses = <String, int>{};
    final methods = <String, int>{};
    for (final call in calls) {
      final status = call.event.statusCode;
      final label = call.pending
          ? 'Pending'
          : call.cancelled
          ? 'Cancelled'
          : call.event.graphQlOutcome == GraphQlOutcome.failure
          ? 'GraphQL error'
          : call.partial && !call.failed
          ? 'GraphQL partial'
          : call.graphQlOutcomeUnavailable
          ? 'GraphQL outcome unavailable'
          : call.failed && (status ?? 0) < 400
          ? 'Transport error'
          : status == null
          ? 'Unavailable'
          : '${status ~/ 100}xx';
      statuses.update(label, (n) => n + 1, ifAbsent: () => 1);
      methods.update(call.event.label, (n) => n + 1, ifAbsent: () => 1);
    }
    final metrics = {
      'HTTP calls': '${calls.length}',
      'In flight': '${calls.where((call) => call.pending).length}',
      'Success rate': outcomeKnown.isEmpty
          ? '—'
          : '${(100 * successes / outcomeKnown.length).toStringAsFixed(1)}%',
      'Average': average == null
          ? '—'
          : durationLabel(Duration(microseconds: average)),
      'p95': p95 == null ? '—' : durationLabel(Duration(microseconds: p95)),
      'Longest call': timings.isEmpty
          ? '—'
          : durationLabel(Duration(microseconds: timings.last)),
      'Failed calls': '${calls.where((entry) => entry.failed).length}',
      'Other captured events': '${entries.length - calls.length}',
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 72),
      children: [
        for (final metric in metrics.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Expanded(child: Text(metric.key)),
                Text(
                  metric.value,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
        const Divider(),
        if (calls.isNotEmpty) ...[
          _Distribution(
            title: 'HTTP outcomes',
            counts: statuses,
            total: calls.length,
            statusColors: true,
          ),
          _Distribution(title: 'Methods', counts: methods, total: calls.length),
        ],
      ],
    );
  }
}

class _Distribution extends StatelessWidget {
  const _Distribution({
    required this.title,
    required this.counts,
    required this.total,
    this.statusColors = false,
  });

  final String title;
  final Map<String, int> counts;
  final int total;
  final bool statusColors;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          for (final count in counts.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(flex: 2, child: Text(count.key)),
                  Expanded(
                    flex: 3,
                    child: LinearProgressIndicator(
                      value: count.value / total,
                      color: statusColors
                          ? switch (count.key) {
                              '4xx' ||
                              '5xx' ||
                              'GraphQL error' ||
                              'Transport error' => inspectorFailure,
                              '2xx' => inspectorSuccess,
                              'Pending' ||
                              '3xx' ||
                              'GraphQL partial' => colors.tertiary,
                              'GraphQL outcome unavailable' ||
                              'Cancelled' => colors.onSurfaceVariant,
                              _ => colors.primary,
                            }
                          : null,
                      backgroundColor: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  SizedBox(
                    width: 78,
                    child: Text(
                      '${count.value} · ${(100 * count.value / total).round()}%',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
