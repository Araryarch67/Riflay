import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/chords.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/ui/pages/chord_sheet_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _track = Track(id: 'song-1', uri: Uri.parse('file:///music/song.flac'), title: 'Song', artist: 'Artist');

const _lyrics = Lyrics(
  lines: [LyricLine(Duration.zero, 'hello world'), LyricLine(Duration(seconds: 4), 'second line')],
  source: 'test',
);

const _sheet = ChordSheet([
  [(0, 'C'), (6, 'G')],
  [(0, 'Am')],
], guessed: true);

Iterable<String> _chips(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byWidgetPredicate((w) => '${w.key}'.contains("'chord-") && !'${w.key}'.contains('edit-mode')),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data!);

Future<void> _editMode(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('chord-edit-mode')));
  await tester.pump();
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(home: ChordSheetPage(track: _track, lyrics: _lyrics, sheet: _sheet)),
  );
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => Directory.systemTemp.path,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Chords.transpose.value = 0;
    Chords.easy.value = false;
  });

  group('ChordEdits', () {
    test('apply swaps edited chords and keeps the rest', () {
      final out = ChordEdits.apply(_sheet, {ChordEdits.slot(0, 1): ('G', 'G/B')});
      expect(out.lines, [
        [(0, 'C'), (6, 'G/B')],
        [(0, 'Am')],
      ]);
      expect(out.guessed, isTrue);
    });

    test('apply drops an edit when the sheet changed under it', () {
      final out = ChordEdits.apply(_sheet, {ChordEdits.slot(1, 0): ('Em', 'E7')});
      expect(out.lines[1], [(0, 'Am')]);
    });

    test('edits are saved per song and an empty set clears them', () async {
      final other = Track(id: 'song-2', uri: Uri.parse('file:///music/b.flac'), title: 'B', artist: 'A');
      await ChordEdits.write(_track, {'0:0': ('C', 'Cmaj7')});
      expect(await ChordEdits.read(_track), {'0:0': ('C', 'Cmaj7')});
      expect(await ChordEdits.read(other), isEmpty);
      await ChordEdits.write(_track, {});
      expect(await ChordEdits.read(_track), isEmpty);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });

    test('pattern takes root, quality and bass', () {
      final m = ChordEdits.pattern.firstMatch('F#m7/C#')!;
      expect([m[1], m[2], m[3]], ['F#', 'm7', 'C#']);
      expect(ChordEdits.pattern.hasMatch('H7'), isFalse);
      expect(ChordEdits.pattern.hasMatch('Am 7'), isFalse);
    });
  });

  testWidgets('outside edit mode a tap or hold on a chord opens no editor; right-click does', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey('chord-0-0')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.longPress(find.byKey(const ValueKey('chord-0-0')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chord-0-0')), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('edit mode shows a hint; a tap on a lyric does nothing; leaving the page turns it off', (tester) async {
    await _open(tester);
    expect(find.text('Edit mode: tap a chord to change it'), findsNothing);
    await _editMode(tester);
    expect(find.text('Edit mode: tap a chord to change it'), findsOneWidget);
    await tester.tap(find.text('hello world'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_chips(tester), ['C', 'G', 'Am']);

    await tester.pumpWidget(const SizedBox());
    await _open(tester);
    expect(find.text('Edit mode: tap a chord to change it'), findsNothing);
  });

  testWidgets('tapping a chord edits it, keeps it per song, and transpose applies on top', (tester) async {
    await _open(tester);
    expect(_chips(tester), ['C', 'G', 'Am']);
    await _editMode(tester);
    expect(tester.getSize(find.byKey(const ValueKey('chord-0-1'))).height, greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(const ValueKey('chord-0-1')));
    await tester.pumpAndSettle();
    for (final label in ['Gm7', '/B']) {
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, label));
      await tester.tap(find.widgetWithText(ChoiceChip, label));
      await tester.pump();
    }
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Gm7/B');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(_chips(tester), ['C', 'Gm7/B', 'Am']);

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(await tester.runAsync(() => ChordEdits.read(_track)), {'0:1': ('G', 'Gm7/B')});

    Chords.transpose.value = 2;
    await tester.pump();
    expect(_chips(tester), ['D', 'Am7/C#', 'Bm']);

    // Reopened: the edit comes back.
    await tester.pumpWidget(const SizedBox());
    Chords.transpose.value = 0;
    await _open(tester);
    expect(_chips(tester), ['C', 'Gm7/B', 'Am']);
  });

  testWidgets('a typed chord in a transposed key is kept in the song key; Undo and Back to original', (tester) async {
    Chords.transpose.value = 2;
    await _open(tester);
    expect(_chips(tester), ['D', 'A', 'Bm']);
    await _editMode(tester);

    // Keyboard: focus the chord, Enter opens the editor, type, Enter saves.
    final chip = find.byKey(const ValueKey('chord-1-0'));
    Focus.of(tester.element(find.descendant(of: chip, matching: find.byType(Text)))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'H');
    await tester.pump();
    expect(find.text('Type a chord like Am7 or G/B'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Bm7');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_chips(tester), ['D', 'A', 'Bm7']);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(await tester.runAsync(() => ChordEdits.read(_track)), {'1:0': ('Am', 'Am7')});

    // Undo from the toast.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_chips(tester), ['D', 'A', 'Bm']);

    // Change again, then go back to the original from the editor.
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'B7');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(_chips(tester), ['D', 'A', 'B7']);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to Bm'));
    await tester.pumpAndSettle();
    expect(_chips(tester), ['D', 'A', 'Bm']);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(await tester.runAsync(() => ChordEdits.read(_track)), isEmpty);
  });
}
