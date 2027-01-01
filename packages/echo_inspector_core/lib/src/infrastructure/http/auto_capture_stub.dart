import '../../application/inspector.dart';

/// Browsers give Dart no hook for this, so nothing is captured.
void Function() attachEchoAutoCapture(EchoNetworkInspector inspector) => () {};
