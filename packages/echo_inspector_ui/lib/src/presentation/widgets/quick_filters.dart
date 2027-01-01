import 'package:flutter/material.dart';

/// One-tap filters that edit the same query a user can type.
class QuickFilters extends StatelessWidget {
  const QuickFilters(
      {super.key, required this.search, required this.onChanged});

  static const _filters = {
    'Errors': 'status:error',
    'Pending': 'status:pending',
    'Slow': 'duration:>1000',
    'Logs': 'is:log',
    'GraphQL': 'protocol:graphql',
    'WebSocket': 'protocol:websocket',
    'WebView': 'source:webview',
    'Mocked': 'is:mocked',
  };

  final TextEditingController search;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = {
      for (final term in _terms(search.text)) term.toLowerCase(),
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          for (final filter in _filters.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(filter.key),
                tooltip: filter.value,
                visualDensity: VisualDensity.compact,
                selected: active.contains(filter.value),
                onSelected: (selected) {
                  final text = [
                    ..._terms(search.text).where(
                      (term) => term.toLowerCase() != filter.value,
                    ),
                    if (selected) filter.value,
                  ].join(' ');
                  search.value = TextEditingValue(
                    text: text,
                    selection: TextSelection.collapsed(offset: text.length),
                  );
                  onChanged(text);
                },
              ),
            ),
        ],
      ),
    );
  }

  List<String> _terms(String query) => [
        for (final match in RegExp(r'[^\s"]*"[^"]*"|\S+').allMatches(query))
          match[0]!,
      ];
}
