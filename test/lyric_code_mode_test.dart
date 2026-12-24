import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/services/lyrics_translation.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/pages/lyrics_page.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/player/expanded_modes.dart';
import 'package:riflay/ui/player/lyric_code_mode.dart';
import 'package:riflay/services/lyric_code.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends PlayerController {
  final ticks = StreamController<Duration>.broadcast(sync: true);
  bool playing = true;
  Track? song;
  @override
  Track? get currentTrack => song ?? super.currentTrack;
  Duration at = Duration.zero;
  @override
  bool get showsPlaying => playing;
  @override
  Duration get position => at;
  @override
  Stream<Duration> lyricsPosition() => ticks.stream;
}

Track _song(String id) => Track(id: id, uri: Uri.parse('file:///$id.mp3'), title: 'Code', artist: 'Artist');

const _google = '[[["x",null],[null,null,null,"tada oikakete"]],null,"ja"]';

const _long = 'I know the river runs along the sleeping city and nobody remembers where it goes';

/// The app's shell on a phone around [child].
Widget _phone(double width, Widget child) => ShellScope(
  compact: true,
  width: width,
  open: (_, {location}) {},
  openCollection: (_) {},
  openQueue: () {},
  openNowPlaying: () {},
  openLyrics: () {},
  openDownloads: () {},
  importFromYoutube: ({url}) {},
  addFiles: () {},
  addFolder: null,
  child: child,
);

Future<_Player> _show(
  WidgetTester tester,
  Lyrics lyrics, {
  Size size = const Size(900, 500),
  bool phone = false,
}) async {
  final track = _song('code-${lyrics.hashCode}');
  LyricsService.remember(track, lyrics);
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'discord.enabled': false});
  final c = _Player()..song = phone ? track : null;
  await tester.runAsync(c.load);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    PlayerScope(
      controller: c,
      child: MaterialApp(
        home: Scaffold(
          body: phone
              ? _phone(size.width, const LyricsPage(fullScreen: true))
              : LyricCodeMode(track: track, accent: Colors.pink),
        ),
      ),
    ),
  );
  await tester.pump();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      unawaited(c.ticks.close()); // the Lyrics view only pauses its listening, which this would wait for
      c.dispose();
    });
  });
  return c;
}

const _timed = Lyrics(
  source: 'test',
  lines: [
    LyricLine(
      Duration(seconds: 1),
      'I love you',
      words: [
        LyricWord(Duration(seconds: 1), Duration(milliseconds: 1400), 'I '),
        LyricWord(Duration(milliseconds: 1400), Duration(seconds: 2), 'love '),
        LyricWord(Duration(seconds: 2), Duration(seconds: 3), 'you'),
      ],
    ),
    LyricLine(Duration(seconds: 4), _long),
    LyricLine(Duration(seconds: 9), ''),
  ],
);

/// The characters of the lines' code that are fully bright, so typed.
String _bright(WidgetTester tester) {
  final out = StringBuffer();
  final lines = find.byWidgetPredicate((w) => '${w.key}'.contains('code-line-'));
  for (final text in tester.widgetList<RichText>(find.descendant(of: lines, matching: find.byType(RichText)))) {
    text.text.visitChildren((span) {
      final style = span.style;
      if (span is TextSpan &&
          style?.color?.a == 1 &&
          style?.backgroundColor == null &&
          !RegExp(r'^\d*$').hasMatch(span.text ?? '')) {
        out.write(span.text);
      }
      return true;
    });
  }
  return '$out';
}

