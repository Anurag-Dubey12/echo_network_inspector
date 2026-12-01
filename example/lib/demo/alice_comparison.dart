import 'package:alice/alice.dart';
import 'package:alice/model/alice_configuration.dart';
import 'package:alice_dio/alice_dio_adapter.dart';
import 'package:alice_http/alice_http_adapter.dart';
import 'package:alice_http/alice_http_extensions.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'alice_redacting_storage.dart';

/// Hooks the sample's HTTP clients into the official Alice inspector.
class AliceComparison {
  AliceComparison(GlobalKey<NavigatorState> navigatorKey)
    : _alice = Alice(
        configuration: AliceConfiguration(
          showShareButton: true,
          navigatorKey: navigatorKey,
          showNotification:
              !kIsWeb && const bool.fromEnvironment('ALICE_NOTIFICATIONS'),
          showInspectorOnShake: false,
          storage: AliceRedactingStorage(),
        ),
      ) {
    _alice.addAdapter(_dioAdapter);
    _alice.addAdapter(_httpAdapter);
  }

  final Alice _alice;
  final _dioAdapter = AliceDioAdapter();
  final _httpAdapter = AliceHttpAdapter();

  void attachTo(Dio dio) => dio.interceptors.add(_dioAdapter);

  /// Records the response from the original call without sending it again.
  Future<http.Response> observeHttp(
    Future<http.Response> response, {
    String? body,
  }) => response.interceptWithAlice(_httpAdapter, body: body);

  void open() => _alice.showInspector();
}
