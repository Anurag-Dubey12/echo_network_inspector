import 'dart:convert';

import 'package:flutter/material.dart';

import 'payload_json_node.dart';

class PayloadBrowser extends StatefulWidget {
  const PayloadBrowser({super.key, required this.payload, this.onCopy});

  final String payload;
  final VoidCallback? onCopy;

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
            if (widget.onCopy != null)
              IconButton(
                tooltip: 'Copy payload report',
                onPressed: widget.onCopy,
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
                    child: PayloadJsonNode(
                      name: 'Root',
                      value: decoded,
                      depth: 0,
                    ),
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
