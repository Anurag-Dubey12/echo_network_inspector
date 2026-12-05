import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import 'inspector_workspace.dart';

/// Opens the inspector on the current navigator, optionally scoped to [flow].
Future<void> showEchoNetworkInspector(
  BuildContext context,
  EchoNetworkInspector inspector, {
  NetworkTrace? flow,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => EchoNetworkInspectorView(inspector: inspector, flow: flow),
  ),
);

/// Live, filterable view of the inspector's sanitized capture history.
class EchoNetworkInspectorView extends StatelessWidget {
  const EchoNetworkInspectorView({
    super.key,
    required this.inspector,
    this.flow,
  });

  final EchoNetworkInspector inspector;

  /// The initial flow scope. Users can clear it to see all live traffic.
  final NetworkTrace? flow;

  @override
  Widget build(BuildContext context) =>
      InspectorWorkspace.live(inspector, initialFlow: flow);
}
