import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import '../widgets/inspector_dialog.dart';

/// Confirms clearing the retained capture from either inspector entry point.
Future<bool> showClearTrafficDialog(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => InspectorTheme(
          child: Builder(builder: (context) {
            final colors = Theme.of(context).colorScheme;
            return InspectorDialog(
              title: 'Clear captured traffic?',
              icon: Icons.delete_outline_rounded,
              destructive: true,
              content: const Text(
                'This removes all retained HTTP calls, socket messages, WebView events, and logs. Pinned entries stay.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Clear all'),
                ),
              ],
            );
          }),
        ),
      ) ??
      false;
}
