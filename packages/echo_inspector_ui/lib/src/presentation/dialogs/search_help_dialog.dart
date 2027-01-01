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
            SizedBox(height: 14),
            Text(
              'Filters include status, method, host, path, flow, protocol, source, platform, phase, and event. Use quotes around values with spaces.',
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
