/// Severity of an application log in the ECHO timeline.
enum EchoLogLevel {
  debug('Debug log'),
  info('Info log'),
  warning('Warning log'),
  error('Error log');

  const EchoLogLevel(this.label);

  /// The event label shown in the inspector and exports.
  final String label;
}
