import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/ui/pages/lyrics_page.dart';
import 'package:riflay/ui/theme.dart';

/// 6 lines, 5 s apart.
Lyrics _lines() => Lyrics(
  source: 'Test',
  lines: [for (var i = 0; i < 6; i++) LyricLine(Duration(seconds: i * 5), 'Line $i')],
);

Lyrics _words() => Lyrics(
  source: 'Test',
  lines: [
    LyricLine(
      Duration.zero,
      'Hello big world',
      end: const Duration(seconds: 3),
      words: const [
        LyricWord(Duration.zero, Duration(seconds: 1), 'Hello '),
        LyricWord(Duration(seconds: 1), Duration(seconds: 2), 'big '),
        LyricWord(Duration(seconds: 2), Duration(seconds: 3), 'world'),
      ],
    ),
    const LyricLine(Duration(seconds: 5), 'Next line'),
  ],
);

void main() {
  late StreamController<Duration> ticks;
  var now = Duration.zero;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ticks = StreamController<Duration>.broadcast();
    now = Duration.zero;
    LayoutPrefs.instance
      ..kineticLyrics = true
      ..motion = Motion.full
      ..estimateWordSync = true;
  });
  tearDown(() {
    ticks.close();
    LayoutPrefs.instance
      ..kineticLyrics = false
      ..motion = Motion.full;
  });

  Future<void> pump(WidgetTester tester, Lyrics lyrics, {Duration start = Duration.zero}) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    now = start;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncedLyricsView(
            lyrics: lyrics,
            ticks: ticks.stream,
            smoothTicks: ticks.stream,
            position: () => now,
            onSeek: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Color? wordColor(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;
  double wordScale(WidgetTester tester, String text) {
    final t = find.ancestor(of: find.text(text), matching: find.byType(Transform));
    return t.evaluate().isEmpty ? 1 : tester.widget<Transform>(t.first).transform.getMaxScaleOnAxis();
  }

  int blurred() => find.byType(ImageFiltered).evaluate().length;

  // ImageFilter keeps its sigma private; its description carries it.
  double sigma(WidgetTester tester, String line) {
    final f = tester.widget<ImageFiltered>(find.ancestor(of: find.text(line), matching: find.byType(ImageFiltered)));
    return double.parse(RegExp(r'\d+(?:\.\d+)?').firstMatch(f.imageFilter.toString())!.group(0)!);
  }

  testWidgets('word-timed lyrics light up word by word, the sung word bigger', (tester) async {
    await pump(tester, _words(), start: const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('kinetic-words')), findsOneWidget);
    expect(wordColor(tester, 'Hello '), AppColors.textPrimary);
    expect(wordColor(tester, 'world'), isNot(AppColors.textPrimary));
    // Measured against a word not sung yet: the whole current line is scaled up a little too.
    expect(wordScale(tester, 'big '), greaterThan(wordScale(tester, 'world')));
    // The next line waits faint and blurred.
    expect(find.ancestor(of: find.text('Next line'), matching: find.byType(ImageFiltered)), findsOneWidget);
  });

  testWidgets('line-timed lyrics get the line transitions only: no word fill, even estimated', (tester) async {
    await pump(tester, _lines(), start: const Duration(seconds: 6));
    expect(find.byType(KaraokeLine), findsNothing);
    // Every line but the sung one blurs, deeper the further it is.
    expect(find.ancestor(of: find.text('Line 1'), matching: find.byType(ImageFiltered)), findsNothing);
    expect(blurred(), 5);
    expect(sigma(tester, 'Line 4'), greaterThan(sigma(tester, 'Line 2')));

    now = const Duration(seconds: 11);
    ticks.add(now);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-change: the line leaving blurs as it fades out upward, while the new one sharpens.
    final leaving = tester.widget<Opacity>(
      find.ancestor(of: find.text('Line 1'), matching: find.byType(Opacity)).first,
    );
    expect(leaving.opacity, inExclusiveRange(0.55, 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.ancestor(of: find.text('Line 2'), matching: find.byType(ImageFiltered)), findsNothing);
    expect(blurred(), 5);

    // Scrolled by hand: the blur steps aside so every line reads.
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -40));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(blurred(), 0);
  });

  testWidgets('a seek pulls focus: the lines blur, then sharpen back, the sung one first', (tester) async {
    await pump(tester, _lines(), start: const Duration(seconds: 6));
    expect(find.ancestor(of: find.text('Line 1'), matching: find.byType(ImageFiltered)), findsNothing);

    now = const Duration(seconds: 21); // Line 4, three lines on
    ticks.add(now);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.ancestor(of: find.text('Line 4'), matching: find.byType(ImageFiltered)), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.ancestor(of: find.text('Line 4'), matching: find.byType(ImageFiltered)), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(blurred(), 5);
  });

  testWidgets('reduced motion fades only: no blur, no growth', (tester) async {
    LayoutPrefs.instance.motion = Motion.reduced;
    await pump(tester, _words(), start: const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('kinetic-words')), findsOneWidget);
    expect(wordColor(tester, 'Hello '), AppColors.textPrimary);
    expect(wordScale(tester, 'big '), wordScale(tester, 'world'));
    expect(blurred(), 0);
    final next = tester.widget<Opacity>(
      find.ancestor(of: find.text('Next line'), matching: find.byType(Opacity)).first,
    );
    expect(next.opacity, lessThan(1));
  });

  testWidgets('off, the lyrics look as before', (tester) async {
    LayoutPrefs.instance.kineticLyrics = false;
    await pump(tester, _words(), start: const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('kinetic-words')), findsNothing);
    expect(find.byType(KaraokeLine), findsOneWidget);
    expect(blurred(), 0);
  });

  group('the page menu', () {
    late Directory dir;
    final track = Track(
      id: 'file:///nowhere/kinetic.webm',
      uri: Uri.parse('file:///nowhere/kinetic.webm'),
      title: 'Song',
      artist: 'Artist',
    );

    setUp(() {
      dir = Directory.systemTemp.createTempSync('riflay-lyrics-kinetic');
      UserLyrics.dirOverride = dir;
      LyricsService.sourceTimeout = const Duration(milliseconds: 1);
      LayoutPrefs.instance.kineticLyrics = false;
    });
    tearDown(() {
      UserLyrics.dirOverride = null;
      dir.deleteSync(recursive: true);
    });

    Future<void> openMenu(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(children: [LyricsExtrasButtons(track: track)]),
          ),
        ),
      );
      for (var i = 0; i < 20 && find.byTooltip('More').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    testWidgets('untimed lyrics get Kinetic motion greyed out, with the reason', (tester) async {
      await tester.runAsync(() => UserLyrics.save(track, 'one\ntwo'));
      await openMenu(tester);
      expect(find.text('Needs timed lyrics'), findsOneWidget);
      final item = tester.widget<CheckedPopupMenuItem<String>>(find.byType(CheckedPopupMenuItem<String>));
      expect(item.enabled, isFalse);
    });

    testWidgets('timed lyrics can switch Kinetic motion on', (tester) async {
      await tester.runAsync(() => UserLyrics.save(track, '[00:01.00]one\n[00:02.00]two'));
      await openMenu(tester);
      expect(find.text('Needs timed lyrics'), findsNothing);
      await tester.tap(find.byType(CheckedPopupMenuItem<String>));
      await tester.pumpAndSettle();
      expect(LayoutPrefs.instance.kineticLyrics, isTrue);
    });
  });
}
