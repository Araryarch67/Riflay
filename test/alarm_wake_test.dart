import 'dart:math' as math;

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
            child: SizedBox(
              width: 300,
              child: SlideToStop(label: 'Slide to stop', onDone: () => stopped++),
            ),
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

  testWidgets('the challenge closes only after two right sums; a wrong answer asks another', (tester) async {
    bool? solved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => solved = await showDialog<bool>(
              context: context,
              builder: (_) => AlarmSums(random: math.Random(1)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    Future<void> answer(String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(find.byKey(ValueKey('sum-$d')));
      }
      await tester.tap(find.byKey(const ValueKey('sum-✓')));
      await tester.pumpAndSettle();
    }

    int shown() {
      final line = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((s) => s.contains(' + '));
      final m = RegExp(r'(\d+) \+ (\d+)').firstMatch(line)!;
      return int.parse(m[1]!) + int.parse(m[2]!);
    }

    await answer('0');
    expect(solved, isNull, reason: 'wrong: still open');
    await answer('${shown()}');
    expect(solved, isNull, reason: 'one of two');
    await answer('${shown()}');
    expect(solved, isTrue);
  });
}
