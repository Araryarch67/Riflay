import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/ab_loop.dart';

void main() {
  test('AbLoop sets A and B, swaps reversed markers, and triggers seek on B', () {
    final loop = AbLoop();
    expect(loop.active, isFalse);

    loop.setA(const Duration(seconds: 30), trackId: 't1');
    expect(loop.hasA, isTrue);
    expect(loop.active, isFalse);

    // Reversed B before A swaps them cleanly.
    loop.setB(const Duration(seconds: 15), trackId: 't1');
    expect(loop.active, isTrue);
    expect(loop.pointA, const Duration(seconds: 15));
    expect(loop.pointB, const Duration(seconds: 30));

    final t0 = DateTime(2026, 1, 1, 12, 0, 0);
    expect(loop.checkPosition(const Duration(seconds: 29), now: t0), isNull);
    expect(loop.checkPosition(const Duration(seconds: 30), now: t0), const Duration(seconds: 15));
    expect(loop.loopCount, 1);

    // Debounced within 250ms.
    expect(loop.checkPosition(const Duration(seconds: 30), now: t0.add(const Duration(milliseconds: 100))), isNull);
    expect(
      loop.checkPosition(const Duration(seconds: 30), now: t0.add(const Duration(milliseconds: 300))),
      const Duration(seconds: 15),
    );
    expect(loop.loopCount, 2);

    // Track change clears the loop.
    loop.onTrackChanged('t2');
    expect(loop.active, isFalse);
    expect(loop.hasA, isFalse);
  });

  test('AbLoop toggleAt cycles Off -> A -> B -> Clear', () {
    final loop = AbLoop();
    loop.toggleAt(const Duration(seconds: 10), trackId: 't1');
    expect(loop.pointA, const Duration(seconds: 10));
    expect(loop.pointB, isNull);

    loop.toggleAt(const Duration(seconds: 20), trackId: 't1');
    expect(loop.active, isTrue);

    loop.toggleAt(const Duration(seconds: 25), trackId: 't1');
    expect(loop.active, isFalse);
    expect(loop.hasA, isFalse);
  });
}
