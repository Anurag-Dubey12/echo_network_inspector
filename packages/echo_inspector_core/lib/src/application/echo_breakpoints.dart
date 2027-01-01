import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../domain/echo_breakpoint.dart';
import '../domain/enums/echo_pause_stage.dart';

/// What to do with a held call.
///
/// Null fields keep the original value. [headers] lists only changed headers,
/// where a null value removes one.
typedef EchoPauseDecision = ({
  bool fail,
  Map<String, String?> headers,
  String? body,
  int? statusCode,
});

const EchoPauseDecision _unchanged =
    (fail: false, headers: {}, body: null, statusCode: null);

/// Whether a decision alters the call.
extension EchoPauseDecisionChange on EchoPauseDecision {
  bool get edited => headers.isNotEmpty || body != null || statusCode != null;
}

/// A call waiting at a breakpoint. Resume or fail it once.
final class EchoPausedCall {
  EchoPausedCall._({
    required this.stage,
    required this.method,
    required this.url,
    required Map<String, String> headers,
    required this.body,
    required this.statusCode,
  }) : headers = Map.unmodifiable(headers);

  final EchoPauseStage stage;
  final String method;
  final String url;
  final Map<String, String> headers;

  /// Editable body text, or null when this body cannot be edited.
  final String? body;
  final int? statusCode;
  final _decision = Completer<EchoPauseDecision>();

  bool get isWaiting => !_decision.isCompleted;

  /// Continues the call with any edited values.
  void resume({Map<String, String>? headers, String? body, int? statusCode}) =>
      _finish((
        fail: false,
        headers: headers == null ? const {} : _changes(headers),
        body: this.body == null || body == this.body ? null : body,
        statusCode: statusCode == this.statusCode ? null : statusCode,
      ));

  /// Ends the call with a connection error.
  void fail() =>
      _finish((fail: true, headers: const {}, body: null, statusCode: null));

  void _finish(EchoPauseDecision decision) {
    if (isWaiting) _decision.complete(decision);
  }

  Map<String, String?> _changes(Map<String, String> edited) => {
        for (final name in headers.keys)
          if (!edited.containsKey(name)) name: null,
        for (final MapEntry(:key, :value) in edited.entries)
          if (headers[key] != value) key: value,
      };
}

/// Breakpoint rules and the calls they currently hold.
class EchoBreakpoints extends ChangeNotifier {
  /// Held calls continue unchanged after this time, so none waits forever.
  Duration timeout = const Duration(minutes: 5);

  final _rules = <EchoBreakpoint>[];
  final _paused = <EchoPausedCall>[];
  bool _disposed = false;

  List<EchoBreakpoint> get rules => List.unmodifiable(_rules);

  /// Waiting calls, oldest first.
  List<EchoPausedCall> get paused => List.unmodifiable(_paused);
  int get activeCount => _rules.where((rule) => rule.enabled).length;

  void add(EchoBreakpoint rule) {
    if (_disposed) return;
    _rules.insert(0, rule);
    notifyListeners();
  }

  void replace(EchoBreakpoint current, EchoBreakpoint replacement) {
    final index = _rules.indexOf(current);
    if (index < 0) return;
    _rules[index] = replacement;
    notifyListeners();
  }

  void remove(EchoBreakpoint rule) {
    if (_rules.remove(rule)) notifyListeners();
  }

  /// Removes every rule and lets all held calls continue unchanged.
  void clear() {
    _rules.clear();
    resumeAll();
    if (!_disposed) notifyListeners();
  }

  void resumeAll() {
    for (final call in [..._paused]) {
      call.resume();
    }
  }

  bool matches(EchoPauseStage stage, String method, Uri uri) =>
      _rules.any((rule) => rule.matches(stage, method, uri));

  /// Holds a call until it is resumed, [cancelled], or timed out.
  Future<EchoPauseDecision> hold({
    required EchoPauseStage stage,
    required String method,
    required String url,
    required Map<String, String> headers,
    String? body,
    int? statusCode,
    Future<void>? cancelled,
  }) async {
    if (_disposed) return _unchanged;
    final call = EchoPausedCall._(
      stage: stage,
      method: method,
      url: url,
      headers: headers,
      body: body,
      statusCode: statusCode,
    );
    _paused.add(call);
    notifyListeners();
    final timer = Timer(timeout, call.resume);
    unawaited(cancelled?.then((_) => call.resume()));
    try {
      return await call._decision.future;
    } finally {
      timer.cancel();
      _paused.remove(call);
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    clear();
    super.dispose();
  }
}
