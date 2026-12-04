import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/card_3d.dart';

Widget _host({bool disableAnimations = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: const Scaffold(
      body: Center(
        child: TiltCard(edge: Colors.black, child: SizedBox(width: 200, height: 260)),
      ),
    ),
  ),
);

Matrix4 _face(WidgetTester tester) => tester.widget<Slab3D>(find.byType(Slab3D)).transform;
double? _band(WidgetTester tester) => tester.widget<CardGlare>(find.byType(CardGlare)).band;

Future<TestGesture> _hoverRightEdge(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  final box = tester.getRect(find.byType(TiltCard));
  await mouse.moveTo(box.centerLeft + const Offset(1, 0));
  await tester.pump();
  await mouse.moveTo(box.centerRight - const Offset(1, 0));
  await tester.pump(const Duration(milliseconds: 300));
  return mouse;
}

void main() {
  final rest = Matrix4.identity()
    ..setEntry(3, 2, 0.0015)
    ..rotateX(0.05)
    ..rotateY(-0.08);

  testWidgets('reduced motion: a still lean, no following the pointer and no streak of light', (tester) async {
    await tester.pumpWidget(_host(disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 100));
    final mouse = await _hoverRightEdge(tester);

    expect(_face(tester), rest);
    expect(_band(tester), isNull);
    expect(tester.hasRunningAnimations, isFalse);
    await mouse.removePointer();
  });

  testWidgets('leans to the pointer with a streak of light, then springs back', (tester) async {
    await tester.pumpWidget(_host());
    await tester.pump();
    final mouse = await _hoverRightEdge(tester);

    expect(_face(tester), isNot(rest));
    expect(_band(tester), isNotNull);

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(_band(tester), isNull);
    final settled = _face(tester);
    for (var i = 0; i < 16; i++) {
      expect(settled.storage[i], closeTo(rest.storage[i], 1e-3));
    }
    await mouse.removePointer();
  });
}
