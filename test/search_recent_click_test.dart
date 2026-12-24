import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/ui/pages/search/search_box.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('desktop mouse click on recent search submits it immediately', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      SharedPreferences.setMockInitialValues({
        'search.recent.v1': ['One More Time'],
      });
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      final submitted = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SearchBox(
              controller: controller,
              focusNode: focus,
              onBar: true,
              onChanged: (_) {},
              onSubmitted: submitted.add,
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(find.text('One More Time'), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.down(tester.getCenter(find.text('One More Time')));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect(submitted, ['One More Time']);
      expect(controller.text, 'One More Time');
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a suggestion under the field shows its button tooltip', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      SharedPreferences.setMockInitialValues({
        'search.recent.v1': ['One More Time'],
      });
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(120, 40, 200, 0),
              child: Align(
                alignment: Alignment.topLeft,
                child: SearchBox(
                  controller: controller,
                  focusNode: focus,
                  onBar: true,
                  onChanged: (_) {},
                  onSubmitted: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byType(TextField));
      final list = tester.getRect(find.byType(ListView));
      expect(list.left, field.left);
      expect(list.width, field.width);
      expect(list.top, greaterThanOrEqualTo(field.bottom));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(find.byTooltip('Remove')));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Remove'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
