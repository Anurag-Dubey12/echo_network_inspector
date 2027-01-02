import 'package:flutter/material.dart';

import '../enums/login_outcome.dart';
import '../inspector_theme.dart';
import '../models/activity_query.dart';
import '../models/inspection_entry.dart';
import '../models/login_flow.dart';
import 'entry_tile.dart';

/// Tells the story of each expired login: rejected, refreshed, tried again.
class LoginFlows extends StatelessWidget {
  const LoginFlows({super.key, required this.entries, required this.onOpen});

  final List<InspectionEntry> entries;
  final ValueChanged<InspectionEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final flows = findLoginFlows(entries).reversed.toList();
    if (flows.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'No expired logins found.\nECHO groups each 401 with its token refresh and the next try.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: flows.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, indent: 16, endIndent: 16),
      itemBuilder: (context, index) => _flow(context, flows[index]),
    );
  }

  Widget _flow(BuildContext context, LoginFlow flow) {
    final outcome = flow.outcome;
    final color = outcome.isProblem
        ? inspectorFailure(context)
        : outcome == LoginOutcome.recovered
            ? inspectorSuccess(context)
            : Theme.of(context).colorScheme.tertiary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: Icon(
            outcome.isProblem ? Icons.lock_outline : Icons.lock_open_outlined,
            color: color,
          ),
          title: Text('${outcome.title} · ${eventTime(flow.start)}'),
          subtitle: Text([
            outcome.explanation,
            if (flow.refreshes.length > 1)
              '${flow.refreshes.length} refreshes ran at the same time. Share '
                  'one between the waiting calls.',
          ].join('\n')),
        ),
        for (final call in flow.rejected) _step(context, 'Rejected', call),
        for (final call in flow.refreshes) _step(context, 'Refresh', call),
        for (final call in flow.retries) _step(context, 'Sent again', call),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _step(BuildContext context, String label, InspectionEntry call) {
    final theme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => onOpen(call),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(56, 8, 16, 8),
        child: Row(
          children: [
            SizedBox(width: 84, child: Text(label, style: theme.labelMedium)),
            Expanded(
              child: Text(
                '${call.event.label}  ${call.path}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              statusLabel(call),
              style: theme.labelLarge?.copyWith(
                color: entryAccent(context, call),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
