import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/poster/clip_picker.dart';

void main() {
  test('the export range stays inside the song', () {
    const song = Duration(minutes: 3);
    expect(clipStartIn(const Duration(seconds: 40), 15, song), const Duration(seconds: 40));
    expect(clipStartIn(const Duration(minutes: 5), 15, song), const Duration(seconds: 165));
    expect(clipStartIn(const Duration(seconds: -3), 15, song), Duration.zero);
    expect(clipStartIn(const Duration(seconds: 10), 30, const Duration(seconds: 20)), Duration.zero);
  });

  Future<List<Duration>> pump(WidgetTester tester, {Duration start = Duration.zero, double? progress}) async {
    final starts = <Duration>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) => ClipPicker(
              lengthSec: 15,
              onLength: (_) {},
              total: const Duration(minutes: 3),
              start: starts.lastOrNull ?? start,
              bars: Uint8List.fromList(List.generate(200, (i) => i % 255)),
              progress: progress,
              onStart: (at) => set(() => starts.add(at)),
            ),
          ),
        ),
      ),
    );
    return starts;
  }

  testWidgets('dragging right goes back, never before the start of the song', (tester) async {
    final starts = await pump(tester, start: const Duration(seconds: 20));
    await tester.drag(find.byKey(const ValueKey('posterClipWave')), const Offset(60, 0));
    expect(starts.last, lessThan(const Duration(seconds: 20)));
    await tester.drag(find.byKey(const ValueKey('posterClipWave')), const Offset(2000, 0));
    expect(starts.last, Duration.zero);
    await tester.drag(find.byKey(const ValueKey('posterClipWave')), const Offset(-20000, 0));
    expect(starts.last, const Duration(seconds: 165), reason: 'the last 15 seconds');
  });

  testWidgets('the mouse wheel moves the start a second a notch', (tester) async {
    final starts = await pump(tester, start: const Duration(seconds: 10));
    final at = tester.getCenter(find.byKey(const ValueKey('posterClipWave')));
    await tester.sendEventToBinding(const PointerScrollEvent(scrollDelta: Offset(0, 40)).copyWith(position: at));
    expect(starts.last, const Duration(seconds: 11));
    await tester.pump();
    await tester.sendEventToBinding(const PointerScrollEvent(scrollDelta: Offset(0, -40)).copyWith(position: at));
    expect(starts.last, const Duration(seconds: 10));
  });

  testWidgets('a stream with no waveform still draws, playing or not', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClipPicker(lengthSec: 10, onLength: (_) {}, total: const Duration(minutes: 2), progress: 0.4),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('posterClipWave')), findsOneWidget);
  });
}
