import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/widgets.dart';

import 'inspector_navigation.dart';

/// Captures network traffic and attaches the floating counter to a Flutter app.
///
/// Use this instance with your network adapters and pass [navigatorKey] to
/// the app. Dispose the inspector when its owner is finished.
class EchoInspector extends EchoNetworkInspector {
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
  }) {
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
    _navigation.dispose();
    super.dispose();
  }
}
