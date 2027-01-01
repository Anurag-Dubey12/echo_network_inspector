import 'package:flutter/material.dart';

import '../inspector_theme.dart';

class InspectorLauncher extends StatelessWidget {
  const InspectorLauncher({
    super.key,
    required this.total,
    required this.onTap,
    required this.onLongPress,
    this.hasFailure = false,
    this.paused = 0,
  });

  static const diameter = 36.0;

  final int total;

  /// Whether something failed since the inspector was last open.
  final bool hasFailure;

  /// Calls waiting at a breakpoint. They need attention before anything else.
  final int paused;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (background, foreground) = switch (hasFailure) {
      _ when paused > 0 => (const Color(0xffffc857), const Color(0xff3b2a00)),
      true => (const Color(0xffc62835), Colors.white),
      false => (inspectorAccent, inspectorOnAccent),
    };
    return Semantics(
      label: 'Open ECHO Inspector',
      value: [
        '$total ${total == 1 ? 'entry' : 'entries'}',
        if (paused > 0) '$paused paused',
        if (hasFailure) 'new failure',
      ].join(', '),
      button: true,
      liveRegion: true,
      onTap: onTap,
      onLongPress: onLongPress,
      hint: 'Hold for inspector shortcuts',
      excludeSemantics: true,
      child: Material(
        color: background,
        surfaceTintColor: Colors.transparent,
        shape: CircleBorder(side: BorderSide(color: foreground)),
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
                  child: paused > 0
                      ? Icon(Icons.pause, color: foreground)
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Color alone would hide failures from some people.
                            if (hasFailure)
                              Icon(
                                Icons.priority_high,
                                size: 14,
                                color: foreground,
                              ),
                            Text(
                              '$total',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: foreground,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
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
