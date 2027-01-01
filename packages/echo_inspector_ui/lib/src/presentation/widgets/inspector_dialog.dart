import 'package:flutter/material.dart';

import '../inspector_theme.dart';

/// Shared layout for the inspector's confirmation and help dialogs.
class InspectorDialog extends StatelessWidget {
  const InspectorDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.content,
    required this.actions,
    this.destructive = false,
  });

  final String title;
  final IconData icon;
  final Widget content;
  final List<Widget> actions;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      scrollable: true,
      backgroundColor: inspectorSurfaceHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      title: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: destructive
                  ? colors.errorContainer
                  : colors.primaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                icon,
                size: 20,
                color: destructive
                    ? colors.onErrorContainer
                    : colors.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(title, style: theme.textTheme.titleLarge)),
        ],
      ),
      content: content,
      actions: actions,
    );
  }
}
