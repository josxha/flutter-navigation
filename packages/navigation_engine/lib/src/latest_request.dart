import 'dart:async';

/// Runs one request at a time. A new one replaces the one before, whose answer
/// or error is then ignored.
class LatestRequest {
  void Function()? _cancel;

  /// Whether a request waits for its answer.
  bool get isRunning => _cancel != null;

  /// Returns the answer of [request] in a record, or null if it was replaced or
  /// canceled meanwhile. Throws its error, and a [TimeoutException] after
  /// [timeout].
  Future<(T,)?> run<T>(
    Future<T> Function() request, {
    Duration? timeout,
  }) {
    cancel();
    final answer = Completer<(T,)?>();
    Timer? timer;
    void finish(void Function() complete) {
      if (answer.isCompleted) return;
      timer?.cancel();
      _cancel = null;
      complete();
    }

    _cancel = () => finish(() => answer.complete(null));
    if (timeout != null) {
      timer = Timer(
        timeout,
        () => finish(
          () => answer.completeError(
            TimeoutException('No answer', timeout),
            StackTrace.current,
          ),
        ),
      );
    }
    unawaited(
      Future.sync(request).then(
        (value) => finish(() => answer.complete((value,))),
        onError: (Object error, StackTrace stackTrace) =>
            finish(() => answer.completeError(error, stackTrace)),
      ),
    );
    return answer.future;
  }

  /// Ignores the answer of the current request, if there is one.
  void cancel() => _cancel?.call();
}
