import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/ui_beat.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('views on the beat update together, slower ones on every other beat', (tester) async {
    final fast = <Duration>[];
    final slow = <Duration>[];
    final a = UiBeat.listen(const Duration(microseconds: 16667), fast.add);
    final b = UiBeat.listen(const Duration(microseconds: 33333), slow.add);
    for (var i = 0; i < 6; i++) {
      await tester.pump(UiBeat.period);
    }
    expect(fast, hasLength(6));
    expect(slow, hasLength(3));
    expect(slow.first, UiBeat.period * 2);
    a.cancel();
    b.cancel();
    // The clock stops with nothing listening: a pending timer would fail the test here.
  });

  testWidgets('slower views fire on the same beats, so they draw in the same frames', (tester) async {
    final beats = <String>[];
    var tick = 0;
    final a = UiBeat.listen(const Duration(milliseconds: 50), (_) => beats.add('a$tick'));
    await tester.pump(UiBeat.period); // the second view starts a beat later
    tick++;
    final b = UiBeat.listen(const Duration(milliseconds: 50), (_) => beats.add('b$tick'));
    final c = UiBeat.listen(const Duration(milliseconds: 150), (_) => beats.add('c$tick'));
    for (var i = 0; i < 17; i++) {
      await tester.pump(UiBeat.period);
      tick++;
    }
    expect(
      UiBeat.beatsFor(const Duration(milliseconds: 125)),
      6,
      reason: 'a seek bar at 8 a second, on the 20 fps beats',
    );
    final frames = {for (final s in beats) s.substring(1)};
    final aFrames = {for (final s in beats.where((s) => s.startsWith('a'))) s.substring(1)};
    expect(frames, aFrames, reason: 'b and c draw only on beats a draws on too');
    a.cancel();
    b.cancel();
    c.cancel();
  });

  testWidgets('lightweight caps >40 fps to 40 fps without lowering <=40 fps views', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prev = LayoutPrefs.instance.performance;
    await LayoutPrefs.instance.setPerformance(PerformanceMode.lightweight);
    try {
      final capped = <Duration>[];
      final kept20 = <Duration>[];
      final kept10 = <Duration>[];
      final frames = <Duration>[];
      final a = UiBeat.listen(UiBeat.period, capped.add); // 60 fps -> capped to 40 fps
      final b = UiBeat.listen(const Duration(milliseconds: 50), kept20.add); // 20 fps -> untouched
      final c = UiBeat.listen(const Duration(milliseconds: 100), kept10.add); // 10 fps -> untouched
      final stopFrames = UiBeat.listenFrames(frames.add); // display frames -> capped to 40 fps

      // Pump 200 ms: expect 8 ticks at 40 fps, 4 ticks at 20 fps, 2 ticks at 10 fps.
      for (var i = 0; i < 8; i++) {
        await tester.pump(UiBeat.lightweightPeriod);
      }
      expect(capped, hasLength(8));
      expect(frames, hasLength(8));
      expect(kept20, hasLength(4));
      expect(kept10, hasLength(2));

      a.cancel();
      b.cancel();
      c.cancel();
      stopFrames();
    } finally {
      await LayoutPrefs.instance.setPerformance(prev);
    }
  });
}
