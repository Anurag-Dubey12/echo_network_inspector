import 'package:echo_inspector_ui/devtools.dart';
import 'package:flutter/material.dart';

import 'capture_connection.dart';

/// Shows the copied capture, or why there is none yet.
class EchoDevToolsView extends StatelessWidget {
  const EchoDevToolsView(this.connection, {super.key});

  final CaptureConnection connection;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Column(
      children: [
        ValueListenableBuilder(
          valueListenable: connection.problem,
          builder: (context, problem, _) => problem == null
              ? const SizedBox.shrink()
              : Material(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(Icons.link_off, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Text(problem)),
                      ],
                    ),
                  ),
                ),
        ),
        Expanded(child: child!),
      ],
    ),
    home: InspectorWorkspace.remote(connection.capture),
  );
}
