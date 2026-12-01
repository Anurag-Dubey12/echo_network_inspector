/// A named application action that can span multiple network sessions.
///
/// A trace belongs to the inspector that created it. Its label is stored with
/// captured events, so use a feature name such as `checkout`.
final class NetworkTrace {
  const NetworkTrace(this.id, this.label);

  final int id;
  final String label;
}
