import 'package:flutter/material.dart';

/// Displays selectable capture fields and highlights the status value.
class EntryDetailsFields extends StatelessWidget {
  const EntryDetailsFields({super.key, required this.values, this.statusColor});
  final Map<String, String> values;
  final Color? statusColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final base = textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final pair in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: SelectableText.rich(
              TextSpan(
                style: base,
                children: [
                  TextSpan(
                    text: '${pair.key}: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: pair.value,
                    style: pair.key == 'Status' && statusColor != null
                        ? TextStyle(color: statusColor)
                        : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
