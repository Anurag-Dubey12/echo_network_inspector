import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import 'inspector_workspace.dart';

/// Opens the inspector on the current navigator.
Future<void> showEchoNetworkInspector(
  BuildContext context,
  EchoNetworkInspector inspector,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => EchoNetworkInspectorView(inspector: inspector),
  ),
);

/// Live, filterable view of the inspector's sanitized capture history.
class EchoNetworkInspectorView extends StatelessWidget {
  const EchoNetworkInspectorView({super.key, required this.inspector});

  final EchoNetworkInspector inspector;

  @override
  Widget build(BuildContext context) => InspectorWorkspace.live(inspector);
}