void main() {
  testWidgets('types the line as it is sung, and a screen reader says the lyrics', (tester) async {
    final semantics = tester.ensureSemantics();
    final c = await _show(tester, _timed);
    expect(_bright(tester), '');
    c.ticks.add(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 50));
    final early = _bright(tester);
    expect('i.love(you)', startsWith(early));
    expect(find.textContaining('river', findRichText: true), findsNothing, reason: 'not sung yet');
    expect(early.length, inInclusiveRange(2, 5));
    // Half a word: the editor doesn't know it yet, and offers the whole.
    expect(find.textContaining("Cannot find name '", findRichText: true), findsOneWidget);
    expect(find.text('love'), findsOneWidget);
    expect(find.text('E:1'), findsOneWidget);
    c.ticks.add(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(_bright(tester), 'i.love(you)');
    expect(find.textContaining("Cannot find name '", findRichText: true), findsNothing);
    expect(find.text('E:0'), findsOneWidget);
    expect(find.textContaining('written'), findsOneWidget);
    expect(find.bySemanticsLabel('I love you'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'i\.love')), findsNothing);
    semantics.dispose();
  });

  testWidgets('a long line goes on indented rows, whole, at any width', (tester) async {
    for (final size in const [Size(900, 500), Size(320, 400), Size(260, 340)]) {
      final c = await _show(tester, _timed, size: size);
      // Paused, so the camera is still and shows the whole page.
      c
        ..playing = false
        ..at = const Duration(milliseconds: 8800)
        ..notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(_bright(tester).replaceAll(RegExp(r'\W'), ''), startsWith('iknowtheriver'), reason: '$size');
      final line = find.byKey(const ValueKey('code-line-1'));
      final rows = <int>{};
      for (final text in tester.renderObjectList<RenderBox>(
        find.descendant(of: line, matching: find.byType(RichText)),
      )) {
        rows.add(text.localToGlobal(Offset.zero).dy.round());
        expect(text.localToGlobal(Offset(text.size.width, 0)).dx, lessThanOrEqualTo(size.width + 0.1), reason: '$size');
      }
      if (size.width < 900) expect(rows.length, greaterThan(2), reason: '$size');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Japanese stays Japanese, with its pronunciation small under each word', (tester) async {
    const line = 'ただ追いかけて';
    await tester.runAsync(
      () => LyricsTranslation.of(const [line], client: MockClient((_) async => http.Response(_google, 200))),
    );
    final c = await _show(tester, const Lyrics(source: 'test', lines: [LyricLine(Duration(seconds: 1), line)]));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero)); // the pronunciation comes in
    await tester.pump();
    c
      ..playing = false
      ..at = const Duration(seconds: 9)
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(_bright(tester), 'ただ.追いかけて()');
    final word = find.text('ただ.追いかけて()', findRichText: true), said = find.text('tada', findRichText: true);
    expect(find.text('oikakete', findRichText: true), findsOneWidget);
    expect(tester.getTopLeft(said).dx, closeTo(tester.getTopLeft(word).dx, 1));
    expect(tester.getCenter(said).dy, greaterThan(tester.getCenter(word).dy + 10));
    expect(tester.getSize(said).height, lessThan(tester.getSize(word).height * 0.6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Insert mode while words are sung, Normal in an intro, a long break and humming', (tester) async {
    LyricLine line(int s, String text) => LyricLine(
      Duration(seconds: s),
      text,
      words: [LyricWord(Duration(seconds: s), Duration(seconds: s + 1), text)],
    );
    final c = await _show(
      tester,
      Lyrics(source: 'test', lines: [line(5, 'hello'), line(7, 'again'), line(14, 'Hmm'), line(20, 'back')]),
    );
    for (final (ms, mode) in [
      (1000, 'NORMAL'),
      (5500, 'INSERT'),
      (6500, 'INSERT'), // a short gap
      (7500, 'INSERT'),
      (9000, 'NORMAL'),
      (14500, 'NORMAL'),
      (20500, 'INSERT'),
      (25000, 'NORMAL'),
    ]) {
      c.ticks.add(Duration(milliseconds: ms));
      await tester.pump();
      expect(find.text(mode), findsOneWidget, reason: '$ms ms');
    }
  });

  for (final size in const [Size(390, 844), Size(320, 568), Size(844, 390)]) {
    testWidgets('on a phone of $size the Lyrics page turns it on and off in its menu, and it fits', (tester) async {
      addTearDown(() => LayoutPrefs.instance.lyricCode = false);
      final lyrics = Lyrics(source: 'test', lines: [..._timed.lines, const LyricLine(Duration(seconds: 10), _long)]);
      final c = await _show(tester, lyrics, size: size, phone: true);
      Future<void> pick(String tooltip) async {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.tap(find.byTooltip(tooltip).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Lyric code'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      expect(find.byType(LyricCodeMode), findsNothing);
      await pick('More');
      expect(find.byType(LyricCodeMode), findsOneWidget);
      for (var ms = 1000; ms < 16000; ms += 100) {
        c.at = Duration(milliseconds: ms);
        c.ticks.add(c.at);
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: '$ms ms');
      }
      for (final button in ['Close', 'More', 'Previous', 'Pause', 'Next']) {
        final at = tester.getRect(find.byTooltip(button).first);
        expect((Offset.zero & size).contains(at.center), isTrue, reason: button);
      }
      expect(tester.getRect(find.byTooltip('More').first).right, greaterThan(size.width - 12));
      await pick('More');
      expect(find.byType(LyricCodeMode), findsNothing);
    });
  }

  testWidgets('a paused song asks for no frames, and follows a seek', (tester) async {
    final c = await _show(tester, _timed);
    c
      ..playing = false
      ..at = const Duration(milliseconds: 3200)
      ..notifyListeners();
    await tester.pumpAndSettle();
    expect(_bright(tester), 'i.love(you)');
    c.notifyListeners();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the camera glides: over words, a long line, a new line and a pause no frame jolts', (tester) async {
    final c = await _show(tester, _timed);
    Matrix4 camera() => tester
        .widget<Transform>(find.ancestor(of: find.byType(ListView), matching: find.byType(Transform)).first)
        .transform;
    double scroll() => tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    // Where the middle of the page and a point beside it are on the screen, and how far it is scrolled.
    List<double> seen() {
      final m = camera();
      final a = MatrixUtils.transformPoint(m, Offset.zero), b = MatrixUtils.transformPoint(m, const Offset(300, 100));
      return [a.dx, a.dy, b.dx, b.dy, scroll()];
    }

    const frame = Duration(microseconds: 16667);
    var before = seen(), steps = List.filled(5, 0.0), worst = 0.0, went = 0.0, left = 900.0, right = 0.0;
    for (var i = 0; i < 660; i++) {
      final at = frame * i;
      if (i % 3 == 0 && i < 540) c.ticks.add(at);
      if (i == 540) {
        c
          ..playing = false
          ..at = at
          ..notifyListeners();
      }
      await tester.pump(frame);
      final now = seen();
      for (var k = 0; k < 5; k++) {
        final step = now[k] - before[k];
        worst = math.max(worst, (step - steps[k]).abs());
        went = math.max(went, now[k].abs());
        steps[k] = step;
      }
      before = now;
      final cursor = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == Colors.white,
      );
      if (i > 60 && cursor.evaluate().isNotEmpty) {
        final x = tester.getCenter(cursor.first).dx;
        left = math.min(left, x);
        right = math.max(right, x);
      }
    }
    expect(left, greaterThan(20), reason: 'the cursor stays in view');
    expect(right, lessThan(880), reason: 'the cursor stays in view');
    expect(went, greaterThan(100), reason: 'it does move');
    expect(worst, lessThan(2), reason: 'pixels a frame may speed up from one to the next');
    await tester.pumpAndSettle();
    expect(camera().isIdentity() || (camera().getTranslation().x).abs() < 0.01, isTrue);
  });

  test('the tab is named after the song', () {
    expect(codeFileName('In Another Life'), 'inAnotherLife.ts');
    expect(codeFileName("Don't (Remix) 2"), 'dontRemix2.ts');
    expect(codeFileName('夜に駆ける'), '夜に駆ける.ts');
    expect(codeFileName('???'), 'song.ts');
  });

  testWidgets('the volume follows the pointer all the way, the wheel turns it, and the button mutes', (tester) async {
    final semantics = tester.ensureSemantics();
    final c = await _show(tester, _timed);
    await tester.runAsync(() => c.setVolume(0.5));
    await tester.pump();
    final bar = find.bySemanticsLabel('Volume');
    String said() => tester.getSemantics(bar).value;
    expect(said(), '50%');
    final box = tester.getRect(bar);
    final drag = await tester.startGesture(box.center, kind: PointerDeviceKind.mouse);
    final seen = <String>{};
    for (var i = 0; i < 20; i++) {
      await drag.moveBy(const Offset(2, 0));
      await tester.pump();
      seen.add(said());
    }
    expect(seen.length, greaterThan(15), reason: 'moves with each step, not a tenth at a time');
    expect(c.volume, closeTo(0.5 + 40 / (box.width - 10), 0.02));
    await drag.moveTo(box.centerRight + const Offset(60, 0));
    await drag.up();
    await tester.pump();
    expect(c.volume, 1);
    await tester.tapAt(box.center);
    await tester.pump();
    expect(c.volume, closeTo(0.5, 0.01));
    await tester.sendEventToBinding(PointerScrollEvent(position: box.center, scrollDelta: const Offset(0, -50)));
    await tester.pump();
    expect(c.volume, closeTo(0.55, 0.001));
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(said(), '0%');
    await tester.tap(find.byTooltip('Unmute'));
    await tester.pump(const Duration(seconds: 1));
    expect(c.volume, closeTo(0.55, 0.001));
    semantics.dispose();
  });

  testWidgets('lyrics without times show as the Lyrics view does', (tester) async {
    await _show(tester, const Lyrics(source: 'test', plain: 'just words'));
    expect(find.byType(LyricsView), findsOneWidget);
  });

  test('every colour reads on the page, for bright, dark and grey covers', () {
    for (final cover in const [
      Colors.white,
      Colors.black,
      Colors.yellow,
      Color(0xFF1A0033),
      Colors.grey,
      Colors.blue,
    ]) {
      final colors = CodeColors.of(cover);
      for (final kind in CodeKind.values) {
        final contrast = (colors[kind].computeLuminance() + 0.05) / (colors.background.computeLuminance() + 0.05);
        expect(contrast, greaterThanOrEqualTo(4.5), reason: '$cover $kind');
      }
    }
  });

  test('Lyrics only is for computers, Lyric code for tablets too', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(ExpandedMode.offered, ExpandedMode.values);
    for (final phone in [TargetPlatform.android, TargetPlatform.iOS]) {
      debugDefaultTargetPlatformOverride = phone;
      expect(ExpandedMode.offered, isNot(contains(ExpandedMode.stage)));
      expect(ExpandedMode.offered, contains(ExpandedMode.code));
      expect(ExpandedMode.offered, contains(ExpandedMode.queue));
    }
  });

  test('the first ten modes have a number key each, this one only the menu', () {
    final digits = [for (final m in ExpandedMode.values) ?m.digit];
    expect(digits.toSet(), hasLength(digits.length));
    expect(ExpandedMode.code.digit, isNull);
  });
}
