import 'package:echo_inspector_core/auto_capture.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/isolates.dart';
import 'package:flutter/material.dart';

import 'enums/echo_alerts.dart';
import 'inspector_navigation.dart';
import 'inspector_theme.dart';

/// Captures network traffic and attaches the floating counter to a Flutter app.
///
/// Use this instance with your network adapters and pass [navigatorKey] to
/// the app. Dispose the inspector when its owner is finished.
class EchoInspector extends EchoNetworkInspector {
  /// Set [captureLogs] to show debugPrint output and uncaught errors beside
  /// traffic. See [captureAppLogs]. Set [captureAllHttp] to record dart:io HTTP
  /// calls that no adapter records, including `Image.network`. See
  /// [attachEchoAutoCapture]. Set [captureIsolates] to show calls that
  /// background isolates record with [echoForIsolate]. Set [alerts] to show a
  /// short pop-up after a failure or after every call.
  EchoInspector({
    super.enabled,
    super.showOverlayBubble,
    super.showSensitiveValues,
    super.maxEvents,
    super.maxPayloadBytes,
    super.maxRetainedBytes,
    super.capturePayloads,
    super.safeMode,
    super.onFailure,
    super.onLog,
    super.filter,
    super.printToConsole,
    super.capturePlainText,
    super.replayHandler,
    super.allowReplayMutations,
    super.sensitiveKeys,
    GlobalKey<NavigatorState>? navigatorKey,
    bool showWhenEmpty = true,
    bool captureLogs = false,
    bool captureAllHttp = false,
    bool captureIsolates = false,
    EchoAlerts alerts = EchoAlerts.none,
    ThemeMode themeMode = ThemeMode.dark,
  }) {
    echoInspectorThemeMode.value = themeMode;
    if (isCapturing) attachEchoInspectorVmService(this);
    if (captureLogs) captureAppLogs();
    if (captureAllHttp) _stopAutoCapture = attachEchoAutoCapture(this);
    if (captureIsolates) _stopIsolates = shareEchoWithIsolates(this);
    _navigation = InspectorNavigation(
      inspector: this,
      navigatorKey: navigatorKey,
      showWhenEmpty: showWhenEmpty,
      alerts: alerts,
    );
  }

  late final InspectorNavigation _navigation;
  void Function()? _stopAutoCapture;
  void Function()? _stopIsolates;

  /// Names the current screen when its route has no useful name.
  ///
  /// Set this from tab or router callbacks. Null returns to the route name.
  String? screenName;

  @override
  String? get currentScreen => screenName ?? _navigation.currentScreen;

  /// Pass this key to the root navigator. An existing key can be reused.
  GlobalKey<NavigatorState> get navigatorKey => _navigation.navigatorKey;

  @override
  void dispose() {
    _stopAutoCapture?.call();
    _stopIsolates?.call();
    detachEchoInspectorVmService(this);
    _navigation.dispose();
    super.dispose();
  }
}
