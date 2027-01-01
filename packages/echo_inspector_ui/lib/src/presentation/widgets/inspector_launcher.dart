import 'package:flutter/material.dart';

import '../inspector_theme.dart';

class InspectorLauncher extends StatelessWidget {
  const InspectorLauncher({
    super.key,
    required this.total,
    required this.onTap,
    required this.onLongPress,
  });

  static const diameter = 36.0;

  final int total;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Open ECHO Inspector',
      value: '$total ${total == 1 ? 'entry' : 'entries'}',
      button: true,
      liveRegion: true,
      onTap: onTap,
      onLongPress: onLongPress,
      hint: 'Hold for inspector shortcuts',
      excludeSemantics: true,
      child: Material(
        color: inspectorAccent,
        surfaceTintColor: Colors.transparent,
        shape: const CircleBorder(side: BorderSide(color: inspectorOnAccent)),
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('echo-inspector-launcher'),
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox.square(
            dimension: diameter,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$total',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: inspectorOnAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
