import 'package:bloc/bloc.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';

/// Logs bloc events, state changes, and errors beside the calls they cause.
///
/// Set it once with `Bloc.observer = EchoBlocObserver(inspector)`.
class EchoBlocObserver extends BlocObserver {
  const EchoBlocObserver(
    this.inspector, {
    this.includeValues = false,
    this.logLifecycle = false,
  });

  /// The log tag. Search `tag:bloc` to see only these entries.
  static const tag = 'BLoC';

  final EchoNetworkInspector inspector;

  /// Adds the text of each event and state, not only its type.
  ///
  /// ECHO cannot recognize every private value in that text.
  final bool includeValues;

  /// Also logs when a bloc is created and closed.
  final bool logLifecycle;

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    super.onCreate(bloc);
    if (logLifecycle) _log('${bloc.runtimeType} created');
  }

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    _log('${bloc.runtimeType} received ${event.runtimeType}', value: event);
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    final before = change.currentState.runtimeType;
    final after = change.nextState.runtimeType;
    _log(
      before == after
          ? '${bloc.runtimeType} changed $after'
          : '${bloc.runtimeType}: $before → $after',
      value: change.nextState,
    );
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    inspector.log(
      '${bloc.runtimeType} failed',
      level: EchoLogLevel.error,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  @override
  void onClose(BlocBase<dynamic> bloc) {
    super.onClose(bloc);
    if (logLifecycle) _log('${bloc.runtimeType} closed');
  }

  void _log(String message, {Object? value}) => inspector.log(
        includeValues && value != null ? '$message\n$value' : message,
        level: EchoLogLevel.debug,
        tag: tag,
      );
}
