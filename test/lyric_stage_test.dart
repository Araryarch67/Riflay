import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/chords.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/services/lyrics_translation.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/pages/lyrics_page.dart';
import 'package:riflay/ui/player/lyric_stage.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track _song(String id) => Track(id: id, uri: Uri.parse('file:///$id.mp3'), title: 'Stage', artist: 'Artist');

class _Player extends PlayerController {
  final ticks = StreamController<Duration>.broadcast(sync: true);
  @override
  Stream<Duration> lyricsPosition() => ticks.stream;
}

Future<_Player> _show(WidgetTester tester, Track track) async {
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'discord.enabled': false});
  final c = _Player();
  await tester.runAsync(c.load);
  await tester.pumpWidget(
    PlayerScope(
      controller: c,
      child: MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: LyricStage(track: track),
        ),
      ),
    ),
  );
  await tester.pump();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await c.ticks.close();
      c.dispose();
    });
  });
  return c;
}

void main() {
  testWidgets('its button puts the chords over the words they come in on, and takes them away', (tester) async {
    final dir = Directory.systemTemp.createTempSync('riflay-stage-');
    addTearDown(() => dir.deleteSync(recursive: true));
    addTearDown(() => Chords.show.value = false);
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null));
    File('${dir.path}/song.cho').writeAsStringSync('[Am]Hold the [G]river');
    final track = Track(id: 'stage-chords', uri: Uri.file('${dir.path}/song.mp3'), title: 'Stage', artist: 'Artist');
    const line = LyricLine(
      Duration(seconds: 1),
      'Hold the river',
      words: [
        LyricWord(Duration(seconds: 1), Duration(milliseconds: 1400), 'Hold '),
        LyricWord(Duration(milliseconds: 1400), Duration(seconds: 2), 'the '),
        LyricWord(Duration(seconds: 2), Duration(seconds: 3), 'river'),
      ],
    );
    LyricsService.remember(track, const Lyrics(source: 'test', lines: [line]));
    final c = await _show(tester, track);
    final stage = tester.state(find.byType(LyricStage)) as SungLyrics;
    expect(stage.chordsOver(0, stage.words[0]), isEmpty);
    await tester.tap(find.byType(LyricsToggleButton));
    for (var i = 0; i < 20 && stage.chordsOver(0, stage.words[0]).isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(stage.chordsOver(0, stage.words[0]), ['Am', '', 'G']);
    c.ticks.add(const Duration(milliseconds: 2700));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(LyricsToggleButton));
    await tester.pump();
    expect(stage.chordsOver(0, stage.words[0]), isEmpty);
  });

  test('the camera glides through its cues without a jolt, and ends on the last', () {
    StageCue cue(int at, double x, double y, double zoom) => (atMs: at, overMs: 850, view: (x: x, y: y, zoom: zoom));
    final cues = [cue(0, 0, 0, 0.15), cue(1000, 100, 0, 0.1), cue(1150, -80, 40, 0), cue(1300, 900, 40, 0.15)];
    const frame = 1000 / 240;
    double at(double ms) => stageCamera(cues, ms).x;
    var fastest = 0.0, jolt = 0.0;
    for (var ms = -500.0; ms < 3000; ms += frame) {
      final a = at(ms), b = at(ms + frame), c = at(ms + 2 * frame);
      fastest = math.max(fastest, (b - a).abs());
      jolt = math.max(jolt, (c - 2 * b + a).abs());
    }
    expect(jolt, lessThan(fastest * 0.06));
    expect(stageCamera(cues, 9000).x, closeTo(900, 0.001));
    expect(stageCamera(cues, 9000).zoom, closeTo(0.15, 0.001));
  });

  test('time runs evenly however unevenly the player tells it, and a seek is followed at once', () {
    final random = math.Random(1);
    const frame = 1000 / 240;
    var shown = 0.0, heard = 0.0;
    for (var i = 1; i < 2400; i++) {
      if (i % 12 == 0) heard = (random.nextDouble() - 0.5) * 40; // off by up to 20 ms, another way every 50 ms
      final next = stageClock(shown, frame, i * frame + heard);
      expect(next - shown, closeTo(frame, frame * 0.1));
      shown = next;
    }
    expect(shown, closeTo(2399 * frame, 20));
    expect(stageClock(shown, frame, 60000), 60000);
  });

  test('rows of a poster fill its width, fit it, and give the held word its own', () {
    const room = Size(800, 400);
    for (final count in [1, 2, 5, 12, 30]) {
      final widths = [for (var i = 0; i < count; i++) 1.0 + (i * 7 % 5) * 0.6];
      final hero = count > 4 ? 3 : null;
      final rows = stageRows(widths, room, gap: 0.25, leading: 1, hero: hero);
      expect(rows.first.from, 0);
      expect(rows.last.to, count);
      var height = 0.0;
      for (final (i, r) in rows.indexed) {
        if (i > 0) expect(r.from, rows[i - 1].to);
        final width = [for (var w = r.from; w < r.to; w++) widths[w]].reduce((a, b) => a + b + 0.25) * r.font;
        expect(width, lessThanOrEqualTo(room.width + 0.01));
        height += r.font;
      }
      expect(height, lessThanOrEqualTo(room.height + 0.01));
      if (hero != null) expect(rows.any((r) => r.from == hero && r.to == hero + 1), isTrue);
    }
  });

  testWidgets('follows the song line by line, with a pronunciation, at any size', (tester) async {
    final track = _song('stage-timed');
    const lines = [
      LyricLine(Duration(seconds: 1), 'ただ追いかけて'),
      LyricLine(Duration(seconds: 3), 'one two three four five six seven eight nine ten eleven twelve'),
      LyricLine(Duration(seconds: 5), ''),
    ];
    LyricsService.remember(track, const Lyrics(source: 'test', lines: lines));
    await tester.runAsync(
      () => LyricsTranslation.of([
        for (final l in lines) l.text,
      ], client: MockClient((_) async => http.Response.bytes(utf8.encode(_google), 200))),
    );
    final c = await _show(tester, track);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero)); // the pronunciation comes in
    final semantics = tester.ensureSemantics();
    for (final size in const [Size(1280, 720), Size(320, 200), Size(2400, 500)]) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final (ms, line) in [(0, 'Stage'), (1500, lines[0].text), (3100, lines[1].text), (4800, lines[1].text)]) {
        c.ticks.add(Duration(milliseconds: ms));
        await tester.pump();
        expect(find.bySemanticsLabel(line), findsOneWidget, reason: '$ms ms');
      }
      c.ticks.add(const Duration(milliseconds: 5200));
      await tester.pump();
      // Well into a line without words, also when the mode opens there.
      c.ticks.add(const Duration(milliseconds: 9000));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size');
    }
    LyricsTranslation.romanize.value = false;
    addTearDown(() => LyricsTranslation.romanize.value = true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  test('pieces timed without the spaces get back those the line is written with', () {
    List<LyricWord> pieces(String text) => [
      for (final c in text.split('')) LyricWord(Duration.zero, const Duration(seconds: 1), c),
    ];
    String spaced(String text, String timed) =>
        spacedAsWritten(LyricLine(Duration.zero, text, words: pieces(timed))).map((w) => w.text).join('|');
    expect(spaced('好きな人　大切', '好きな人大切'), '好|き|な|人 |大|切');
    expect(spaced('君 と', '僕と'), '僕|と');
  });

  testWidgets('lyrics without times show as the Lyrics view does', (tester) async {
    final track = _song('stage-plain');
    LyricsService.remember(track, const Lyrics(source: 'test', plain: 'just words'));
    await _show(tester, track);
    expect(find.byType(LyricsView), findsOneWidget);
  });
}

const _google = '[[["x",null],[null,null,null,"tada oikakete\\n0000\\none"]],null,"ja"]';
