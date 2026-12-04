import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/grain_overlay.dart';

void main() {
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
}
