import 'dart:convert';
import 'dart:typed_data';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';

import 'bug_report_capture.dart';

/// Reads a capture or bug report selected by the user.
///
/// Cancellation has no result.
Future<({String name, List<NetworkEvent> events})?> pickEchoCapture() async {
  final file = await _pick(const [
    XTypeGroup(
      label: 'ECHO capture or bug report',
      extensions: ['json', 'html'],
      mimeTypes: ['application/json', 'text/html'],
      uniformTypeIdentifiers: ['public.json', 'public.html'],
    ),
  ]);
  if (file == null) return null;
  // Keep JSON decoding off the UI isolate on native platforms.
  final events = await compute(_decodeCaptureBytes, file.bytes);
  return (name: file.name, events: events);
}

/// Reads shared mock rules. Cancellation has no result.
Future<List<EchoMock>?> pickEchoMocks() async {
  final file = await _pick(const [
    XTypeGroup(
      label: 'ECHO mock JSON',
      extensions: ['json'],
      mimeTypes: ['application/json'],
      uniformTypeIdentifiers: ['public.json'],
    ),
  ]);
  return file == null ? null : decodeEchoMocks(_text(file.bytes));
}

Future<({String name, Uint8List bytes})?> _pick(List<XTypeGroup> types) async {
  final file = await openFile(acceptedTypeGroups: types);
  if (file == null) return null;

  if (await file.length() > maxEchoCaptureBytes) throw echoCaptureSizeError;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.openRead()) {
    if (bytes.length + chunk.length > maxEchoCaptureBytes) {
      throw echoCaptureSizeError;
    }
    bytes.add(chunk);
  }
  return (name: file.name, bytes: bytes.takeBytes());
}

List<NetworkEvent> _decodeCaptureBytes(Uint8List bytes) {
  final text = _text(bytes);
  return decodeEchoTrace(extractCapture(text) ?? text);
}

String _text(Uint8List bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('The file must use UTF-8 encoding.');
  }
}
