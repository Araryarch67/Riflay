import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/widgets/ui_zoom.dart';

void main() {
  testWidgets('zoom lays out small, draws big, taps land', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    Size? seen;
    double? dpr;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => UiZoom(enabled: true, child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.sizeOf(context);
            dpr = MediaQuery.devicePixelRatioOf(context);
            return Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: SizedBox(
                  width: 100,
                  height: 50,
                  child: ElevatedButton(onPressed: () => taps++, child: const Text('x')),
                ),
              ),
            );
          },
        ),
      ),
    );
    expect(seen!.width, closeTo(1440, 0.5));
    expect(dpr, closeTo(1920 / 1440, 0.01));
    final r = tester.getRect(find.byType(ElevatedButton));
    expect(r.right, closeTo(1920, 1));
    expect(r.width, closeTo(133.3, 1));
    await tester.tapAt(r.center);
    expect(taps, 1);
    // Off → untouched.
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => UiZoom(enabled: false, child: child!),
        home: Builder(
          builder: (context) {
            seen = MediaQuery.sizeOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen!.width, 1920);
  });
}
