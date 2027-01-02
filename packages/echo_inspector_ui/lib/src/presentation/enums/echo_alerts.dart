/// Which events show a short pop-up over the app.
enum EchoAlerts {
  /// No pop-ups. The floating circle still turns red after a failure.
  none,

  /// Failed calls and error logs.
  failures,

  /// Every finished call, as well as error logs.
  all,
}
