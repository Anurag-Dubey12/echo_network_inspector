import 'package:flutter/material.dart';

/// Renders one side of a changed field with its sign and value.
class ComparisonDelta extends StatelessWidget {
  const ComparisonDelta({
    super.key,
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
