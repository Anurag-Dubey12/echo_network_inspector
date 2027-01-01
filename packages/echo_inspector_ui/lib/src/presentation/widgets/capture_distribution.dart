import 'package:flutter/material.dart';

import '../inspector_theme.dart';

/// Displays the count and proportion of each bucket in a capture statistic.
class CaptureDistribution extends StatelessWidget {
  const CaptureDistribution({
    super.key,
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
                              'Transport error' =>
                                inspectorFailure(context),
                              '2xx' => inspectorSuccess(context),
                              'Pending' ||
                              '3xx' ||
                              'GraphQL partial' =>
                                colors.tertiary,
                              'GraphQL outcome unavailable' ||
                              'Cancelled' =>
                                colors.onSurfaceVariant,
                              _ => colors.primary,
                            }
                          : null,
                      backgroundColor: inspectorSurfaceHigh(context),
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
