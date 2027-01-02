import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/widgets.dart';

/// Logs when named screens open and close, beside the traffic they cause.
///
/// Add it to `MaterialApp.navigatorObservers` or a router's `observers`. Give
/// every navigator its own observer. Routes without a name are left out.
class EchoRouteObserver extends NavigatorObserver {
  EchoRouteObserver(this.inspector);

  /// The log tag. Search `tag:screen` to see only these entries.
  static const tag = 'Screen';

  final EchoNetworkInspector inspector;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log('Opened', route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log('Closed', route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log('Closed', route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _log('Closed', oldRoute);
    _log('Opened', newRoute);
  }

  void _log(String action, Route<dynamic>? route) {
    // A name can carry query values, which the log does not need.
    final name = route?.settings.name?.split('?').first;
    if (name == null || name.isEmpty) return;
    inspector.log('$action $name', level: EchoLogLevel.debug, tag: tag);
  }
}
