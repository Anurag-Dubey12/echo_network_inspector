import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../enums/launcher_action.dart';
import '../inspector_theme.dart';
import 'inspector_launcher.dart';

Future<LauncherAction?> showLauncherActions(
  BuildContext context,
  Alignment alignment, {
  required bool hasTraffic,
}) =>
    showGeneralDialog<LauncherAction>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 150),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, animation, secondaryAnimation) => InspectorTheme(
        child: LauncherActions(alignment: alignment, hasTraffic: hasTraffic),
      ),
    );

/// Positions three icon shortcuts inward from the draggable counter.
class LauncherActions extends StatelessWidget {
  const LauncherActions({
    super.key,
    required this.alignment,
    required this.hasTraffic,
  });

  final Alignment alignment;
  final bool hasTraffic;

  static const _shortcutSize = 50.0;
  static const _closeSize = 42.0;
  static const _spacing = 76.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      minimum: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          const halfCounter = InspectorLauncher.diameter / 2;
          final travel = Size(
            math.max(0, size.width - InspectorLauncher.diameter),
            math.max(0, size.height - InspectorLauncher.diameter),
          );
          final anchor = alignment.alongSize(travel) +
              const Offset(halfCounter, halfCounter);
          // When the bubble moves, place the actions toward the roomier edges.
          final across = anchor.dx >= size.width / 2 ? -_spacing : _spacing;
          final along = anchor.dy >= size.height / 2 ? -_spacing : _spacing;
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              _action(
                center: anchor.translate(0, along),
                size: _shortcutSize,
                surface: inspectorSurfaceHighest(context),
                foreground: colors.primary,
                label: 'Statistics',
                icon: Icons.bar_chart_rounded,
                onPressed: () =>
                    Navigator.pop(context, LauncherAction.statistics),
              ),
              _action(
                center: anchor.translate(across * .8, along * .8),
                size: _shortcutSize,
                surface: inspectorSurfaceHighest(context),
                foreground: colors.primary,
                label: 'Report a bug',
                icon: Icons.bug_report_outlined,
                onPressed: () =>
                    Navigator.pop(context, LauncherAction.reportBug),
              ),
              _action(
                center: anchor.translate(across, 0),
                size: _shortcutSize,
                surface: inspectorSurfaceHighest(context),
                foreground: colors.error,
                label: 'Clear traffic',
                icon: Icons.delete_outline_rounded,
                onPressed: hasTraffic
                    ? () => Navigator.pop(context, LauncherAction.clear)
                    : null,
              ),
              _action(
                center: anchor,
                size: _closeSize,
                surface: colors.primaryContainer,
                foreground: colors.onPrimaryContainer,
                label: 'Close shortcuts',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _action({
    required Offset center,
    required double size,
    required Color surface,
    required Color foreground,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) =>
      Positioned.fromRect(
        rect: Rect.fromCenter(center: center, width: size, height: size),
        child: Material(
          color: surface,
          elevation: 4,
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            color: foreground,
            icon: Icon(icon),
          ),
        ),
      );
}
