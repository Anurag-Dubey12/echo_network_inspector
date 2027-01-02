import 'package:bloc/bloc.dart';
import 'package:echo_inspector_bloc/echo_inspector_bloc.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter_test/flutter_test.dart';

final class LoginPressed {
  @override
  String toString() => 'LoginPressed(token: private)';
}

final class LoginBloc extends Bloc<LoginPressed, Object> {
  LoginBloc() : super(0) {
    on<LoginPressed>((event, emit) => emit('signed in'));
  }
}

final class CounterCubit extends Cubit<int> {
  CounterCubit() : super(0);

  void increment() => emit(state + 1);
  void fail() => addError(StateError('no stock'), StackTrace.current);
}

void main() {
  final previous = Bloc.observer;
  late EchoNetworkInspector inspector;

  setUp(() => inspector = EchoNetworkInspector());
  tearDown(() {
    Bloc.observer = previous;
    inspector.dispose();
  });

  List<String?> logs() => [for (final event in inspector.events) event.payload];

  test('logs events, changes, and errors by type', () async {
    Bloc.observer = EchoBlocObserver(inspector);
    final login = LoginBloc()..add(LoginPressed());
    await login.stream.first;
    await login.close();
    final counter = CounterCubit()
      ..increment()
      ..fail();
    await counter.close();

    expect(logs().take(3), [
      'LoginBloc received LoginPressed',
      'LoginBloc: int → String',
      'CounterCubit changed int',
    ]);
    final error = inspector.events.last;
    expect(error.label, EchoLogLevel.error.label);
    expect(error.details, EchoBlocObserver.tag);
    expect(error.payload, contains('no stock'));
    expect(inspector.events, hasLength(4));
  });

  test('adds masked values and the lifecycle when asked', () async {
    Bloc.observer =
        EchoBlocObserver(inspector, includeValues: true, logLifecycle: true);
    final login = LoginBloc()..add(LoginPressed());
    await login.stream.first;
    await login.close();

    expect(logs().first, 'LoginBloc created');
    expect(logs()[1], contains('token: [REDACTED]'));
    expect(logs()[1], isNot(contains('private')));
    expect(logs()[2], endsWith('signed in'));
    expect(logs().last, 'LoginBloc closed');
  });
}
