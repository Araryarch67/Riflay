import 'dart:async';

/// Asks once, and again beside it each time [every] passes with no answer, up to [tries] times: the first answer wins.
/// On a weak signal a connection often goes silent without closing. Waiting for it takes its whole timeout; giving up
/// on it early would never let a merely slow network answer. An ask that fails is followed by the next at once, and
/// the last failure is thrown when all did; without [retryFailed] (a caller that waits between its own tries) it is
/// thrown as soon as no other ask is open. Answers that come too late go to [unused].
Future<T> hedged<T>(
  Future<T> Function(int attempt) ask, {
  Duration every = const Duration(seconds: 2),
  int tries = 3,
  bool retryFailed = true,
  void Function(T late)? unused,
}) {
  final answer = Completer<T>();
  var started = 0, failed = 0;
  Timer? next;
  void start() {
    next?.cancel();
    if (answer.isCompleted || started >= tries) return;
    final attempt = started++;
    if (started < tries) next = Timer(every, start);
    Future.sync(() => ask(attempt)).then(
      (value) {
        if (answer.isCompleted) return unused?.call(value);
        next?.cancel();
        answer.complete(value);
      },
      onError: (Object e, StackTrace s) {
        failed++;
        if (answer.isCompleted) return;
        if (failed == tries || (!retryFailed && failed == started)) {
          next?.cancel();
          return answer.completeError(e, s);
        }
        if (retryFailed) start();
      },
    );
  }

  start();
  return answer.future;
}
