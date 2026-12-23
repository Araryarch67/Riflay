import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/models/track.dart';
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
  test('a word flies in, is brightest while sung, then settles smaller and dimmer but stays', () {
    final before = stageWord(700, 1000, 1400);
    final sung = stageWord(1300, 1000, 1400);
    final after = stageWord(3000, 1000, 1400);
    expect(before.opacity, 0);
    expect((sung.opacity, sung.blur, sung.fly, sung.glow), (1, 0, 0, 1));
    expect(sung.scale, greaterThan(1.3));
    expect(after.scale, closeTo(1, 0.01));
    expect(after.opacity, closeTo(0.78, 0.01));
    expect(after.glow, 0);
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
