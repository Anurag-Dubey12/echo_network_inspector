import 'package:flutter/material.dart';

import '../models/flow_request_comparison.dart';
import '../models/flow_run.dart';
import '../widgets/comparison/flow_request_row.dart';
import 'compare_calls_page.dart';

class CompareFlowsPage extends StatefulWidget {
  const CompareFlowsPage({
    super.key,
    required this.before,
    required this.after,
  });

  final FlowRun before;
  final FlowRun after;

  @override
  State<CompareFlowsPage> createState() => _CompareFlowsPageState();
}

class _CompareFlowsPageState extends State<CompareFlowsPage> {
  bool _swapped = false;

  @override
  Widget build(BuildContext context) {
    final before = _swapped ? widget.after : widget.before;
    final after = _swapped ? widget.before : widget.after;
    final rows = compareFlowRequests(before.requests, after.requests);
    final summary = [
      'Added: ${rows.where((row) => row.added).length}',
      'Failed: ${rows.where((row) => row.failed).length}',
      'Slower: ${rows.where((row) => row.slower).length}',
      'Removed: ${rows.where((row) => row.removed).length}',
    ];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Compare flows'),
        actions: [
          IconButton(
            tooltip: 'Swap flows',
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
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 64),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (heading, run) in [
                        ('Before', before),
                        ('After', after)
                      ])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('$heading: ${run.title}'),
                          subtitle: Text(run.description),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Wrap(
                          spacing: 16,
                          runSpacing: 4,
                          children: [
                            for (final metric in summary)
                              Text(metric, style: theme.textTheme.titleSmall),
                          ],
                        ),
                      ),
                      const Divider(),
                    ],
                  );
                }
                final row = rows[index - 1];
                final previous = row.before;
                final current = row.after;
                return FlowRequestRow(
                  row: row,
                  onTap: previous == null || current == null
                      ? null
                      : () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => CompareCallsPage(
                                before: previous,
                                after: current,
                              ),
                            ),
                          ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
