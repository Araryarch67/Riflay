import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/appearance.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/player_presets.dart';
import 'package:riflay/services/ui_beat.dart';
import 'package:riflay/ui/player/arc_wave_player.dart';
import 'package:riflay/ui/player/kinetic_lyrics_mode.dart';
import 'package:riflay/ui/player/now_playing_page.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/widgets/signal_path.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flutter_test_config.dart' show resetToClassic;

final _track = Track(
  id: 'crescent-motion',
  uri: Uri.parse('file:///crescent.mp3'),
  title: 'Crescent',
  artist: 'Artist',
);

final _other = Track(id: 'crescent-other', uri: Uri.parse('file:///other.mp3'), title: 'Other song', artist: 'Someone');

class _Player extends PlayerController {
  final ticks = StreamController<Duration>.broadcast(sync: true);
  bool playing = false;
  int nexts = 0, previouses = 0;
  List<Track> q = [_track, _other];

  @override
  Track get currentTrack => _track;
  @override
  bool get hasNext => true;
  @override
  List<Track> get queue => q;
  @override
  Future<void> next() async => nexts++;
  @override
  Future<void> previous() async => previouses++;
  @override
  Future<void> previousTrack() async => previouses++;
  int toggles = 0;
  @override
  Future<void> togglePlay() async => toggles++;
  @override
  bool get canPlay => true;
  @override
  bool get isPlaying => playing;
  @override
  bool get showsPlaying => playing;
  @override
  Duration? get duration => const Duration(minutes: 3);
  @override
  Stream<Duration> lyricsPosition() => ticks.stream;
}

Widget _tree(_Player c, Widget page) => PlayerScope(
  controller: c,
  child: MaterialApp(
    home: ShellScope(
      compact: true,
      width: 412,
      open: (_, {location}) {},
      openCollection: (_) {},
      openQueue: () {},
      openNowPlaying: () {},
      openLyrics: () {},
      openDownloads: () {},
      importFromYoutube: ({url}) {},
      addFiles: () {},
      addFolder: null,
      child: page,
    ),
  ),
);

Future<_Player> _show(WidgetTester tester, Widget page) async {
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'discord.enabled': false});
  final c = _Player();
  await tester.runAsync(c.load);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_tree(c, page));
  await tester.pump(const Duration(milliseconds: 100));
  return c;
}

Future<void> _close(WidgetTester tester, _Player c) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() async {
    await c.ticks.close();
    c.dispose();
  });
}

const _lyrics = Lyrics(
  source: 'test',
  lines: [
    LyricLine(Duration.zero, 'first line'),
    LyricLine(Duration(seconds: 2), 'second line'),
    LyricLine(Duration(seconds: 4), 'third line'),
  ],
);

final _stage = Scaffold(
  backgroundColor: Colors.black,
  body: SizedBox(
    width: 360,
    height: 300,
    child: KineticLyricsMode(track: _track, accent: Colors.pink, embedded: true, compact: true),
  ),
);

/// The opacity the nearest [Opacity] above [line] gives it.
double _opacityOf(WidgetTester tester, Finder line) =>
    tester.widget<Opacity>(find.ancestor(of: line, matching: find.byType(Opacity)).first).opacity;

bool _blurred(Finder line) => find.ancestor(of: line, matching: find.byType(ImageFiltered)).evaluate().isNotEmpty;

Finder _line(int i) => find.byKey(ValueKey('crescent-line-$i'));

Future<void> _at(WidgetTester tester, _Player c, int ms) async {
  c.ticks.add(Duration(milliseconds: ms));
  await tester.pump();
}

