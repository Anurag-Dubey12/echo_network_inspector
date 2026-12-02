import 'package:flutter/material.dart';

import '../../models/activity_query.dart';
import '../../models/inspection_entry.dart';
import '../entry_tile.dart';

/// Identifies each captured entry and its status in a comparison.
class ComparedEntrySummary extends StatelessWidget {
  const ComparedEntrySummary({
    super.key,
    required this.label,
    required this.entry,
  });

  final String label;
  final InspectionEntry entry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '${entry.event.label}  ${entry.path.isEmpty ? entry.event.protocol.displayName : entry.path}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            statusLabel(entry),
            textAlign: TextAlign.end,
            style: TextStyle(color: entryAccent(context, entry)),
          ),
        ),
      ],
    ),
  );
}
