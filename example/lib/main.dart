import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

import 'demo/alice_comparison.dart';
import 'demo/demo_page.dart';

export 'demo/demo_page.dart' show DemoPage;

void main() => runApp(const EchoSampleApp());

class EchoSampleApp extends StatefulWidget {
  const EchoSampleApp({super.key});

  @override
  State<EchoSampleApp> createState() => _EchoSampleAppState();
}

class _EchoSampleAppState extends State<EchoSampleApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _alice = AliceComparison(_navigatorKey);
  final _inspector = EchoNetworkInspector(
    enabled: true,
    capturePlainText: true,
  );

  @override
  void dispose() {
    _inspector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: _navigatorKey,
    title: 'ECHO Inspector Sample',
    themeMode: ThemeMode.system,
    theme: ThemeData(colorSchemeSeed: const Color(0xff16695a)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xff16695a),
      brightness: Brightness.dark,
    ),
    builder: (context, child) => EchoInspectorOverlay(
      inspector: _inspector,
      navigatorKey: _navigatorKey,
      child: child!,
    ),
    home: DemoPage(inspector: _inspector, alice: _alice),
  );
}
