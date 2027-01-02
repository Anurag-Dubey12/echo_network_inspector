import 'network_event.dart';

/// Receives an app log, for example to add it to the app's crash reports.
typedef EchoLogHandler = void Function(NetworkEvent log);
