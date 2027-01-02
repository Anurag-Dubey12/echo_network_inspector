import 'dart:async';

import 'package:flutter/material.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import '../infrastructure/app_screenshot.dart';
import 'dialogs/clear_traffic_dialog.dart';
import 'enums/echo_alerts.dart';
import 'enums/inspector_panel.dart';
import 'enums/launcher_action.dart';
import 'inspector_workspace.dart';
import 'models/unseen_failures.dart';
import 'pages/bug_report_page.dart';
import 'widgets/capture_alert.dart';
import 'widgets/inspector_launcher.dart';
import 'widgets/launcher_actions.dart';

/// Places a draggable live traffic counter over every route of a MaterialApp.
///
/// Install this in [MaterialApp.builder] and pass the app's [NavigatorState]
/// key. The total matches the unfiltered Traffic list. An HTTP exchange counts
/// once, and each socket or WebView event outside an HTTP exchange counts once.
/// Hold the counter to open Statistics, report a bug, or clear the
/// capture. Set
/// [EchoNetworkInspector.showOverlayBubble] to false to hide the counter.
class EchoInspectorOverlay extends StatefulWidget {
  const EchoInspectorOverlay({
    super.key,
    required this.inspector,
    required this.navigatorKey,
    required this.child,
    this.alignment = AlignmentDirectional.centerEnd,
    this.showWhenEmpty = true,
    this.alerts = EchoAlerts.none,
  });

  final EchoNetworkInspector inspector;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final AlignmentDirectional alignment;

  /// Whether the launcher is visible before any traffic is captured.
  final bool showWhenEmpty;

  /// Which events show a pop-up. Tapping one opens its details.
  final EchoAlerts alerts;

  @override
  State<EchoInspectorOverlay> createState() => _EchoInspectorOverlayState();
}

class _EchoInspectorOverlayState extends State<EchoInspectorOverlay> {
  MaterialPageRoute<void>? _inspectorRoute;
  Alignment? _dragPosition;
  ValueNotifier<InspectorPanel>? _selectedPanel;
  bool _showingActions = false;

  bool get _isOpen => _inspectorRoute?.isActive ?? false;

  Future<void> _open({InspectorPanel? panel, NetworkEvent? event}) async {
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) return;
    if (_inspectorRoute case final active? when active.isActive) {
      navigator.popUntil((route) => identical(route, active));
      if (panel != null) _selectedPanel?.value = panel;
      return;
    }
    final inspector = widget.inspector;
    rememberAppScreen(inspector, context);
    final selectedPanel = ValueNotifier(panel ?? InspectorPanel.traffic);
    final route = MaterialPageRoute<void>(
      builder: (_) => InspectorWorkspace.live(
        inspector,
        selectedPanel: selectedPanel,
        initialEvent: event,
      ),
    );
    _inspectorRoute = route;
    _selectedPanel = selectedPanel;
    final popped = navigator.push(route);
    // An alert must not cover the inspector.
    setState(() {});
    // The inspector route may outlive the launcher or its pop animation.
    unawaited(route.completed.whenComplete(selectedPanel.dispose));
    await popped;
    if (identical(_inspectorRoute, route)) _inspectorRoute = null;
    forgetAppScreen(inspector);
    UnseenFailures.of(inspector).markSeen(inspector);
    if (mounted) setState(() {});
  }

  Future<void> _showActions(Alignment alignment) async {
    if (_showingActions) return;
    final menuContext = widget.navigatorKey.currentState?.overlay?.context;
    if (menuContext == null) return;
    final inspector = widget.inspector;
    // Under an open inspector, the app's own screen is already kept.
    if (!_isOpen) {
      rememberAppScreen(inspector, context);
    }
    setState(() => _showingActions = true);
    try {
      final action = await showLauncherActions(
        menuContext,
        alignment,
        hasTraffic: inspector.events.isNotEmpty,
      );
      if (!mounted ||
          !menuContext.mounted ||
          !identical(inspector, widget.inspector)) {
        return;
      }

      switch (action) {
        case LauncherAction.reportBug:
          final navigator = widget.navigatorKey.currentState;
          if (navigator != null) {
            unawaited(openBugReport(navigator, inspector)
                .whenComplete(() => forgetAppScreen(inspector)));
          }
        case LauncherAction.statistics:
          unawaited(_open(panel: InspectorPanel.statistics));
        case LauncherAction.clear:
          if (await showClearTrafficDialog(menuContext) &&
              mounted &&
              identical(inspector, widget.inspector)) {
            inspector.clear();
          }
        case null:
          break;
      }
    } finally {
      if (mounted) setState(() => _showingActions = false);
    }
  }

  void _move(Alignment position, Offset delta, Size travel) {
    setState(() {
      // Relative coordinates keep the launcher inside the safe area after
      // resizing or rotating the viewport.
      _dragPosition = Alignment(
        _moveAxis(position.x, delta.dx, travel.width),
        _moveAxis(position.y, delta.dy, travel.height),
      );
    });
  }

  double _moveAxis(double position, double delta, double travel) => travel <= 0
      ? 0
      : (position + 2 * delta / travel).clamp(-1.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: SafeArea(
              minimum: const EdgeInsets.all(16),
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  widget.inspector,
                  widget.inspector.breakpoints,
                ]),
                builder: (context, _) {
                  final inspector = widget.inspector;
                  if (!inspector.showOverlayBubble ||
                      !inspector.isCapturing ||
                      _showingActions) {
                    return const SizedBox.shrink();
                  }
                  final total = inspector.entryCount;
                  final paused = inspector.breakpoints.paused.length;
                  final failures = UnseenFailures.of(inspector);
                  if (_isOpen) {
                    failures.markSeen(inspector);
                  }
                  final hasFailure = failures.check(inspector);
                  if (total == 0 &&
                      paused == 0 &&
                      !hasFailure &&
                      !widget.showWhenEmpty) {
                    return const SizedBox.shrink();
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final position = _dragPosition ??
                          widget.alignment.resolve(Directionality.of(context));
                      return Align(
                        alignment: position,
                        child: Builder(
                          builder: (launcherContext) => GestureDetector(
                            onPanUpdate: (details) {
                              final size = launcherContext.size!;
                              _move(
                                _dragPosition ?? position,
                                details.delta,
                                Size(
                                  constraints.maxWidth - size.width,
                                  constraints.maxHeight - size.height,
                                ),
                              );
                            },
                            child: InspectorLauncher(
                              total: total,
                              hasFailure: hasFailure,
                              paused: paused,
                              onTap: _open,
                              onLongPress: () =>
                                  _showActions(_dragPosition ?? position),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          if (widget.alerts != EchoAlerts.none &&
              widget.inspector.isCapturing &&
              !widget.inspector.safeMode)
            Positioned.fill(
              child: SafeArea(
                minimum: const EdgeInsets.all(12),
                child: CaptureAlert(
                  inspector: widget.inspector,
                  alerts: widget.alerts,
                  isInspectorOpen: () => _isOpen,
                  onOpen: (event) => _open(event: event),
                ),
              ),
            ),
        ],
      );
}
