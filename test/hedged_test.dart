import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/hedged.dart';

void main() {
  const every = Duration(milliseconds: 60);

  test('an answer in time is asked for once', () async {
    var asked = 0;
    expect(await hedged((_) async => ++asked, every: every), 1);
    await Future<void>.delayed(every * 3);
    expect(asked, 1);
  });

  test('a silent ask gets another beside it, and its late answer is handed back', () async {
    final first = Completer<String>();
    final late = <String>[];
    final answer = await hedged(
      (attempt) => attempt == 0 ? first.future : Future.value('second'),
      every: every,
      unused: late.add,
    );
    expect(answer, 'second');
    first.complete('first');
    await pumpEventQueue();
    expect(late, ['first']);
  });

  test('a slow first answer still wins while the others are silent', () async {
    final answer = await hedged(
      (attempt) => attempt == 0 ? Future.delayed(every * 4, () => 'slow') : Completer<String>().future,
      every: every,
    );
    expect(answer, 'slow');
  });

  test('failures are followed at once, and the last is thrown', () async {
    var asked = 0;
    final took = Stopwatch()..start();
    await expectLater(
      hedged<void>((attempt) async {
        asked++;
        throw StateError('$attempt');
      }, every: const Duration(seconds: 5)),
      throwsA(isA<StateError>().having((e) => e.message, 'message', '2')),
    );
    expect(asked, 3);
    await expectLater(
      hedged<void>(
        (attempt) async {
          asked++;
          throw StateError('$attempt');
        },
        every: const Duration(seconds: 5),
        retryFailed: false,
      ),
      throwsStateError,
    );
    expect(asked, 4, reason: 'the caller waits and tries again itself');
    expect(took.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
