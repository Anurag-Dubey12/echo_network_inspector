import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

import 'demo/demo_page.dart';
import 'demo/demo_socket_feed.dart';
import 'store/store_page.dart';

export 'demo/demo_page.dart' show DemoPage;

void main() => runApp(const EchoSampleApp());

class EchoSampleApp extends StatefulWidget {
  const EchoSampleApp({
    super.key,
    this.startSocketOnLaunch = false,
    this.showNetworkLab = false,
  });

  final bool startSocketOnLaunch;
  final bool showNetworkLab;

  @override
  State<EchoSampleApp> createState() => _EchoSampleAppState();
}

class _EchoSampleAppState extends State<EchoSampleApp> {
  final _inspector = EchoInspector(
    enabled: true,
    showOverlayBubble: true,
    capturePlainText: true,
    captureAllHttp: true,
    alerts: EchoAlerts.failures,
    showSensitiveValues: false,
  );

  static const _configuredServer = String.fromEnvironment('DEMO_SERVER');
  late final _fixture =
      _configuredServer.isEmpty ? null : Uri.parse(_configuredServer);
  late final _socketFeed = DemoSocketFeed(_inspector, fixture: _fixture);

  @override
  void initState() {
    super.initState();
    if (widget.startSocketOnLaunch) _socketFeed.start();
  }

  @override
  void dispose() {
    _socketFeed.dispose();
    _inspector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: _inspector.navigatorKey,
        title: 'ECHO Store',
        themeMode: ThemeMode.system,
        theme: ThemeData(colorSchemeSeed: const Color(0xff16695a)),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xff16695a),
          brightness: Brightness.dark,
        ),
        home: widget.showNetworkLab
            ? DemoPage(
                inspector: _inspector,
                fixture: _fixture,
                socketFeed: _socketFeed)
            : StorePage(
                inspector: _inspector,
                fixture: _fixture,
                socketFeed: _socketFeed),
      );
}
