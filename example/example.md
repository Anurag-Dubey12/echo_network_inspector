# Dio checkout with ECHO

This standalone Flutter app captures a simulated checkout with Dio. It uses Flutter 3.19, Dart 3.3, ECHO core 0.3.0, and ECHO UI 0.3.1 or newer. Add these dependencies to a Flutter project.

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio echo_inspector_ui
```

Replace `lib/main.dart` with this example and run it in debug mode. Tap **Run checkout**, then **Inspect checkout flow**. Set `showOverlayBubble: false` to hide the counter while keeping capture and the inspect button available.

```dart
import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

void main() => runApp(const EchoQuickStart());

class EchoQuickStart extends StatefulWidget {
  const EchoQuickStart({super.key});

  @override
  State<EchoQuickStart> createState() => _EchoQuickStartState();
}

class _EchoQuickStartState extends State<EchoQuickStart> {
  final _inspector = EchoNetworkInspector(showOverlayBubble: true);
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _dio = Dio()
    ..interceptors.add(InspectorDioInterceptor(_inspector));
  NetworkTrace? _checkout;
  bool _running = false;
  String _status = 'Ready';

  Future<void> _runCheckout() async {
    final flow = _inspector.createTrace('Checkout');
    setState(() {
      _checkout = flow;
      _running = true;
      _status = 'Running checkout…';
    });
    try {
      final response = await _inspector.runInTrace(flow, () async {
        await _dio.get<Object?>('https://jsonplaceholder.typicode.com/posts/1');
        return _dio.post<Object?>(
          'https://jsonplaceholder.typicode.com/posts',
          data: {'sku': 'ECHO-DEMO', 'quantity': 1, 'token': 'demo-token'},
        );
      });
      if (mounted) setState(() => _status = 'Order HTTP ${response.statusCode}');
    } on DioException catch (error) {
      if (mounted) setState(() => _status = 'Checkout failed: ${error.type.name}');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  void dispose() {
    _dio.close(force: true);
    _inspector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigatorKey,
    builder: (_, child) => EchoInspectorOverlay(
      inspector: _inspector,
      navigatorKey: _navigatorKey,
      child: child!,
    ),
    home: Scaffold(
      appBar: AppBar(title: const Text('ECHO quick start')),
      body: Center(
        child: Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_status),
              FilledButton(
                onPressed: _running ? null : _runCheckout,
                child: const Text('Run checkout'),
              ),
              if (_checkout case final flow?)
                TextButton(
                  onPressed: _running
                      ? null
                      : () => showEchoNetworkInspector(
                            context,
                            _inspector,
                            flow: flow,
                          ),
                  child: const Text('Inspect checkout flow'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
```

1. Tap **Run checkout** to capture a simulated cart read and order submission.
2. Tap **Inspect checkout flow** to open just that run. To find it from the floating counter, search `flow:checkout`, then tap **View this flow** on either call.
3. Choose **Share this flow → Share this flow (.json)**. The sample token is redacted before export.
4. Choose **Open capture** from the share menu and choose the saved JSON to reopen the flow.
5. Run checkout again. From an inspected run, tap **Compare flows** and select the other live run or choose **Open JSON capture**. Use **Swap flows** to reverse Before and After.

The full sample, including WebSockets, GraphQL, WebView, and a local checkout fixture, is in the `example/` directory of the [ECHO 0.4.0 archive](https://pub.dev/api/archives/echo_network_inspector-0.4.0.tar.gz).
