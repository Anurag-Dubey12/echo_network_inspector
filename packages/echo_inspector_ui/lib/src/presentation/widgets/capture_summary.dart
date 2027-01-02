import 'package:flutter/material.dart';

import '../models/inspection_entry.dart';

/// One line with the size and health of the current capture.
class CaptureSummary extends StatelessWidget {
  const CaptureSummary({
    super.key,
    required this.entries,
    required this.dropped,
    required this.imported,
  });

  final List<InspectionEntry> entries;
  final int dropped;
  final bool imported;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failures = entries.where((row) => row.failed).length;
    final logs = entries.where((row) => row.isConsole).length;
    final traffic = entries.length - logs;
    final pending = entries.where((row) => row.pending).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 7, 16, 9),
      child: Text(
        [
          '$traffic ${traffic == 1 ? 'entry' : 'entries'}',
          '$pending ${imported ? 'pending at capture' : 'in flight'}',
          '$failures ${failures == 1 ? 'error' : 'errors'}',
          if (logs > 0) '$logs ${logs == 1 ? 'log' : 'logs'}',
          if (dropped > 0) '$dropped dropped',
        ].join('   ·   '),
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
