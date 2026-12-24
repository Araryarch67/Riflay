import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/smooth_scroll.dart';

void main() {
  Future<SmoothScrollController> list(WidgetTester tester) async {
    final controller = SmoothScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          height: 600,
          child: ListView.builder(
            controller: controller,
            itemCount: 500,
            itemBuilder: (_, i) => SizedBox(height: 50, child: Text('$i')),
          ),
        ),
      ),
    );
    return controller;
  }

  Future<void> wheel(WidgetTester tester, double dy, {int times = 1}) async {
    final at = tester.getCenter(find.byType(ListView));
    for (var i = 0; i < times; i++) {
      await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: Offset(0, dy)));
    }
  }

  testWidgets('one huge wheel event moves a notch, not a page', (tester) async {
    final controller = await list(tester);
    await wheel(tester, 5000);
    await tester.pumpAndSettle();
    expect(controller.offset, 160);
  });

  testWidgets('a burst of ticks cannot pile up into a jump past the screen', (tester) async {
    final controller = await list(tester);
    await wheel(tester, 120, times: 40);
    await tester.pumpAndSettle();
    expect(controller.offset, lessThanOrEqualTo(360 + 1), reason: 'at most 0.6 of the 600 px viewport ahead');
    expect(controller.offset, greaterThan(0));
  });

  testWidgets('a list in SmoothWheel glides on a computer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SmoothWheel(
          builder: (_, wheel) => ListView(controller: wheel, children: const [SizedBox(height: 5000)]),
        ),
      ),
    );
    final position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
    await wheel(tester, 100);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(position.pixels, inExclusiveRange(0, 100));
    await tester.pumpAndSettle();
    expect(position.pixels, 100);
  });

  testWidgets('turning the wheel back starts from where the list is', (tester) async {
    final controller = await list(tester);
    controller.jumpTo(1000);
    await wheel(tester, 120, times: 3);
    await tester.pump(const Duration(milliseconds: 16));
    await wheel(tester, -120);
    await tester.pumpAndSettle();
    expect(controller.offset, lessThan(1000), reason: 'back up from where it was, not from where it was headed');
  });

  testWidgets('a tick mid-glide moves the target: the list keeps going one way, never restarting', (tester) async {
    final controller = await list(tester);
    await wheel(tester, 100);
    final seen = <double>[];
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen.add(controller.offset);
    }
    expect(seen.first, inExclusiveRange(0, 100), reason: 'eases, not jumps');
    await wheel(tester, 100);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen.add(controller.offset);
    }
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThan(seen[i - 1]), reason: 'frame $i');
    }
    await tester.pumpAndSettle();
    expect(controller.offset, 200);
  });

  test('the glide covers the same ground at 60 and 120 Hz', () {
    const frame60 = Duration(microseconds: 16667), frame120 = Duration(microseconds: 8333);
    final once = WheelGlide.step(0, 100, frame60);
    final first = WheelGlide.step(0, 100, frame120);
    final twice = first + WheelGlide.step(first, 100, frame120);
    expect(twice, moreOrLessEquals(once, epsilon: 0.05));
  });

  testWidgets('an up/down wheel over a sideways row moves the row, and the page once the row is at its end', (
    tester,
  ) async {
    final row = SmoothScrollController();
    final page = ScrollController();
    addTearDown(row.dispose);
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          controller: page,
          children: [
            SizedBox(
              height: 48,
              child: SidewaysWheel(
                controller: row,
                child: SingleChildScrollView(
                  key: const Key('row'),
                  controller: row,
                  scrollDirection: Axis.horizontal,
                  child: const SizedBox(width: 1000, height: 48),
                ),
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    final at = tester.getCenter(find.byKey(const Key('row')));
    await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: const Offset(0, 100)));
    await tester.pumpAndSettle();
    expect(row.offset, 100);
    expect(page.offset, 0);

    // 1000 wide in an 800 wide screen: 200 to go, then the row is at its end and the page takes the wheel.
    for (var i = 0; i < 2; i++) {
      await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: const Offset(0, 100)));
      await tester.pumpAndSettle();
    }
    expect(row.offset, 200);
    expect(page.offset, greaterThan(0));
  });
}
