import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import 'inspector_overlay.dart';

/// Attaches the floating ECHO counter to the app navigator.
class InspectorNavigation {
  /// Pass [navigatorKey] to the app, then keep this binding for its lifetime.
  InspectorNavigation({
    required this.inspector,
    GlobalKey<NavigatorState>? navigatorKey,
    this.showWhenEmpty = true,
  }) : navigatorKey = navigatorKey ?? GlobalKey<NavigatorState>() {
    if (!inspector.showOverlayBubble || !inspector.isCapturing) return;
    final binding = WidgetsFlutterBinding.ensureInitialized();
    binding.addPostFrameCallback(_syncOverlay);
    binding.ensureVisualUpdate();
  }

  final EchoNetworkInspector inspector;
  final GlobalKey<NavigatorState> navigatorKey;

  /// Whether to show the counter before the first captured entry.
  final bool showWhenEmpty;

  OverlayState? _overlay;
  OverlayEntry? _entry;
  bool _disposed = false;

  void _syncOverlay(Duration _) {
    if (_disposed || !inspector.isCapturing) {
      _removeEntry();
      return;
    }
    final overlay = navigatorKey.currentState?.overlay;
    if (!identical(_overlay, overlay)) {
      _removeEntry();
      if (overlay != null && overlay.mounted) {
        final entry = OverlayEntry(
          builder: (_) => Positioned.fill(
            child: EchoInspectorOverlay(
              inspector: inspector,
              navigatorKey: navigatorKey,
              showWhenEmpty: showWhenEmpty,
              child: const SizedBox.shrink(),
            ),
          ),
        );
        overlay.insert(entry);
        _overlay = overlay;
        _entry = entry;
      }
    }
    // Observe frames the app already draws so replacing or unmounting the
    // navigator is handled without requesting frames while the app is idle.
    WidgetsBinding.instance.addPostFrameCallback(_syncOverlay);
  }

  void _removeEntry() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
    _overlay = null;
  }

  /// Removes the counter and stops watching the navigator.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _removeEntry();
  }
}
