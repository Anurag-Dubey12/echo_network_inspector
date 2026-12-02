import 'package:flutter/material.dart';

class InspectorLauncher extends StatelessWidget {
  const InspectorLauncher({
    super.key,
    required this.total,
    required this.onTap,
  });

  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      label: 'Open ECHO Inspector',
      value: '$total HTTP calls',
      button: true,
      liveRegion: true,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: colors.primaryContainer,
        shape: const CircleBorder(),
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('echo-inspector-launcher'),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$total',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onPrimaryContainer,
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
