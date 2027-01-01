import 'package:flutter/material.dart';

import '../../inspector_theme.dart';
import '../../models/entry_comparison.dart';
import 'comparison_delta.dart';

/// Shows both values for a changed field and expands long previews.
class ComparisonChangeRow extends StatefulWidget {
  const ComparisonChangeRow({super.key, required this.change});

  final FieldChange change;

  @override
  State<ComparisonChangeRow> createState() => _ComparisonChangeRowState();
}

class _ComparisonChangeRowState extends State<ComparisonChangeRow> {
  bool _expanded = false;

  bool _needsPreview(String? value) =>
      value != null &&
      (value.length > 160 || '\n'.allMatches(value).length > 3);

  @override
  Widget build(BuildContext context) {
    final change = widget.change;
    final previewBefore = _needsPreview(change.before);
    final previewAfter = _needsPreview(change.after);
    final before = ComparisonDelta(
      sign: '−',
      label: 'Before',
      value: change.before,
      color: inspectorFailure(context),
      preview: previewBefore && !_expanded,
    );
    final after = ComparisonDelta(
      sign: '+',
      label: 'After',
      value: change.after,
      color: inspectorSuccess(context),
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
