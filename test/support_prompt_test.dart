import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/ui/widgets/support_prompt.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets("one tap on Don't show again retires the prompt for good", (tester) async {
    final longAgo = DateTime(2026, 1, 1).millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({'support.firstSeenMs.v1': longAgo, 'support.launches.v1': 20});
    expect(await SupportPrompt.shouldShowNow(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => SupportPrompt.show(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(tr.supportPromptTitle), findsOneWidget);
    await tester.tap(find.text(tr.supportPromptNever));
    await tester.pumpAndSettle();

    expect(find.text(tr.supportPromptTitle), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('support.done.v1'), isTrue);
    expect(await SupportPrompt.shouldShowNow(now: DateTime(2036)), isFalse);
    expect(tester.takeException(), isNull);
  });
}
