import 'package:dio/dio.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'demo/demo_auth_client.dart';

void main() => runApp(const EchoGoRouterDemo());

/// An existing root navigator key shared by GoRouter and a single inspector.
class EchoGoRouterDemo extends StatefulWidget {
  const EchoGoRouterDemo({super.key});

  @override
  State<EchoGoRouterDemo> createState() => _EchoGoRouterDemoState();
}

class _EchoGoRouterDemoState extends State<EchoGoRouterDemo> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _inspector = EchoInspector(
    enabled: true,
    showOverlayBubble: true,
    navigatorKey: _navigatorKey,
  );
  late final GoRouter _router = GoRouter(
    navigatorKey: _navigatorKey,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('ECHO GoRouter demo')),
          body: Center(
            child: FilledButton(
              onPressed: _sendExpiredSessionRequest,
              child: const Text('Send expired-session request'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Session expired')),
          body: Center(
            child: FilledButton(
              onPressed: () => _router.go('/'),
              child: const Text('Try again'),
            ),
          ),
        ),
      ),
    ],
  );
  late final Dio _dio;

  Future<void> _sendExpiredSessionRequest() async {
    try {
      await _dio.get<Object?>('/account');
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(() {
      _inspector.screenName =
          _router.routerDelegate.currentConfiguration.uri.path;
    });
    _dio = createDemoAuthClient(
      _inspector,
      onLogout: () {
        if (mounted) _router.go('/sign-in');
      },
    );
  }

  @override
  void dispose() {
    _dio.close(force: true);
    _router.dispose();
    _inspector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: _router,
        title: 'ECHO GoRouter demo',
        theme: ThemeData(colorSchemeSeed: const Color(0xff16695a)),
      );
}
