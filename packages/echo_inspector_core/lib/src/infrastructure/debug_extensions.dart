import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;

import '../../echo_inspector_core.dart';
import 'trace_export.dart';

EchoNetworkInspector? _current;
bool _registered = false;
int _attachment = 0;

/// Exposes the current inspector through Dart VM Service in native debug builds.
///
/// Only sanitized entries are returned. Pass null to detach the inspector
/// without unregistering the VM-wide extension names.
void attachEchoInspectorVmService(EchoNetworkInspector? inspector) {
  if (!kDebugMode || kIsWeb) return;
  _current = inspector;
  _attachment = DateTime.now().microsecondsSinceEpoch;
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
  // Sends only events newer than `since`, so a desktop viewer can follow along.
  // `ids` lists every retained event and shows which ones have left.
  developer.registerExtension('ext.echoNetworkInspector.sync', (
    method,
    parameters,
  ) async {
    final inspector = _current;
    final events = inspector?.events ?? const <NetworkEvent>[];
    final since = int.tryParse(parameters['since'] ?? '') ?? -1;
    final sameSource = parameters['source'] == '$_attachment';
    final page = <NetworkEvent>[];
    var size = 0;
    for (final event in events) {
      if (sameSource && event.id <= since) continue;
      // Send large captures in parts that each stay within the format limits.
      if (page.length == 1000 || size > 4 * 1024 * 1024) break;
      page.add(event);
      size += event.payload?.length ?? 0;
    }
    try {
      return developer.ServiceExtensionResponse.result(jsonEncode({
        'attached': inspector != null,
        'source': '$_attachment',
        'ids': [for (final event in events) event.id],
        'dropped': inspector?.droppedEntries ?? 0,
        'capture': encodeEchoTrace(page),
      }));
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

/// Detaches [inspector] unless another one has replaced it.
void detachEchoInspectorVmService(EchoNetworkInspector inspector) {
  if (identical(_current, inspector)) _current = null;
}
