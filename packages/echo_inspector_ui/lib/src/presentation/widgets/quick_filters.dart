import 'package:flutter/material.dart';

/// One-tap filters that edit the same query a user can type.
class QuickFilters extends StatelessWidget {
  const QuickFilters({
    super.key,
    required this.search,
    required this.onChanged,
    this.screens = const {},
  });

  static const _filters = {
    'Errors': 'status:error',
    'Pinned': 'is:pinned',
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

  /// Screens that made at least one call in the current capture.
  final Set<String> screens;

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
          if (screens.isNotEmpty) _screenMenu(),
          for (final filter in _filters.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(filter.key),
                tooltip: filter.value,
                visualDensity: VisualDensity.compact,
                selected: active.contains(filter.value),
                onSelected: (selected) {
                  _update(
                    (term) => term.toLowerCase() != filter.value,
                    selected ? filter.value : null,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _screenMenu() {
    final active =
        _terms(search.text).where((term) => term.startsWith('screen:'));
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: PopupMenuButton<String>(
        tooltip: 'Filter by screen',
        onSelected: (screen) => _update(
          (term) => !term.startsWith('screen:'),
          screen.isEmpty ? null : 'screen:"$screen"',
        ),
        itemBuilder: (_) => [
          const PopupMenuItem(value: '', child: Text('All screens')),
          for (final screen in screens.toList()..sort())
            PopupMenuItem(value: screen, child: Text(screen)),
        ],
        child: Chip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.phone_android, size: 16),
          label: Text(active.isEmpty
              ? 'Screen'
              : active.first.substring(7).replaceAll('"', '')),
        ),
      ),
    );
  }

  void _update(bool Function(String term) keep, String? added) {
    final text = [..._terms(search.text).where(keep), if (added != null) added]
        .join(' ');
    search.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    onChanged(text);
  }

  List<String> _terms(String query) => [
        for (final match in RegExp(r'[^\s"]*"[^"]*"|\S+').allMatches(query))
          match[0]!,
      ];
}
