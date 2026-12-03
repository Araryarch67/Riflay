import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/brand_logo.dart';

void main() {
  test('SVG path data: absolute and relative commands, packed numbers, arcs and closing', () {
    final square = svgPath('M0 0h10v10H0z').getBounds();
    expect(square, const Rect.fromLTWH(0, 0, 10, 10));
    // "-.5.5" is two numbers; a relative move after a close starts from the subpath's start.
    final packed = svgPath('M1 1l-.5.5L4 4zm2 0l1 1').getBounds();
    expect(packed.left, 0.5);
    expect(packed.right, 4);
    final arc = svgPath('M0 5a5 5 0 0 1 10 0').getBounds();
    expect(arc.top, closeTo(0, 0.01), reason: 'a half circle over the top');
    expect(() => svgPath('M0 0 X1 1'), throwsFormatException);
  });

  /// The drawn outline's bounds (Path.getBounds counts Bézier control points, which may sit outside).
  Rect outline(Path path) {
    var r = Rect.zero;
    var first = true;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d <= m.length; d += m.length / 64) {
        final p = m.getTangentForOffset(d)!.position;
        r = first ? Rect.fromPoints(p, p) : r.expandToInclude(Rect.fromPoints(p, p));
        first = false;
      }
    }
    return r;
  }

  test('every logo reads and fills most of its own box, the right way up', () {
    for (final brand in Brand.values) {
      final b = outline(brand.path);
      final box = Offset.zero & Size.square(brand.viewBox);
      expect(box.inflate(brand.viewBox * 0.01).contains(b.topLeft), isTrue, reason: '${brand.name} $b');
      expect(box.inflate(brand.viewBox * 0.01).contains(b.bottomRight), isTrue, reason: '${brand.name} $b');
      expect(b.width, greaterThan(brand.viewBox * 0.8), reason: brand.name);
    }
  });

  testWidgets('the logos draw at icon size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Row(children: [for (final b in Brand.values) BrandLogo(b)]),
      ),
    );
    expect(find.byType(BrandLogo), findsNWidgets(Brand.values.length));
    expect(tester.getSize(find.byType(BrandLogo).first), const Size(24, 24));
    expect(tester.takeException(), isNull);
  });
}
