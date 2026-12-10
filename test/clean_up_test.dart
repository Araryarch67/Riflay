import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/clean_up.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/ui/pages/storage_settings.dart';

void main() {
  test('kept signed in, sign-ins stay and everything else goes', () {
    for (final key in CleanUp.signInPrefs) {
      expect(CleanUp.keepsPref(key, keepSignIns: true), isTrue, reason: key);
    }
    for (final key in [
      'streakReminder.enabled',
      'wrap.scheduled',
      'updates.remindOnStartup.v1',
      'blends.saved.v1',
      'playlists.v1',
      'discord.enabled',
      'musixmatch.pause',
      'youtube.visitor.v1',
    ]) {
      expect(CleanUp.keepsPref(key, keepSignIns: true), isFalse, reason: key);
    }
    for (final name in CleanUp.signInFiles) {
      expect(CleanUp.keepsFile(name, keepSignIns: true), isTrue, reason: name);
    }
    for (final name in ['library.json', 'lyrics-cache', 'my-lyrics', 'bin', 'audio-analysis.json', 'errors.log']) {
      expect(CleanUp.keepsFile(name, keepSignIns: true), isFalse, reason: name);
    }
  });

  test('signing out too, no sign-in stays', () {
    for (final key in CleanUp.signInPrefs) {
      expect(CleanUp.keepsPref(key, keepSignIns: false), isFalse, reason: key);
    }
    for (final name in CleanUp.signInFiles) {
      expect(CleanUp.keepsFile(name, keepSignIns: false), isFalse, reason: name);
    }
  });

  test('the preferences file and the old-app marker are never deleted', () {
    for (final keep in [true, false]) {
      expect(CleanUp.keepsFile('shared_preferences.json', keepSignIns: keep), isTrue);
      expect(CleanUp.keepsFile('.from-old-name', keepSignIns: keep), isTrue);
    }
  });

  testWidgets('Clean up stays off until the word is typed, and pops with the sign-out choice', (tester) async {
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            host = context;
            return const Scaffold();
          },
        ),
      ),
    );
    final popped = showDialog<bool>(context: host, builder: (_) => const CleanUpDialog());
    await tester.pumpAndSettle();
    bool enabled() =>
        tester
            .widget<ButtonStyleButton>(
              find.ancestor(of: find.text(tr.cleanUpAction), matching: find.bySubtype<ButtonStyleButton>()),
            )
            .onPressed !=
        null;

    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), 'nope');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), ' ${tr.cleanUpConfirmWord.toLowerCase()} ');
    await tester.pump();
    expect(enabled(), isTrue);

    await tester.tap(find.text(tr.cleanUpAction));
    await tester.pumpAndSettle();
    expect(await popped, isFalse, reason: 'kept signed in by default');
  });
}
