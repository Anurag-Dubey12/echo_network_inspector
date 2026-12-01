import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

/// Sends an export as text or a named attachment through the platform.
Future<ShareResult> shareEchoCapture(
  String content, {
  required String fileName,
  required String mimeType,
  required bool asFile,
  Rect? origin,
}) {
  return SharePlus.instance.share(
    ShareParams(
      text: asFile ? null : content,
      subject: 'ECHO Inspector capture',
      files: asFile
          ? [XFile.fromData(utf8.encode(content), mimeType: mimeType)]
          : null,
      fileNameOverrides: asFile ? [fileName] : null,
      title: 'ECHO Inspector capture',
      sharePositionOrigin: origin,
      downloadFallbackEnabled: true,
    ),
  );
}
