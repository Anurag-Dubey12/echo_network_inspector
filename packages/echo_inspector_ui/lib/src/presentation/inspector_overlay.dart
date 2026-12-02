import 'package:flutter/material.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'inspector_view.dart';
import 'models/inspection_entry.dart';
import 'widgets/inspector_launcher.dart';

/// Places a draggable live HTTP counter over every route of a MaterialApp.
///
/// Install this in [MaterialApp.builder] and pass the app's [NavigatorState]
/// key. Counts represent retained HTTP exchanges, including GraphQL and WebView
/// HTTP calls. Socket messages do not increase the count.
class EchoInspectorOverlay extends StatefulWidget {
  const EchoInspectorOverlay({
    super.key,
    required this.inspector,
    required this.navigatorKey,
    required this.child,
    this.alignment = AlignmentDirectional.bottomEnd,
    this.showWhenEmpty = true,
  });

  final EchoNetworkInspector inspector;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final AlignmentDirectional alignment;

  /// Whether the launcher is visible before the first HTTP call.
  final bool showWhenEmpty;

  @override
  State<EchoInspectorOverlay> createState() => _EchoInspectorOverlayState();
}

class _EchoInspectorOverlayState extends State<EchoInspectorOverlay> {
  MaterialPageRoute<void>? _inspectorRoute;
  Alignment? _dragPosition;

  Future<void> _open() async {
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null) return;
    if (_inspectorRoute case final active? when active.isActive) {
      navigator.popUntil((route) => identical(route, active));
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => EchoNetworkInspectorView(inspector: widget.inspector),
    );
    _inspectorRoute = route;
    await navigator.push(route);
    if (identical(_inspectorRoute, route)) _inspectorRoute = null;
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
            listenable: widget.inspector,
            builder: (context, _) {
              final inspector = widget.inspector;
              if (!inspector.isCapturing) return const SizedBox.shrink();
              final total = buildInspectionEntries(
                inspector.events,
              ).where((entry) => entry.isHttp).length;
              if (total == 0 && !widget.showWhenEmpty) {
                return const SizedBox.shrink();
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final position =
                      _dragPosition ??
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
                        child: InspectorLauncher(total: total, onTap: _open),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ],
  );
}
