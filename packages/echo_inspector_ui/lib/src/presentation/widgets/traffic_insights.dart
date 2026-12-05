import 'package:flutter/material.dart';

import '../models/inspection_entry.dart';
import '../models/traffic_insight.dart';
import 'entry_tile.dart';

/// Opens the calls behind each heuristic so the user can inspect them.
class TrafficInsights extends StatelessWidget {
  const TrafficInsights({
    super.key,
    required this.insights,
    required this.onOpen,
  });

  final List<TrafficInsight> insights;
  final ValueChanged<InspectionEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    if (insights.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Repeated traffic',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final insight in insights)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_label(insight)),
              subtitle: Text(
                insight.endpoint,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final call = await showModalBottomSheet<InspectionEntry>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (context) => SafeArea(
                    child: FractionallySizedBox(
                      heightFactor: .65,
                      child: ListView(
                        children: [
                          ListTile(
                            title: Text(_label(insight)),
                            subtitle: Text(insight.endpoint),
                          ),
                          for (final call in insight.calls)
                            EntryTile(
                              entry: call,
                              onTap: () => Navigator.pop(context, call),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
                if (context.mounted && call != null) onOpen(call);
              },
            ),
        ],
      ),
    );
  }

  String _label(TrafficInsight insight) =>
      '${insight.possibleNPlusOne ? 'Possible N+1' : 'Repeated request'} · ${insight.calls.length} calls';
}