void main() {
  final p = LayoutPrefs.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await resetToClassic();
    await Appearance.instance.setNowPlaying(NowPlayingBackground.color);
    LyricsService.remember(_track, _lyrics);
  });
  tearDown(() async {
    await p.setMotion(Motion.full);
    await resetToClassic();
  });

  testWidgets('a line that ends blurs and fades out upward as the next rises in, blurred, then sharp', (tester) async {
    final c = await _show(tester, _stage);
    await tester.pump(const Duration(seconds: 1));
    expect(_line(0), findsOneWidget);
    expect(_blurred(_line(0)), isFalse);

    await _at(tester, c, 2100);
    await tester.pump(const Duration(milliseconds: 80));
    expect(_line(0), findsOneWidget, reason: 'still leaving');
    expect(_line(1), findsWidgets);
    expect(_blurred(_line(0)), isTrue);
    expect(_opacityOf(tester, _line(0)), inExclusiveRange(0, 1));
    final leaving = tester.getTopLeft(_line(0)).dy;
    final arriving = tester.getTopLeft(_line(1).first).dy;
    expect(arriving, greaterThan(leaving), reason: 'the new line comes up from below');

    await tester.pump(const Duration(milliseconds: 600));
    expect(_line(0), findsNothing);
    expect(_opacityOf(tester, _line(1).first), 1);
    expect(_blurred(_line(1).first), isFalse);
    await _close(tester, c);
  });

  testWidgets('the next line waits under the current one, faint and blurred, just before the switch', (tester) async {
    final c = await _show(tester, _stage);
    await tester.pump(const Duration(seconds: 1));
    expect(_line(1), findsNothing, reason: 'too early: not shown yet');
    await _at(tester, c, 1500);
    expect(_line(1), findsOneWidget);
    final o = _opacityOf(tester, _line(1));
    expect(o, greaterThan(0));
    expect(o, lessThanOrEqualTo(crescentPreviewOpacity));
    expect(_blurred(_line(1)), isTrue);
    expect(tester.getTopLeft(_line(1)).dy, greaterThan(tester.getTopLeft(_line(0)).dy));
    await _close(tester, c);
  });

  testWidgets('typing dots hold the stage until the first line, and come back for a line with no words', (
    tester,
  ) async {
    LyricsService.remember(
      _track,
      const Lyrics(
        source: 'test',
        lines: [
          LyricLine(Duration(seconds: 3), 'first line'),
          LyricLine(Duration(seconds: 5), ''),
          LyricLine(Duration(seconds: 8), 'after the solo'),
        ],
      ),
    );
    final c = await _show(tester, _stage);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('crescent-dots--1')), findsOneWidget);
    expect(_opacityOf(tester, find.byKey(const ValueKey('crescent-dots--1'))), 1);
    expect(_line(0), findsNothing, reason: 'too early for its preview');

    await _at(tester, c, 3100);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('crescent-dots--1')), findsNothing);
    expect(_line(0), findsOneWidget);

    await _at(tester, c, 5100);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('crescent-dots-1')), findsOneWidget);
    await _close(tester, c);
  });

  testWidgets('reduced motion crossfades lines without blur or rise', (tester) async {
    await p.setMotion(Motion.reduced);
    final c = await _show(tester, _stage);
    await tester.pump(const Duration(seconds: 1));
    await _at(tester, c, 2100);
    await tester.pump(const Duration(milliseconds: 80));
    expect(_line(0), findsOneWidget);
    expect(_blurred(_line(0)), isFalse);
    expect(_blurred(_line(1).first), isFalse);
    expect(tester.getTopLeft(_line(1).first).dy, tester.getTopLeft(_line(0)).dy);
    await _close(tester, c);
  });

  testWidgets('paused kinetic lyrics schedule zero continuous redraws', (tester) async {
    LyricsService.remember(
      _track,
      const Lyrics(
        source: 'test',
        lines: [
          LyricLine(
            Duration.zero,
            'hello world',
            end: Duration(seconds: 2),
            words: [
              LyricWord(Duration.zero, Duration(seconds: 1), 'hello '),
              LyricWord(Duration(seconds: 1), Duration(seconds: 2), 'world'),
            ],
          ),
        ],
      ),
    );
    final c = await _show(tester, _stage);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    expect(UiBeat.listeners, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await _close(tester, c);
  });

  Widget crescent(Track track) => Scaffold(
    body: ArcWavePlayer(track: track, accent: Colors.pink),
  );

  testWidgets('dragging left slides the next cover in over this one; the page itself stays', (tester) async {
    final c = await _show(tester, crescent(_track));
    await tester.pump(const Duration(seconds: 3));
    final pill = tester.getTopLeft(find.byKey(const ValueKey('crescent-quick-more')));
    final incomingCover = find.byKey(const ValueKey('crescent-cover-crescent-other'));
    final currentCover = find.byKey(const ValueKey('crescent-cover-crescent-motion'));
    final arc = find.byKey(const ValueKey('crescent-arc'));
    final blend = find.byKey(const ValueKey('crescent-blend-crescent-other'));
    expect(incomingCover, findsNothing);
    final coverRest = tester.getTopLeft(currentCover).dx;
    final arcRest = tester.getTopLeft(arc);

    final g = await tester.startGesture(const Offset(200, 650));
    await g.moveBy(const Offset(-40, 0));
    await g.moveBy(const Offset(-80, 0));
    await tester.pump();
    expect(incomingCover, findsOneWidget, reason: 'the next song cover slides in');
    final incoming = 412 - tester.getTopLeft(incomingCover).dx;
    final outgoing = coverRest - tester.getTopLeft(currentCover).dx;
    expect(incoming, closeTo(120, 2), reason: 'from the right edge at the finger speed');
    expect(outgoing, greaterThan(0), reason: 'this cover drifts the same way');
    expect(incoming, greaterThan(outgoing * 3), reason: 'parallax: the old cover barely moves');
    expect(tester.getTopLeft(arc), arcRest, reason: 'the page does not move, only the cover');
    expect(blend, findsOneWidget, reason: 'the colour under it blends toward the next song');
    final title = find.byKey(const ValueKey('crescent-incoming-title-crescent-other'));
    expect(tester.widget<Opacity>(title).opacity, inExclusiveRange(0, 1), reason: 'its title fades in');
    expect(
      find.descendant(of: title, matching: find.byType(ImageFiltered)),
      findsOneWidget,
      reason: 'blurred',
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('crescent-quick-more'))),
      pill,
      reason: 'the controls do not slide',
    );
    await g.moveBy(const Offset(-60, 0));
    await g.up();
    await tester.pumpAndSettle();
    expect(c.nexts, 1, reason: 'drag left: next');
    expect(
      tester.getTopLeft(incomingCover).dx,
      closeTo(0, 0.5),
      reason: 'its cover fills the frame, waiting for the player',
    );

    // The player switches: that page is the song's own now, without a jump.
    await tester.pumpWidget(_tree(c, crescent(_other)));
    await tester.pump();
    expect(blend, findsNothing);
    expect(
      find.byKey(const ValueKey('crescent-cover-crescent-other')),
      findsOneWidget,
      reason: 'now the song own cover',
    );
    expect(find.byType(ArcWavePlayer), findsOneWidget);
    await tester.pumpAndSettle();
    await _close(tester, c);
  });

  testWidgets('dragging right brings the previous song; a short slow drag springs back', (tester) async {
    final c = await _show(tester, crescent(_other));
    await tester.pump(const Duration(seconds: 3));
    final label = find.text('Other song').first;
    final rest = tester.getTopLeft(label).dx;
    await tester.timedDragFrom(const Offset(100, 650), const Offset(50, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(c.previouses + c.nexts, 0);
    expect(tester.getTopLeft(label).dx, closeTo(rest, 0.5), reason: 'sprang back');

    await tester.timedDragFrom(const Offset(100, 650), const Offset(220, 0), const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(c.previouses, 1, reason: 'drag right: previous');

    // Along the seek arc the drag scrubs instead.
    await tester.pumpWidget(_tree(c, crescent(_track)));
    await tester.pumpAndSettle();
    final arcY = tester.getSize(find.byType(ArcWavePlayer)).height * 0.525 + 22;
    await tester.timedDragFrom(Offset(10, arcY), const Offset(-150, 0), const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(c.nexts, 0, reason: 'the seek arc keeps its drag');
    await _close(tester, c);
  });

  testWidgets('a new song shows its title big, then it moves down into the label as the lyrics fade in', (
    tester,
  ) async {
    final c = await _show(tester, crescent(_track));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_tree(c, crescent(_other)));
    await tester.pump(const Duration(milliseconds: 100));
    final big = find.byKey(const ValueKey('crescent-big-title'));
    expect(big, findsOneWidget);
    expect(
      find.descendant(of: big, matching: find.byType(ImageFiltered)),
      findsWidgets,
      reason: 'blurred coming in',
    );
    double labelOpacity() => tester
        .widget<Opacity>(find.ancestor(of: find.byType(QualityBadge), matching: find.byType(Opacity)).first)
        .opacity;
    expect(labelOpacity(), 0, reason: 'the label waits for it');
    final bigTop = tester.getTopLeft(find.descendant(of: big, matching: find.text('Other song'))).dy;

    await tester.pump(const Duration(milliseconds: 1500));
    expect(big, findsOneWidget, reason: 'on its way down');
    expect(tester.getTopLeft(find.descendant(of: big, matching: find.text('Other song'))).dy, greaterThan(bigTop));

    await tester.pumpAndSettle();
    expect(big, findsNothing, reason: 'landed in the label');
    expect(
      find.ancestor(of: find.byType(QualityBadge), matching: find.byType(Opacity)),
      findsNothing,
      reason: 'fully shown',
    );
    expect(find.byKey(const ValueKey('crescent-arc')), findsOneWidget);
    expect(
      tester.widget<Opacity>(find.byKey(const ValueKey('crescent-arc'))).opacity,
      1,
      reason: 'the arc shows on a new song',
    );
    await _close(tester, c);
  });

  testWidgets('reduced motion: the big title only fades, without blur or moving', (tester) async {
    await p.setMotion(Motion.reduced);
    final c = await _show(tester, crescent(_track));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_tree(c, crescent(_other)));
    await tester.pump(const Duration(milliseconds: 100));
    final big = find.byKey(const ValueKey('crescent-big-title'));
    expect(find.descendant(of: big, matching: find.byType(ImageFiltered)), findsNothing);
    final y = tester.getTopLeft(find.descendant(of: big, matching: find.text('Other song'))).dy;
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      tester.getTopLeft(find.descendant(of: big, matching: find.text('Other song'))).dy,
      y,
      reason: 'no move',
    );
    await tester.pumpAndSettle();
    expect(big, findsNothing);
    await _close(tester, c);
  });

  test('the shadow under the cover is a deep shade of the page colour, not grey', () {
    for (final accent in const [Color(0xFF2A3A8C), Color(0xFFE0B020), Color(0xFFB0303A)]) {
      final shade = HSLColor.fromColor(crescentShade(accent));
      final page = HSLColor.fromColor(accent);
      expect(shade.hue, closeTo(page.hue, 2), reason: '$accent keeps its hue');
      expect(shade.saturation, greaterThan(0.2), reason: '$accent does not go grey');
      expect(shade.lightness, lessThan(page.lightness));
    }
  });

  testWidgets('the seek arc paints no background of its own, shown or hidden', (tester) async {
    await tester.runAsync(() => PlayerPreset.arcWave.apply(p));
    final c = await _show(tester, const NowPlayingPage());
    final arc = find.byKey(const ValueKey('crescent-arc'));
    for (final playing in [false, true]) {
      c.playing = playing;
      c.notifyListeners();
      await tester.pump(const Duration(seconds: 6));
      expect(find.descendant(of: arc, matching: find.byType(ColoredBox)), findsNothing);
      expect(find.descendant(of: arc, matching: find.byType(DecoratedBox)), findsNothing);
      expect(find.descendant(of: arc, matching: find.byType(Material)), findsNothing);
    }
    await _close(tester, c);
  });

  testWidgets('hidden, the seek arc and the top handle stay as a faint ghost, never gone', (tester) async {
    await tester.runAsync(() => PlayerPreset.arcWave.apply(p));
    final c = await _show(tester, const NowPlayingPage());
    double arc() => tester.widget<Opacity>(find.byKey(const ValueKey('crescent-arc'))).opacity;
    double handle() => tester.widget<AnimatedOpacity>(find.byKey(const ValueKey('crescent-handle'))).opacity;
    expect(find.byType(ArcWavePlayer), findsOneWidget);
    expect(arc(), 1, reason: 'paused: the full bar');
    expect(tester.widget<Transform>(find.byKey(const ValueKey('crescent-arc-tuck'))).transform.getTranslation().y, 0);
    expect(handle(), 1);

    c.playing = true;
    c.notifyListeners();
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(arc(), closeTo(arcGhost, 0.001), reason: 'faint, not invisible');
    expect(arc(), inInclusiveRange(0.15, 0.25));
    final tuck = tester.widget<Transform>(find.byKey(const ValueKey('crescent-arc-tuck')));
    expect(tuck.transform.getTranslation().y, closeTo(-arcTuck, 0.01), reason: 'slid up into the cover');
    expect(handle() * 0.72, closeTo(arcGhost, 0.01));
    final order = tester.allElements.map((e) => e.widget.key).toList();
    expect(
      order.indexOf(const ValueKey('crescent-arc')),
      greaterThan(order.indexOf(const ValueKey('crescent-cover-crescent-motion'))),
      reason: 'drawn over the cover, so tucked up onto it it stays in sight',
    );
    await tester.tap(find.byKey(const ValueKey('crescent-cover-crescent-motion')));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byKey(const ValueKey('crescent-cover-crescent-motion')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.toggles, 1, reason: 'a double tap on the cover still reaches it through the arc');
    expect(find.text('3:00'), findsOneWidget, reason: 'the times are still laid out, only faded');
    await _close(tester, c);
  });
}
