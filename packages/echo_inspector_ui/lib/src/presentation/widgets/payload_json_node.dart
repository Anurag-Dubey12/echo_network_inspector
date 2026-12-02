import 'dart:convert';

import 'package:flutter/material.dart';

/// Displays one expandable branch or selectable value in a JSON preview.
class PayloadJsonNode extends StatelessWidget {
  const PayloadJsonNode({
    super.key,
    required this.name,
    required this.value,
    required this.depth,
  });

  final String name;
  final Object? value;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final children = switch (value) {
      final Map<String, dynamic> map => map.entries,
      final List<dynamic> list => list.asMap().entries.map(
        (entry) => MapEntry('[${entry.key}]', entry.value),
      ),
      _ => null,
    };
    if (children == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: SelectableText(
          '$name  ${jsonEncode(value)}',
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      );
    }
    return ExpansionTile(
      key: ValueKey(name),
      initiallyExpanded: depth == 0,
      maintainState: false,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.only(left: depth < 4 ? 12 : 0),
      visualDensity: VisualDensity.compact,
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text(
        '$name · ${children.length}',
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        for (final item in children)
          PayloadJsonNode(name: item.key, value: item.value, depth: depth + 1),
      ],
    );
  }
}
