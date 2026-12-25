import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/grain_overlay.dart';

void main() {
  test('the grain around covers fills everything else once, whatever way they overlap', () {
    const area = Rect.fromLTWH(0, 0, 40, 30);
    for (final holes in <List<Rect>>[
      const [],
      const [Rect.fromLTWH(5, 5, 10, 10)],
      const [Rect.fromLTWH(5, 5, 10, 10), Rect.fromLTWH(20, 5, 10, 10), Rect.fromLTWH(12, 8, 12, 20)],
      const [Rect.fromLTWH(-5, -5, 20, 10), Rect.fromLTWH(35, 25, 20, 20), Rect.fromLTWH(100, 0, 5, 5)],
      const [Rect.fromLTWH(0, 0, 40, 30)],
    ]) {
      final around = grainAround(area, holes);
      for (var x = 0.5; x < area.width; x++) {
        for (var y = 0.5; y < area.height; y++) {
          final at = Offset(x, y);
          final covered = holes.any((h) => h.contains(at));
          expect(around.where((r) => r.contains(at)).length, covered ? 0 : 1, reason: '$at in $holes');
        }
      }
    }
  });

  testWidgets('a cover is left out of the grain where it is on screen, and only while it is there', (tester) async {
    void moved() {}
    GrainFree.moved.addListener(moved);
    addTearDown(() => GrainFree.moved.removeListener(moved));
    Widget at(double left) => Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          Positioned(
            left: left,
            top: 20,
            width: 50,
            height: 50,
            child: const GrainFree(child: SizedBox.expand()),
          ),
        ],
      ),
    );
    await tester.pumpWidget(at(10));
    await tester.pump();
    expect(GrainFree.holes, [const Rect.fromLTWH(10, 20, 50, 50)]);
    await tester.pumpWidget(at(100));
    await tester.pump();
    expect(GrainFree.holes, [const Rect.fromLTWH(100, 20, 50, 50)], reason: 'follows the cover');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(GrainFree.holes, isEmpty);
  });

  testWidgets('a hidden or scrolled-off cover leaves no hole, a half-visible one only its visible part', (
    tester,
  ) async {
    void moved() {}
    GrainFree.moved.addListener(moved);
    addTearDown(() => GrainFree.moved.removeListener(moved));
    const cover = GrainFree(child: SizedBox(width: 50, height: 50));
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IndexedStack(index: 0, children: [SizedBox(width: 50, height: 50), cover]),
              TickerMode(enabled: false, child: cover),
              SizedBox(
                width: 100,
                height: 30,
                child: SingleChildScrollView(child: Column(children: [cover, SizedBox(height: 100), cover])),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(GrainFree.holes, [const Rect.fromLTWH(25, 100, 50, 30)]);
  });

  testWidgets('a cover under a curved clip leaves a hole cut to that curve, so the page below it keeps its grain', (
    tester,
  ) async {
    void moved() {}
    GrainFree.moved.addListener(moved);
    addTearDown(() => GrainFree.moved.removeListener(moved));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Positioned(
              left: 10,
              top: 20,
              width: 100,
              height: 100,
              child: ClipPath(
                clipper: _TopLeftHalf(),
                child: const GrainFree(child: SizedBox.expand()),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(GrainFree.holes, [const Rect.fromLTWH(10, 20, 100, 100)]);
    final shape = GrainFree.holeShapes.single!;
    expect(shape.contains(const Offset(20, 30)), isTrue, reason: 'above the curve: the cover');
    expect(shape.contains(const Offset(100, 110)), isFalse, reason: 'below the curve: the page, with grain');
  });

  testWidgets('a grained colour brings its own grain: the window\'s leaves it out', (tester) async {
    void moved() {}
    GrainFree.moved.addListener(moved);
    addTearDown(() => GrainFree.moved.removeListener(moved));
    addTearDown(() => GrainOverlay.look.value = null);
    await tester.pumpWidget(const GrainedColor(color: Color(0xFF203040)));
    await tester.pump();
    expect(GrainFree.holes, isEmpty, reason: 'no grain: a plain colour');

    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawPaint(Paint());
    final tile = recorder.endRecording().toImageSync(4, 4);
    addTearDown(tile.dispose);
    GrainOverlay.look.value = (tile: tile, strength: 0.03, tint: const Color(0xFFFFFFFF));
    await tester.pump();
    await tester.pump();
    expect(GrainFree.holes, [Offset.zero & const Size(800, 600)]);
    expect(tester.takeException(), isNull);
  });
}

/// The triangle above the diagonal from bottom-left to top-right.
class _TopLeftHalf extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_TopLeftHalf oldClipper) => false;
}
