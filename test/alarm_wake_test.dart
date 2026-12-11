import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/pages/alarm_wake_page.dart';

void main() {
  testWidgets('a short slide springs back; only one to the end stops the alarm', (tester) async {
    var stopped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 300, child: SlideToStop(label: 'Slide to stop', onDone: () => stopped++)),
          ),
        ),
      ),
    );
    final thumb = find.byKey(const ValueKey('alarm-slide'));
    await tester.drag(thumb, const Offset(100, 0));
    await tester.pump();
    expect(stopped, 0);
    expect(tester.getTopLeft(thumb).dx, tester.getTopLeft(find.byType(SlideToStop)).dx, reason: 'back at the start');

    await tester.drag(thumb, const Offset(300, 0));
    await tester.pump();
    expect(stopped, 1);
  });
}
