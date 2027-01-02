import 'dart:async';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_webview/echo_inspector_webview.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'demo/web_page_host.dart';

class WebViewDemo extends StatefulWidget {
  const WebViewDemo({
    super.key,
    required this.fixture,
    required this.inspector,
    required this.trace,
  });

  final Uri? fixture;
  final EchoNetworkInspector inspector;
  final NetworkTrace trace;

  @override
  State<WebViewDemo> createState() => _WebViewDemoState();
}

class _WebViewDemoState extends State<WebViewDemo> {
  final _controller = WebViewController();
  bool _ready = false;
  String? _error;
  Future<void> Function()? _closePage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    final close = _closePage;
    if (close != null) unawaited(close());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      var server = widget.fixture;
      if (server == null) {
        final page = await startDemoWebPage();
        if (!mounted) {
          await page.close();
          return;
        }
        _closePage = page.close;
        server = page.uri;
      }
      final pageUrl = server;
      final bridge = InspectorWebViewBridge(
        widget.inspector,
        allowedOrigins: {pageUrl.origin},
        trace: widget.trace,
      );
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.addJavaScriptChannel(
        InspectorWebViewBridge.channelName,
        onMessageReceived: (message) => bridge.handleMessage(message.message),
      );
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);
            return target != null &&
                    target.scheme == pageUrl.scheme &&
                    target.host == pageUrl.host &&
                    target.port == pageUrl.port
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) return;
            bridge.recordLoadError(error.url, error.description);
            _showLoadError();
          },
          onPageStarted: (_) async {
            final script = bridge.initializationScript;
            if (script.isEmpty) return;
            try {
              await _controller.runJavaScript(script);
            } catch (_) {
              // The page may not accept scripts yet. It runs again below.
            }
          },
          onPageFinished: (_) async {
            if (!mounted || _error != null) return;
            try {
              final script = bridge.initializationScript;
              if (script.isNotEmpty) await _controller.runJavaScript(script);
              await _controller.runJavaScript(
                "document.dispatchEvent(new Event('echo-demo-ready'))",
              );
            } catch (_) {
              _showLoadError();
            }
          },
        ),
      );
      if (!mounted) return;
      await _controller.loadRequest(pageUrl.resolve('/?embedded=1'));
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      _showLoadError();
    }
  }

  void _showLoadError() {
    if (mounted) {
      setState(() => _error = 'Could not load the WebView demo.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('WebView demo')),
        body: switch (_error) {
          final String error => Center(
              child: Padding(
                  padding: const EdgeInsets.all(24), child: Text(error)),
            ),
          null when _ready => WebViewWidget(controller: _controller),
          null => const Center(child: CircularProgressIndicator()),
        },
      );
}
