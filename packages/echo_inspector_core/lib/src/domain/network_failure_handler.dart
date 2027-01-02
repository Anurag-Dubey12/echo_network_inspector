import 'network_event.dart';

/// Receives a failed call, for example to add it to the app's crash reports.
typedef NetworkFailureHandler = void Function(NetworkEvent failure);
