import 'package:flutter/material.dart';

import '../../inspector_theme.dart';
import '../../models/activity_query.dart';
import '../../models/flow_request_comparison.dart';
import '../../models/inspection_entry.dart';

class FlowRequestRow extends StatelessWidget {
  const FlowRequestRow({super.key, required this.row, this.onTap});

  final FlowRequestComparison row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final entry = row.after ?? row.before!;
    final delta = row.durationChange;
    final theme = Theme.of(context);
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${entry.event.label}  ${entry.title}'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (entry.origin.isNotEmpty) Text(entry.origin),
              Text('Before: ${_summary(row.before)}'),
              Text('After: ${_summary(row.after)}'),
              if (row.highlighted)
                Wrap(
                  spacing: 10,
                  children: [
                    if (row.added)
                      Text('Added',
                          style: TextStyle(color: theme.colorScheme.primary)),
                    if (row.removed) const Text('Removed'),
                    if (row.failed)
                      Text('Failed',
                          style: TextStyle(color: inspectorFailure(context))),
                    if (row.slower && delta != null)
                      Text(
                        'Slower · +${delta.inMilliseconds == 0 ? '${delta.inMicroseconds} µs' : durationLabel(delta)}',
                        style: TextStyle(color: theme.colorScheme.tertiary),
                      ),
                  ],
                ),
            ],
          ),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
        const Divider(height: 1),
      ],
    );
  }

  String _summary(InspectionEntry? entry) {
    if (entry == null) return '—';
    return [
      statusLabel(entry),
      if (entry.duration case final elapsed?) durationLabel(elapsed),
    ].join(' · ');
  }
}
