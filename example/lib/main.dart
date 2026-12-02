import 'dart:async';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'demo/alice_comparison.dart';
import 'demo/demo_network.dart';
import 'webview_demo.dart';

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

typedef _Check = ({
  String label,
  String service,
  Future<String> Function() run,
});

class DemoPage extends StatefulWidget {
  const DemoPage({super.key, required this.inspector, required this.alice});

  final EchoNetworkInspector inspector;
  final AliceComparison alice;

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  static const _configuredServer = String.fromEnvironment('DEMO_SERVER');
  EchoNetworkInspector get _inspector => widget.inspector;
  final _results = <String, String>{};
  late final DemoNetwork _network;
  late final List<_Check> _httpChecks;
  late final List<_Check> _checks;
  bool _running = false;
  NetworkTrace? _latestTrace;

  @override
  void initState() {
    super.initState();
    final fixture = _configuredServer.isEmpty
        ? null
        : Uri.parse(_configuredServer);
    _network = DemoNetwork(_inspector, alice: widget.alice, fixture: fixture);
    final rest = fixture == null ? 'JSONPlaceholder' : 'Local fixture';
    _httpChecks = [
      (label: 'package:http GET', service: rest, run: _network.getPost),
      for (final method in ['POST', 'PUT', 'PATCH', 'DELETE'])
        (
          label: 'package:http $method',
          service: rest,
          run: () => _network.sendHttpPostMethod(method),
        ),
      (
        label: 'package:http GET 404',
        service: rest,
        run: _network.getMissingPost,
      ),
    ];
    _checks = [
      (label: 'Dio POST', service: rest, run: _network.createPost),
      if (fixture == null)
        (label: 'Dio PATCH', service: rest, run: _network.updatePost),
      (label: 'Dio 404', service: rest, run: _network.missingPost),
      (
        label: 'GraphQL query',
        service: fixture == null ? 'GraphQLZero' : rest,
        run: _network.queryGraphql,
      ),
      (
        label: 'SpaceX launches',
        service: fixture == null ? 'SpaceX GraphQL' : rest,
        run: _network.querySpaceX,
      ),
      (
        label: 'WebSocket echo',
        service: fixture == null ? 'Postman Echo' : rest,
        run: _network.echoMessage,
      ),
      if (fixture != null)
        (label: 'Server-Sent Events', service: rest, run: _network.readEvents),
    ];
  }

  @override
  void dispose() {
    _network.close();
    super.dispose();
  }

  Future<void> _run(List<_Check> checks) async {
    final trace = _inspector.createTrace('Demo run');
    setState(() {
      _latestTrace = trace;
      _running = true;
    });
    for (final check in checks) {
      if (!mounted) return;
      setState(() => _results[check.label] = 'Running…');
      try {
        final result = await _inspector.runInTrace(trace, check.run);
        if (mounted) setState(() => _results[check.label] = result);
      } on Object catch (error) {
        final explanation = switch (error) {
          StateError(:final message) => message,
          DioException(:final response?) => 'HTTP ${response.statusCode}',
          TimeoutException() ||
          DioException(type: DioExceptionType.connectionTimeout) ||
          DioException(type: DioExceptionType.receiveTimeout) => 'Timed out',
          _ => 'Connection failed',
        };
        if (mounted) setState(() => _results[check.label] = explanation);
      }
    }
    if (mounted) setState(() => _running = false);
  }

  void _openWebView() {
    final trace = _latestTrace ?? _inspector.createTrace('WebView demo');
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => WebViewDemo(
          fixture: _network.fixture,
          inspector: _inspector,
          trace: trace,
        ),
      ),
    );
  }

  Widget _checkTile(_Check check) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(check.label),
    subtitle: Text(_results[check.label] ?? check.service),
    trailing: TextButton(
      onPressed: _running ? null : () => _run([check]),
      child: const Text('Run'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final supportsWebView =
        !kIsWeb &&
        {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform);
    return Scaffold(
      appBar: AppBar(title: const Text('ECHO Inspector Sample')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _running
                          ? null
                          : () => _run([..._httpChecks, ..._checks]),
                      child: const Text('Run all'),
                    ),
                    OutlinedButton(
                      onPressed: _running ? null : () => _run(_httpChecks),
                      child: const Text('Run HTTP'),
                    ),
                    OutlinedButton(
                      onPressed: widget.alice.open,
                      child: const Text('Open Alice'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  title: const Text('HTTP requests'),
                  subtitle: const Text('GET, POST, PUT, PATCH, DELETE and 404'),
                  tilePadding: EdgeInsets.zero,
                  children: [
                    for (final check in _httpChecks) _checkTile(check),
                  ],
                ),
                const Divider(height: 1),
                for (final check in _checks) ...[
                  _checkTile(check),
                  const Divider(height: 1),
                ],
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Embedded WebView'),
                  subtitle: Text(
                    supportsWebView
                        ? 'Authentication, fetch, XHR, and WebSocket'
                        : 'Use the Android sample to run this check.',
                  ),
                  trailing: supportsWebView
                      ? TextButton(
                          onPressed: _openWebView,
                          child: const Text('Open'),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
