import 'package:flutter/material.dart';

import '../enums/problem_kind.dart';
import '../models/inspection_entry.dart';
import '../models/network_problem.dart';
import 'entry_tile.dart';

/// Lists likely problems with a suggested fix and the calls behind each one.
class CaptureProblems extends StatelessWidget {
  const CaptureProblems({
    super.key,
    required this.entries,
    required this.onOpen,
  });

  final List<InspectionEntry> entries;
  final ValueChanged<InspectionEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final problems = findNetworkProblems(entries);
    if (problems.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'No problems found.\nECHO looks for slow, large, failing, and repeated calls, and for changed responses.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: problems.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, indent: 16, endIndent: 16),
      itemBuilder: (context, index) {
        final problem = problems[index];
        return ListTile(
          isThreeLine: true,
          leading: Icon(
            _icon(problem.kind),
            color: problem.kind == ProblemKind.failing
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.primary,
          ),
          title: Text('${problem.kind.title} · ${problem.summary}'),
          subtitle: Text('${problem.endpoint}\n${problem.kind.suggestion}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showCalls(context, problem),
        );
      },
    );
  }

  Future<void> _showCalls(BuildContext context, NetworkProblem problem) async {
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
                title: Text('${problem.kind.title} · ${problem.summary}'),
                subtitle: Text(problem.endpoint),
              ),
              for (final call in problem.calls)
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
  }

  IconData _icon(ProblemKind kind) => switch (kind) {
        ProblemKind.failing => Icons.error_outline,
        ProblemKind.refreshLoop => Icons.sync_problem,
        ProblemKind.changed => Icons.difference_outlined,
        ProblemKind.slow => Icons.hourglass_bottom,
        ProblemKind.large => Icons.file_download_outlined,
        ProblemKind.fanOut => Icons.account_tree_outlined,
        ProblemKind.duplicate => Icons.repeat,
      };
}
