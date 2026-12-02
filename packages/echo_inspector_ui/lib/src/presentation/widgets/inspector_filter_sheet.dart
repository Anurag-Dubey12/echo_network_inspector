import 'package:flutter/material.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'entry_tile.dart';

typedef InspectorFilters = ({NetworkSource? source, String? outcome});

const _outcomes = {
  'pending': 'Pending',
  '2xx': '2xx Success',
  '3xx': '3xx Redirect',
  '4xx': '4xx Client error',
  '5xx': '5xx Server error',
  'error': 'All errors',
};

Future<InspectorFilters?> showInspectorFilters(
  BuildContext context,
  InspectorFilters current,
) => showModalBottomSheet<InspectorFilters>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => _FilterSheet(initial: current),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final InspectorFilters initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late NetworkSource? _source = widget.initial.source;
  late String? _outcome = widget.initial.outcome;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Filter traffic', style: text.titleLarge)),
                IconButton(
                  tooltip: 'Close filters',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Divider(height: 22),
            Text('Source', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final source in [null, ...NetworkSource.values])
                  ChoiceChip(
                    label: Text(
                      source == null ? 'All sources' : sourceLabel(source),
                    ),
                    selected: _source == source,
                    onSelected: (_) => setState(() => _source = source),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Outcome', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final outcome in {
                  null: 'All outcomes',
                  ..._outcomes,
                }.entries)
                  ChoiceChip(
                    label: Text(outcome.value),
                    selected: _outcome == outcome.key,
                    onSelected: (_) => setState(() => _outcome = outcome.key),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                TextButton(
                  onPressed: _source == null && _outcome == null
                      ? null
                      : () => setState(() {
                          _source = null;
                          _outcome = null;
                        }),
                  child: const Text('Reset'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, (
                      source: _source,
                      outcome: _outcome,
                    )),
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
