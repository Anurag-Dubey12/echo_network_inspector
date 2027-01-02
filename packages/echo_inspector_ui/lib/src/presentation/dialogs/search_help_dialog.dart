import 'package:flutter/material.dart';

import '../widgets/inspector_dialog.dart';

Future<void> showSearchHelpDialog(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => InspectorDialog(
        title: 'Search filters',
        icon: Icons.manage_search_rounded,
        content: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Type a word to search, or combine filters to narrow the results.',
            ),
            SizedBox(height: 14),
            SelectableText('status:4xx method:POST'),
            SizedBox(height: 8),
            SelectableText('event:order.updated phase:received'),
            SizedBox(height: 8),
            SelectableText('flow:"Checkout flow" platform:web'),
            SizedBox(height: 8),
            SelectableText('screen:/checkout status:error'),
            SizedBox(height: 8),
            SelectableText('body:ORD-1042 duration:>500 -host:cdn'),
            SizedBox(height: 14),
            Text(
              'Words also match captured headers and bodies. Add - before a filter to exclude it.',
            ),
            SizedBox(height: 8),
            Text(
              'Filters include status, method, host, path, screen, body, header, duration, is:mocked, is:pinned, is:log, tag, note, isolate, level, flow, protocol, source, platform, phase, and event. Use quotes around values with spaces.',
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
