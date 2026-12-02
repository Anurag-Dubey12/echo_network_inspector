import 'package:flutter/material.dart';

import '../models/entry_comparison.dart';
import '../models/inspection_entry.dart';
import '../widgets/comparison/compared_entry_summary.dart';
import '../widgets/comparison/comparison_change_row.dart';

class CompareCallsPage extends StatefulWidget {
  const CompareCallsPage({
    super.key,
    required this.before,
    required this.after,
  });

  final InspectionEntry before;
  final InspectionEntry after;

  @override
  State<CompareCallsPage> createState() => _CompareCallsPageState();
}

class _CompareCallsPageState extends State<CompareCallsPage> {
  bool _swapped = false;

  @override
  Widget build(BuildContext context) {
    final before = _swapped ? widget.after : widget.before;
    final after = _swapped ? widget.before : widget.after;
    final sections = compareEntries(before, after);
    final count = sections.values.fold(
      0,
      (total, changes) => total + changes.length,
    );
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          before.isHttp && after.isHttp ? 'Compare calls' : 'Compare traffic',
        ),
        actions: [
          IconButton(
            tooltip: 'Swap entries',
            onPressed: () => setState(() => _swapped = !_swapped),
            icon: const Icon(Icons.swap_vert_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 64),
              children: [
                ComparedEntrySummary(label: 'Before', entry: before),
                ComparedEntrySummary(label: 'After', entry: after),
                const Divider(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    count == 0
                        ? 'Captured fields match'
                        : '$count changed ${count == 1 ? 'field' : 'fields'}',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                for (final section in sections.entries) ...[
                  const Divider(height: 24),
                  Text(
                    section.key,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  for (final change in section.value)
                    ComparisonChangeRow(
                      key: ValueKey((section.key, change.label)),
                      change: change,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
