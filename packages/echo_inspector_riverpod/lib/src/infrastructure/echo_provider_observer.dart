import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:riverpod/riverpod.dart';

/// Logs provider changes and errors beside the calls they cause.
///
/// Pass it to the `observers` of a `ProviderScope` or `ProviderContainer`.
base class EchoProviderObserver extends ProviderObserver {
  const EchoProviderObserver(
    this.inspector, {
    this.includeValues = false,
    this.logLifecycle = false,
  });

  /// The log tag. Search `tag:riverpod` to see only these entries.
  static const tag = 'Riverpod';

  final EchoNetworkInspector inspector;

  /// Adds the text of each value, not only its type.
  ///
  /// ECHO cannot recognize every private value in that text.
  final bool includeValues;

  /// Also logs when a provider is created and disposed.
  final bool logLifecycle;

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (!logLifecycle) return;
    _log('${_name(context)} created ${value.runtimeType}', value: value);
  }

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    final before = previousValue.runtimeType;
    final after = newValue.runtimeType;
    _log(
      before == after
          ? '${_name(context)} changed $after'
          : '${_name(context)}: $before → $after',
      value: newValue,
    );
  }

  @override
  void providerDidFail(
    ProviderObserverContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    inspector.log(
      '${_name(context)} failed',
      level: EchoLogLevel.error,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    if (logLifecycle) _log('${_name(context)} disposed');
  }

  String _name(ProviderObserverContext context) =>
      context.provider.name ?? '${context.provider.runtimeType}';

  void _log(String message, {Object? value}) => inspector.log(
    includeValues && value != null ? '$message\n$value' : message,
    level: EchoLogLevel.debug,
    tag: tag,
  );
}
