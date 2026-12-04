# ECHO quick start

This standalone Flutter app uses Dio and the ECHO floating inspector. Once the hosted packages are available, add these dependencies in a Flutter project.

```sh
flutter pub add dio echo_inspector_core echo_inspector_dio echo_inspector_ui
```

Replace `lib/main.dart` with this example and run it in debug mode. Tap **Send request**, then the floating counter to inspect **GET /posts/1**.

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
  final _inspector = EchoNetworkInspector();
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _dio = Dio()
    ..interceptors.add(InspectorDioInterceptor(_inspector));
  String _status = 'Ready';

  Future<void> _sendRequest() async {
    try {
      final response = await _dio.get<Object?>(
        'https://jsonplaceholder.typicode.com/posts/1',
      );
      if (mounted) setState(() => _status = 'HTTP ${response.statusCode}');
    } on DioException catch (error) {
      if (mounted) {
        setState(() => _status = 'Request failed: ${error.type.name}');
      }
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_status),
            FilledButton(
              onPressed: _sendRequest,
              child: const Text('Send request'),
            ),
          ],
        ),
      ),
    ),
  );
}
```

For the full sample with GraphQL, WebSockets, and an embedded WebView, see the [sample instructions](README.md).
