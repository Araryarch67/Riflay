import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/listening_streak.dart';
import 'package:riflay/ui/widgets/streak_badge.dart';

void main() {
  test('the flame starts and ends at rest and moves in between, within a flame-sized range', () {
    expect(streakFlameMotion(0), (stretch: 0.0, sway: 0.0, glow: 0.0));
    expect(streakFlameMotion(8.4), (stretch: 0.0, sway: 0.0, glow: 0.0));
    var moved = 0;
    for (var t = 0.1; t < 8.4; t += 0.1) {
      final m = streakFlameMotion(t);
      expect(m.stretch.abs(), lessThanOrEqualTo(0.13));
      expect(m.sway.abs(), lessThanOrEqualTo(0.9));
      expect(m.glow, inInclusiveRange(0, 1));
      if (m.stretch.abs() > 0.01) moved++;
    }
    expect(moved, greaterThan(40));
    // The core runs on its own phase, so it doesn't move in step with the body.
    expect(streakFlameMotion(3, phase: 1.9).stretch, isNot(closeTo(streakFlameMotion(3).stretch, 0.001)));
  });

  testWidgets('a lit flame has its core and glow, a dim one is the bare grey icon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            StreakFlame(tier: StreakTier.gold, size: 40),
            StreakFlame(tier: StreakTier.gold, size: 40, dim: true),
          ],
        ),
      ),
    );
    final flames = find.byIcon(Icons.local_fire_department_rounded);
    expect(flames, findsNWidgets(3), reason: 'body + core for the lit one, body only for the dim one');
    expect(tester.takeException(), isNull);
  });
}
