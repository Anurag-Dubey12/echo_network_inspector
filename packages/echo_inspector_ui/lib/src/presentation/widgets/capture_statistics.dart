import 'package:echo_inspector_core/echo_inspector_core.dart'
    show GraphQlOutcome, NetworkPhase, NetworkProtocol;
import 'package:flutter/material.dart';

import '../models/inspection_entry.dart';
import 'capture_distribution.dart';
import '../models/traffic_insight.dart';
import 'traffic_insights.dart';

/// Summarizes captured HTTP outcomes, request timings, and stream timings.
class CaptureStatistics extends StatelessWidget {
  const CaptureStatistics({
    super.key,
    required this.entries,
    required this.onOpen,
  });

  final List<InspectionEntry> entries;
  final ValueChanged<InspectionEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final calls = entries.where((entry) => entry.isHttp).toList();
    final completed =
        calls.where((call) => !call.pending && !call.cancelled).toList();
    final outcomeKnown = completed.where(
      (call) => !call.graphQlOutcomeUnavailable,
    );
    final timings = completed
        .where(
          (call) => call.event.protocol != NetworkProtocol.serverSentEvents,
        )
        .map((call) => call.duration?.inMicroseconds)
        .nonNulls
        .toList()
      ..sort();
    final average = timings.isEmpty
        ? null
        : timings.reduce((a, b) => a + b) ~/ timings.length;
    final streams = calls.where(
      (call) => call.event.protocol == NetworkProtocol.serverSentEvents,
    );
    final streamHeaders = streams.map(
      (call) =>
          call.event.headersElapsed ??
          // Older SSE captures only have a header measurement on a response.
          (call.event.phase == NetworkPhase.response ? call.duration : null),
    );
    final streamLifetimes = streams.map((call) => call.event.streamElapsed);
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
      'Average (non-SSE)': average == null
          ? '—'
          : durationLabel(Duration(microseconds: average)),
      'p95 (non-SSE)': _formatP95(timings),
      'Longest non-SSE call': timings.isEmpty
          ? '—'
          : durationLabel(Duration(microseconds: timings.last)),
      if (streams.isNotEmpty) ...{
        'SSE time to headers p95': _formatP95(
          streamHeaders.nonNulls
              .map((duration) => duration.inMicroseconds)
              .toList()
            ..sort(),
        ),
        'SSE lifetime p95': _formatP95(
          streamLifetimes.nonNulls
              .map((duration) => duration.inMicroseconds)
              .toList()
            ..sort(),
        ),
      },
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
          CaptureDistribution(
            title: 'HTTP outcomes',
            counts: statuses,
            total: calls.length,
            statusColors: true,
          ),
          CaptureDistribution(
            title: 'Methods',
            counts: methods,
            total: calls.length,
          ),
          TrafficInsights(insights: findTrafficInsights(calls), onOpen: onOpen),
        ],
      ],
    );
  }
}

String _formatP95(List<int> sortedTimings) => sortedTimings.isEmpty
    ? '—'
    : durationLabel(
        Duration(
          microseconds: sortedTimings[(sortedTimings.length * .95).ceil() - 1],
        ),
      );
