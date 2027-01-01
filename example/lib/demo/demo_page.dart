import 'dart:async';

import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../webview_demo.dart';
import 'demo_network.dart';
import 'demo_socket_feed.dart';
import 'socket_demo_page.dart';

typedef _Check = ({
  String label,
  String service,
  Future<String> Function() run,
});

class DemoPage extends StatefulWidget {
  const DemoPage({
    super.key,
    required this.inspector,
    required this.fixture,
    required this.socketFeed,
  });

  final EchoNetworkInspector inspector;
  final Uri? fixture;
  final DemoSocketFeed socketFeed;

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  EchoNetworkInspector get _inspector => widget.inspector;
  final _results = <String, String>{};
  late final DemoNetwork _network;
  late final List<_Check> _httpChecks;
  late final List<_Check> _checks;
  late final _Check _checkout;
  bool _running = false;
  NetworkTrace? _latestTrace;
  NetworkTrace? _checkoutFlow;

  @override
  void initState() {
    super.initState();
    final fixture = widget.fixture;
    _network = DemoNetwork(_inspector, fixture: fixture);
    final rest = fixture == null ? 'JSONPlaceholder' : 'Local fixture';
    _checkout = (label: 'Dio checkout', service: rest, run: _network.checkout);
    _httpChecks = [
      (label: 'package:http GET', service: rest, run: _network.getPost),
      (
        label: 'package:http HEAD',
        service: fixture == null ? 'HTTPBingo' : rest,
        run: () => _network.checkHttpMethod('HEAD'),
      ),
      if (!kIsWeb || fixture != null)
        (
          label: 'package:http OPTIONS',
          service: rest,
          run: () => _network.checkHttpMethod('OPTIONS'),
        ),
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
      if (fixture != null)
        (label: 'Server-Sent Events', service: rest, run: _network.readEvents),
    ];
  }

  @override
  void dispose() {
    _network.close();
    super.dispose();
  }

  Future<void> _run(List<_Check> checks, {NetworkTrace? checkoutFlow}) async {
    final trace = checkoutFlow ?? _inspector.createTrace('Demo run');
    setState(() {
      if (checkoutFlow == null) {
        _latestTrace = trace;
      } else {
        _checkoutFlow = checkoutFlow;
      }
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
          DioException(type: DioExceptionType.receiveTimeout) =>
            'Timed out',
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
    final supportsWebView = !kIsWeb &&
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
                  ],
                ),
                const SizedBox(height: 12),
                ExpansionTile(
                  title: const Text('HTTP requests'),
                  subtitle: const Text(
                    'Read, write, check headers, and trigger errors',
                  ),
                  tilePadding: EdgeInsets.zero,
                  children: [
                    for (final check in _httpChecks) _checkTile(check),
                  ],
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_checkout.label),
                  subtitle:
                      Text(_results[_checkout.label] ?? _checkout.service),
                  trailing: TextButton(
                    onPressed: _running
                        ? null
                        : () => _run(
                              [_checkout],
                              checkoutFlow: _inspector.createTrace('Checkout'),
                            ),
                    child: const Text('Run checkout'),
                  ),
                ),
                if (_checkoutFlow case final flow?)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _running
                          ? null
                          : () => showEchoNetworkInspector(
                                context,
                                _inspector,
                                flow: flow,
                              ),
                      child: const Text('Inspect checkout flow'),
                    ),
                  ),
                const Divider(height: 1),
                for (final check in _checks) ...[
                  _checkTile(check),
                  const Divider(height: 1),
                ],
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_vert),
                  title: const Text('Live socket'),
                  subtitle: const Text('Send a chat message or a sample event'),
                  onTap: () {
                    widget.socketFeed.start();
                    Navigator.of(context).push<void>(MaterialPageRoute(
                      builder: (_) => SocketDemoPage(feed: widget.socketFeed),
                    ));
                  },
                  trailing: const Icon(Icons.chevron_right),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.web),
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
