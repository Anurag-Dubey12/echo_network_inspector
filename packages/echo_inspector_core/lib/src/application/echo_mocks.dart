import 'dart:math';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../domain/echo_history_store.dart';
import '../domain/echo_mock.dart';
import '../domain/enums/echo_network_preset.dart';
import 'echo_capture_server.dart';
import 'mock_set_codec.dart';

/// Simulated responses and network conditions for one inspector.
///
/// A matching rule answers first, then the capture server, then the network
/// preset. Rules last beyond a restart only after [attachStore]. The server and
/// the preset always reset.
class EchoMocks extends ChangeNotifier {
  final _rules = <EchoMock>[];
  bool _disposed = false;
  final _random = Random();
  EchoNetworkPreset _network = EchoNetworkPreset.normal;
  EchoCaptureServer? _server;
  bool _allowUnmatched = false;

  static final _offline = EchoMock.connectionError(url: '*');
  static final _slow =
      EchoMock.latency(url: '*', delay: const Duration(seconds: 2));

  /// Simulated conditions for calls that no rule or saved response answers.
  EchoNetworkPreset get network => _network;
  set network(EchoNetworkPreset value) {
    if (_disposed || value == _network) return;
    _network = value;
    notifyListeners();
  }

  /// The capture answering calls, if any.
  EchoCaptureServer? get server => _server;

  /// Whether calls missing from the capture may reach the real server.
  bool get allowsUnmatched => _allowUnmatched;

  /// Answers calls from [server], or stops with null.
  ///
  /// Calls missing from the capture fail unless [allowUnmatched] is true.
  void serve(EchoCaptureServer? server, {bool allowUnmatched = false}) {
    if (_disposed) return;
    _server = server;
    _allowUnmatched = allowUnmatched;
    notifyListeners();
  }

  /// Whether any simulation can change a call.
  bool get isActive =>
      activeCount > 0 ||
      _server != null ||
      _network != EchoNetworkPreset.normal;

  /// Rules in priority order. The most recently added match wins.
  List<EchoMock> get rules => List.unmodifiable(_rules);

  int get activeCount => _rules.where((rule) => rule.enabled).length;

  /// Restores saved rules from [store] and saves every later change to it.
  ///
  /// Add rules written in code first. A saved copy of one is not added twice.
  Future<void> attachStore(
    EchoHistoryStore store, {
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    if (_disposed) return;
    if (_store != null) throw StateError('Attach a mock store only once.');
    _store = store;
    try {
      final saved = await store.read();
      if (saved != null) import(decodeEchoMocks(saved));
    } catch (_) {
      _store = null;
      rethrow;
    }
    if (_disposed) return;
    _saved = encodeEchoMocks(_rules);
    _onStoreError = onError;
    addListener(_save);
  }

  EchoHistoryStore? _store;
  String? _saved;
  void Function(Object, StackTrace)? _onStoreError;
  Future<void> _saving = Future.value();

  void _save() {
    final next = encodeEchoMocks(_rules);
    if (next == _saved) return;
    _saved = next;
    // Writes run in order, so the newest rules are always stored last.
    _saving = _saving
        .then((_) => _store!.write(next))
        .catchError((Object error, StackTrace stack) {
      _saved = null;
      _onStoreError?.call(error, stack);
    });
  }

  /// Completes when every change so far is stored.
  Future<void> flush() => _saving;

  /// Adds [mocks] after the current rules and returns how many were new.
  int import(Iterable<EchoMock> mocks) {
    if (_disposed) return 0;
    final known = {
      for (final rule in _rules) encodeEchoMocks([rule])
    };
    final added = [
      for (final mock in mocks)
        if (known.add(encodeEchoMocks([mock]))) mock,
    ];
    if (added.isNotEmpty) {
      _rules.addAll(added);
      notifyListeners();
    }
    return added.length;
  }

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

  /// Whether [resolve] could change a call, without using a saved response.
  bool mayApply(String method, Uri uri) =>
      _server != null ||
      _network != EchoNetworkPreset.normal ||
      _rules
          .any((rule) => rule.matches(method, uri, operation: rule.operation));

  /// Resolves one call. Call once per request, since saved responses advance.
  EchoMock? resolve(String method, Uri uri, {String? operation}) {
    for (final rule in _rules) {
      if (rule.matches(method, uri, operation: operation)) return rule;
    }
    if (_server case final server?) {
      final saved = server.next(method, uri, operation: operation);
      if (saved != null) return saved;
      if (!_allowUnmatched) return _offline;
    }
    return switch (_network) {
      EchoNetworkPreset.normal => null,
      EchoNetworkPreset.offline => _offline,
      EchoNetworkPreset.slow => _slow,
      EchoNetworkPreset.unstable => _unstable(),
    };
  }

  EchoMock _unstable() {
    final delay = Duration(milliseconds: 200 + _random.nextInt(1800));
    return _random.nextInt(3) == 0
        ? EchoMock.connectionError(url: '*', delay: delay)
        : EchoMock.latency(url: '*', delay: delay);
  }

  @override
  void dispose() {
    _disposed = true;
    _rules.clear();
    _server = null;
    super.dispose();
  }
}
