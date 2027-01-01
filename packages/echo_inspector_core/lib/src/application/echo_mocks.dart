import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../domain/echo_mock.dart';

/// The editable mock list for one inspector. Rules last for the app session.
class EchoMocks extends ChangeNotifier {
  final _rules = <EchoMock>[];
  bool _disposed = false;

  /// Rules in priority order. The most recently added match wins.
  List<EchoMock> get rules => List.unmodifiable(_rules);

  int get activeCount => _rules.where((rule) => rule.enabled).length;

  void add(EchoMock mock) {
    if (_disposed) return;
    _rules.insert(0, mock);
    notifyListeners();
  }

  /// Swaps [current] for [replacement] and keeps its priority.
  void replace(EchoMock current, EchoMock replacement) {
    final index = _rules.indexOf(current);
    if (index < 0) return;
    _rules[index] = replacement;
    notifyListeners();
  }

  void remove(EchoMock mock) {
    if (_rules.remove(mock)) notifyListeners();
  }

  void clear() {
    if (_rules.isEmpty) return;
    _rules.clear();
    notifyListeners();
  }

  EchoMock? match(String method, Uri uri) {
    for (final rule in _rules) {
      if (rule.matches(method, uri)) return rule;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _rules.clear();
    super.dispose();
  }
}
