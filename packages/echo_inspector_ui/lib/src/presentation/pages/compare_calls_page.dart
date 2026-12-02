import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import '../models/activity_query.dart';
import '../models/entry_comparison.dart';
import '../models/inspection_entry.dart';
import '../widgets/entry_tile.dart';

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
                _ComparedEntry(label: 'Before', entry: before),
                _ComparedEntry(label: 'After', entry: after),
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
                    _ChangeRow(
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

class _ComparedEntry extends StatelessWidget {
  const _ComparedEntry({required this.label, required this.entry});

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

class _ChangeRow extends StatefulWidget {
  const _ChangeRow({super.key, required this.change});

  final FieldChange change;

  @override
  State<_ChangeRow> createState() => _ChangeRowState();
}

class _ChangeRowState extends State<_ChangeRow> {
  bool _expanded = false;

  bool _needsPreview(String? value) =>
      value != null &&
      (value.length > 160 || '\n'.allMatches(value).length > 3);

  @override
  Widget build(BuildContext context) {
    final change = widget.change;
    final previewBefore = _needsPreview(change.before);
    final previewAfter = _needsPreview(change.after);
    final before = _Delta(
      sign: '−',
      label: 'Before',
      value: change.before,
      color: inspectorFailure,
      preview: previewBefore && !_expanded,
    );
    final after = _Delta(
      sign: '+',
      label: 'After',
      value: change.after,
      color: inspectorSuccess,
      preview: previewAfter && !_expanded,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(change.label, style: Theme.of(context).textTheme.titleSmall),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 600) {
                return Column(children: [before, after]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: before),
                  const SizedBox(width: 20),
                  Expanded(child: after),
                ],
              );
            },
          ),
          if (previewBefore || previewAfter)
            TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? 'Show less' : 'Show full values'),
            ),
        ],
      ),
    );
  }
}

class _Delta extends StatelessWidget {
  const _Delta({
    required this.sign,
    required this.label,
    required this.value,
    required this.color,
    required this.preview,
  });

  final String sign;
  final String label;
  final String? value;
  final Color color;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final text = value ?? 'Unavailable';
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontFamily: 'monospace');

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              sign,
              semanticsLabel: label,
              style: TextStyle(color: color),
            ),
          ),
          Expanded(
            child: preview
                ? Text(
                    text,
                    style: style,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  )
                : SelectableText(text, style: style),
          ),
        ],
      ),
    );
  }
}
