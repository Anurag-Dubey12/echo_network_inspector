import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

/// Sends an export as text or a named attachment through the platform.
Future<void> shareEchoCapture(
  String content, {
  required String fileName,
  required String mimeType,
  required bool asFile,
  Rect? origin,
}) async {
  const subject = 'ECHO Inspector capture';
  // The static API is available on the Flutter 3.19-compatible plugin release.
  if (asFile) {
    // ignore: deprecated_member_use
    await Share.shareXFiles(
      [XFile.fromData(utf8.encode(content), mimeType: mimeType)],
      fileNameOverrides: [fileName],
      subject: subject,
      sharePositionOrigin: origin,
    );
  } else {
    // ignore: deprecated_member_use
    await Share.share(content, subject: subject, sharePositionOrigin: origin);
  }
}
