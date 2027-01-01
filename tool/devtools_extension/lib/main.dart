import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:echo_inspector_ui/devtools.dart';
import 'package:flutter/material.dart';

import 'capture_connection.dart';
import 'echo_devtools_view.dart';

void main() => runApp(const DevToolsExtension(child: EchoDevToolsTab()));

class EchoDevToolsTab extends StatefulWidget {
  const EchoDevToolsTab({super.key});

  @override
  State<EchoDevToolsTab> createState() => _EchoDevToolsTabState();
}

class _EchoDevToolsTabState extends State<EchoDevToolsTab> {
  final _connection = CaptureConnection(
    (method, args) async =>
        (await serviceManager.callServiceExtensionOnMainIsolate(
          method,
          args: args,
        )).json,
  );

  @override
  void initState() {
    super.initState();
    extensionManager.darkThemeEnabled.addListener(_matchTheme);
    _matchTheme();
    _connection.start();
  }

  void _matchTheme() =>
      echoInspectorThemeMode.value = extensionManager.darkThemeEnabled.value
      ? ThemeMode.dark
      : ThemeMode.light;

  @override
  void dispose() {
    extensionManager.darkThemeEnabled.removeListener(_matchTheme);
    _connection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EchoDevToolsView(_connection);
}
