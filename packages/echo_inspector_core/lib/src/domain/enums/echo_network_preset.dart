/// Simulated network conditions for instrumented Dart HTTP clients.
enum EchoNetworkPreset {
  normal('Normal'),

  /// Every call fails as if the device had no connection.
  offline('Offline'),

  /// Every call waits two extra seconds.
  slow('Slow'),

  /// Calls take varying time and about one in three fails.
  unstable('Unstable');

  const EchoNetworkPreset(this.label);
  final String label;
}
