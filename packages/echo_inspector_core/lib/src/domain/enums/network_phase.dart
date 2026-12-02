/// The event's role within a request, connection, or operation.
enum NetworkPhase {
  request,
  response,
  connecting,
  opened,
  sent,
  received,
  closed,
  error,
  console,
  cancelled,
}
