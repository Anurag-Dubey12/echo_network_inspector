import '../domain/echo_capture_filter.dart';

/// Remembers the calls that a filter left out, so their later events stay out.
final class IgnoredSessions {
  IgnoredSessions(this.filter);

  /// Older sessions belong to calls that finished long ago.
  static const _remembered = 1000;

  final EchoCaptureFilter? filter;
  final _sessions = <int>{};

  /// A call that is already [listed] keeps its result, even when it ends at an
  /// ignored address.
  bool contains(int session, Uri? uri, {required bool listed}) {
    if (_sessions.contains(session)) return true;
    if (listed || !(filter?.ignoresCall(uri) ?? false)) return false;
    _sessions.add(session);
    if (_sessions.length > _remembered) _sessions.remove(_sessions.first);
    return true;
  }
}
