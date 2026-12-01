import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PayloadBrowser extends StatefulWidget {
  const PayloadBrowser({super.key, required this.payload});

  final String payload;

  @override
  State<PayloadBrowser> createState() => _PayloadBrowserState();
}

class _PayloadBrowserState extends State<PayloadBrowser>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  // Expansion and text scrolling must not reuse the route's storage keys.
  final _treeStorage = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Object? decoded;
    try {
      decoded = jsonDecode(widget.payload);
    } on FormatException {
      // Some events have a text preview or an omission notice.
    }
    final structured = decoded is Map || decoded is List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (structured)
              Expanded(
                child: TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: const [
                    Tab(text: 'Formatted'),
                    Tab(text: 'Tree'),
                  ],
                ),
              )
            else
              const Spacer(),
            IconButton(
              tooltip: 'Copy payload preview',
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: widget.payload)),
              icon: const Icon(Icons.content_copy, size: 19),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (structured)
          ListenableBuilder(
            listenable: _tabs,
            builder: (context, _) => _tabs.index == 1
                ? PageStorage(
                    bucket: _treeStorage,
                    child: _JsonNode(name: 'Root', value: decoded, depth: 0),
                  )
                : _preview(const JsonEncoder.withIndent('  ').convert(decoded)),
          )
        else
          _preview(widget.payload),
      ],
    );
  }

  Widget _preview(String text) => SelectableText(
    text,
    style: const TextStyle(fontFamily: 'monospace', height: 1.5),
  );
}

class _JsonNode extends StatelessWidget {
  const _JsonNode({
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
          _JsonNode(name: item.key, value: item.value, depth: depth + 1),
      ],
    );
  }
}
