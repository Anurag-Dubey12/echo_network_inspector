import 'dart:io';

import '../../application/inspector.dart';
import 'echo_http_client.dart';

/// Records Dart HTTP calls that no ECHO adapter already records.
///
/// This covers clients built on dart:io, including `Image.network`. Clients
/// created earlier, plugins with their own native networking, and code running
/// in another isolate stay outside it. An [HttpOverrides] that is already
/// installed keeps working. One installed later replaces this capture.
///
/// The returned callback stops the capture.
void Function() attachEchoAutoCapture(EchoNetworkInspector inspector) {
  if (!inspector.isCapturing) return () {};
  final previous = HttpOverrides.current;
  final overrides = _EchoHttpOverrides(inspector, previous);
  HttpOverrides.global = overrides;
  return () {
    overrides.active = false;
    // Something installed later may delegate here, so leave its chain intact.
    if (identical(HttpOverrides.current, overrides)) {
      HttpOverrides.global = previous;
    }
  };
}

final class _EchoHttpOverrides extends HttpOverrides {
  _EchoHttpOverrides(this._inspector, this._previous);

  final EchoNetworkInspector _inspector;
  final HttpOverrides? _previous;
  bool active = true;

  @override
  HttpClient createHttpClient(SecurityContext? context) => EchoHttpClient(
        _inspector,
        _previous?.createHttpClient(context) ?? super.createHttpClient(context),
        () => active,
      );

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      _previous?.findProxyFromEnvironment(url, environment) ??
      super.findProxyFromEnvironment(url, environment);
}
