import 'dart:convert';
import 'dart:io';

import '../domain/echo_history_store.dart';
import 'trace_limits.dart';

/// Stores snapshots in an application-owned file. Select a private directory.
final class FileEchoHistoryStore implements EchoHistoryStore {
  FileEchoHistoryStore(this.file);

  final File file;

  @override
  Future<String?> read() async {
    if (!await file.exists()) return null;
    final bytes = await file.openRead().fold<List<int>>([], (bytes, chunk) {
      if (bytes.length + chunk.length > maxEchoCaptureBytes) {
        throw echoCaptureSizeError;
      }
      return bytes..addAll(chunk);
    });
    return utf8.decode(bytes);
  }

  @override
  Future<void> write(String snapshot) async {
    await file.parent.create(recursive: true);
    final staging = await file.parent.createTemp('.echo-history-');
    final next = File('${staging.path}${Platform.pathSeparator}capture.json');
    try {
      await next.writeAsString(snapshot, flush: true);
      await next.rename(file.absolute.path);
    } finally {
      if (await next.exists()) await next.delete();
      await staging.delete();
    }
  }
}
