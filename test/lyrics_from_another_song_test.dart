import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/lyrics.dart';

Track _song(String title, {String artist = 'Someone', String id = 'file:///music/cover.webm'}) =>
    Track(id: id, uri: Uri.parse(id), title: title, artist: artist);

void main() {
  test('a cover searches for the song it sings, without the cover singer', () {
    expect(LyricsService.songQuery(_song('Hati-Hati di Jalan (Cover by Someone)')), 'Hati-Hati di Jalan');
    expect(
      LyricsService.songQuery(_song('Tulus - Hati Hati Di Jalan Karaoke Lower Key')),
      'Tulus - Hati Hati Di Jalan',
    );
    expect(LyricsService.songQuery(_song('【COVER】Idol')), 'Idol');
    expect(LyricsService.songQuery(_song('Monokrom', artist: 'Tulus')), 'Monokrom Tulus');
  });

  group('another song\'s lyrics', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('other-lyrics');
      UserLyrics.dirOverride = dir;
      LyricsCache.dirOverride = dir;
    });
    tearDown(() async {
      UserLyrics.dirOverride = null;
      LyricsCache.dirOverride = null;
      await dir.delete(recursive: true);
    });

    test('are kept for the cover and used each time it plays, until removed', () async {
      final cover = _song('Idol (cover)');
      final original = Lyrics.parse('[00:01.00]First line\n[00:04.50]Second line', source: 'LRCLIB');

      expect(await UserLyrics.useFrom(cover, original), isTrue);
      LyricsService.forget(cover); // as after a restart
      final used = await LyricsService.forTrack(cover);
      expect(used.source, 'Your lyrics');
      expect(used.lines.map((l) => l.text), ['First line', 'Second line']);
      expect(used.lines[1].time, const Duration(milliseconds: 4500));

      await UserLyrics.remove(cover);
      expect(await UserLyrics.read(cover), isNull);
    });

    test('a song without lyrics changes nothing', () async {
      final cover = _song('Idol (cover)');
      expect(await UserLyrics.useFrom(cover, Lyrics.none), isFalse);
      expect(await UserLyrics.read(cover), isNull);
    });
  });
}
