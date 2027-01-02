import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_riverpod/echo_inspector_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

final class Counter extends Notifier<int> {
  @override
  int build() => 0;

  void increment() => state++;
}

final counter = NotifierProvider<Counter, int>(Counter.new, name: 'counter');
final broken = Provider<int>(
  (ref) => throw StateError('no stock'),
  name: 'broken',
);

void main() {
  late EchoNetworkInspector inspector;

  setUp(() => inspector = EchoNetworkInspector());
  tearDown(() => inspector.dispose());

  test('logs changes and failures', () {
    final container = ProviderContainer(
      observers: [EchoProviderObserver(inspector)],
    );
    container.listen(counter, (_, _) {});
    container.read(counter.notifier).increment();
    expect(() => container.read(broken), throwsA(anything));
    container.dispose();

    final [change, failure] = inspector.events;
    expect(change.payload, 'counter changed int');
    expect(change.details, EchoProviderObserver.tag);
    expect(failure.label, EchoLogLevel.error.label);
    expect(failure.payload, startsWith('broken failed'));
    expect(failure.payload, contains('no stock'));
  });

  test('adds values and the lifecycle when asked', () {
    final container = ProviderContainer(
      observers: [
        EchoProviderObserver(
          inspector,
          includeValues: true,
          logLifecycle: true,
        ),
      ],
    );
    container.listen(counter, (_, _) {});
    container.read(counter.notifier).increment();
    container.dispose();

    expect(
      [for (final event in inspector.events) event.payload],
      ['counter created int\n0', 'counter changed int\n1', 'counter disposed'],
    );
  });
}
