import 'dart:async';

/// Observes early cancellation of a single-subscription HTTP response.
///
/// The delegate still owns the stream. Forward pause, resume, and cleanup.
Stream<T> observeResponseCancellation<T>(
  Stream<T> stream,
  void Function() onCancel,
) {
  late final StreamSubscription<T> subscription;
  late final StreamController<T> controller;
  var sourceDone = false;
  controller = StreamController<T>(
    sync: true,
    onListen: () {
      subscription = stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: () {
          sourceDone = true;
          unawaited(controller.close());
        },
      );
    },
    onPause: () => subscription.pause(),
    onResume: () => subscription.resume(),
    onCancel: () {
      // A natural close also runs onCancel. The delegate is already done.
      if (sourceDone) return null;
      onCancel();
      return subscription.cancel();
    },
  );
  return controller.stream;
}
