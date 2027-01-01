import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import 'inspector_navigation.dart';
import 'inspector_theme.dart';

/// Captures network traffic and attaches the floating counter to a Flutter app.
///
/// Use this instance with your network adapters and pass [navigatorKey] to
/// the app. Dispose the inspector when its owner is finished.
class EchoInspector extends EchoNetworkInspector {
  /// Set [captureLogs] to show debugPrint output and uncaught errors beside
  /// traffic. See [captureAppLogs].
  EchoInspector({
    super.enabled,
    super.showOverlayBubble,
    super.showSensitiveValues,
    super.maxEvents,
    super.maxPayloadBytes,
    super.maxRetainedBytes,
    super.capturePayloads,
    super.capturePlainText,
    super.replayHandler,
    super.allowReplayMutations,
    super.sensitiveKeys,
    GlobalKey<NavigatorState>? navigatorKey,
    bool showWhenEmpty = true,
    bool captureLogs = false,
    ThemeMode themeMode = ThemeMode.dark,
  }) {
    echoInspectorThemeMode.value = themeMode;
    if (isCapturing) attachEchoInspectorVmService(this);
    if (captureLogs) captureAppLogs();
    _navigation = InspectorNavigation(
      inspector: this,
      navigatorKey: navigatorKey,
      showWhenEmpty: showWhenEmpty,
    );
  }

  late final InspectorNavigation _navigation;

  /// Pass this key to the root navigator. An existing key can be reused.
  GlobalKey<NavigatorState> get navigatorKey => _navigation.navigatorKey;

  @override
  void dispose() {
    detachEchoInspectorVmService(this);
    _navigation.dispose();
    super.dispose();
  }
}
