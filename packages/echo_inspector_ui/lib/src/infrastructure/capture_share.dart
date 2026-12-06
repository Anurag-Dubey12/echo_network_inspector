// Keep the native share plugin outside the Dart Wasm import graph.
export 'capture_share_native.dart'
    if (dart.library.js_interop) 'capture_share_web.dart';
