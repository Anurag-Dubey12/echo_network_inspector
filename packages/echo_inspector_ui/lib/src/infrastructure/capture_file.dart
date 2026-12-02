import 'dart:convert';
import 'dart:typed_data';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';

/// Reads a local snapshot selected by the user. Cancellation has no result.
Future<({String name, List<NetworkEvent> events})?> pickEchoCapture() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'ECHO capture JSON',
        extensions: ['json'],
        mimeTypes: ['application/json'],
        uniformTypeIdentifiers: ['public.json'],
      ),
    ],
  );
  if (file == null) return null;

  if (await file.length() > maxEchoCaptureBytes) throw echoCaptureSizeError;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.openRead()) {
    if (bytes.length + chunk.length > maxEchoCaptureBytes) {
      throw echoCaptureSizeError;
    }
    bytes.add(chunk);
  }
  // Keep JSON decoding off the UI isolate on native platforms.
  final events = await compute(_decodeCaptureBytes, bytes.takeBytes());
  return (name: file.name, events: events);
}

List<NetworkEvent> _decodeCaptureBytes(Uint8List bytes) {
  final String json;
  try {
    json = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('The capture must use UTF-8 encoding.');
  }
  return decodeEchoTrace(json);
}
