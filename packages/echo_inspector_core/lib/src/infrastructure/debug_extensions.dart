import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;

import '../../echo_inspector_core.dart';
import 'trace_export.dart';

EchoNetworkInspector? _current;
bool _registered = false;

/// Exposes the current inspector through Dart VM Service in native debug builds.
///
/// Only sanitized entries are returned. Pass null to detach the inspector
/// without unregistering the VM-wide extension names.
void attachEchoInspectorVmService(EchoNetworkInspector? inspector) {
  if (!kDebugMode || kIsWeb) return;
  _current = inspector;
  if (_registered) return;
  _registered = true;

  developer.registerExtension('ext.echoNetworkInspector.getEvents', (
    method,
    parameters,
  ) async {
    final events = _current?.events ?? const <NetworkEvent>[];
    try {
      return developer.ServiceExtensionResponse.result(encodeEchoTrace(events));
    } on FormatException catch (error) {
      return developer.ServiceExtensionResponse.error(
        developer.ServiceExtensionResponse.extensionError,
        jsonEncode({'message': error.message}),
      );
    }
  });
  developer.registerExtension('ext.echoNetworkInspector.clear',
      (method, parameters) async {
    _current?.clear();
    return developer.ServiceExtensionResponse.result('{"ok":true}');
  });
}
