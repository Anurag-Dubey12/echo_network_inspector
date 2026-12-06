import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' show Rect;

import 'package:web/web.dart' as web;

/// Share an attachment through the browser, or download it when unavailable.
/// Web text actions use the clipboard in the inspector.
Future<void> shareEchoCapture(
  String content, {
  required String fileName,
  required String mimeType,
  required bool asFile,
  Rect? origin,
}) async {
  if (!asFile) throw UnsupportedError('Web text sharing uses the clipboard.');

  final file = web.File(
    <JSAny>[content.toJS].toJS,
    fileName,
    web.FilePropertyBag(type: mimeType),
  );
  final navigator = web.window.navigator;
  final data = web.ShareData(
    title: 'ECHO Inspector capture',
    files: <web.File>[file].toJS,
  );
  if (navigator.has('canShare') &&
      navigator.has('share') &&
      navigator.canShare(data)) {
    // Inspect the JavaScript rejection before it crosses into Dart. A user
    // dismissing the share sheet should not trigger an unsolicited download.
    final handled = await _SharePromise(navigator.share(data))
        .then(
          ((JSAny? _) => true.toJS).toJS,
          ((JSAny? error) {
            final name = error != null && error.typeofEquals('object')
                ? (error as JSObject).getProperty<JSAny?>('name'.toJS)
                : null;
            return (name != null &&
                    name.typeofEquals('string') &&
                    (name as JSString).toDart == 'AbortError')
                .toJS;
          }).toJS,
        )
        .toDart;
    if (handled.toDart) return;
  }

  final url = web.URL.createObjectURL(file);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  try {
    web.document.body!.append(link);
    link.click();
  } finally {
    link.remove();
    // Allow the browser to begin reading the blob before releasing it.
    Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  }
}

extension type _SharePromise(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> then(JSFunction onSuccess, JSFunction onError);
}
