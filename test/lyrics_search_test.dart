import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/lyrics.dart';

Track _song(String id, String title) =>
    Track(id: id, uri: Uri.parse(id), title: title, artist: 'Artist', videoId: id.substring(id.length - 11));

void main() {
  const text = 'Is this the real life?\nIs this just fantasy?\nCaught in a landslide,\nNo escape from reality';

  group('LyricsSearch.matchLine', () {
    test('finds the line, ignoring case and punctuation', () {
      expect(LyricsSearch.matchLine(text, 'caught in a LANDSLIDE'), 'Caught in a landslide,');
      expect(LyricsSearch.matchLine(text, 'just fantasy'), 'Is this just fantasy?');
    });

    test('a fragment over a line break returns the line it starts on', () {
      expect(LyricsSearch.matchLine(text, 'landslide no escape'), 'Caught in a landslide,');
    });

    test('short or missing fragments match nothing', () {
      expect(LyricsSearch.matchLine(text, 'is'), isNull);
      expect(LyricsSearch.matchLine(text, 'never gonna give you up'), isNull);
    });
  });

  test('inLibrary finds library songs by lyrics the person saved', () async {
    final dir = await Directory.systemTemp.createTemp('lyrics_search');
    UserLyrics.dirOverride = dir;
    LyricsCache.dirOverride = Directory('${dir.path}/cache');
    addTearDown(() async {
      UserLyrics.dirOverride = null;
      LyricsCache.dirOverride = null;
      await dir.delete(recursive: true);
    });
    final a = _song('yt:aaaaaaaaaaa', 'Rhapsody');
    final b = _song('yt:bbbbbbbbbbb', 'Other');
    await UserLyrics.save(a, '[00:01.00]Is this the real life?\n[00:05.00]Is this just fantasy?');

    final hits = await LyricsSearch.inLibrary([a, b], 'the real life', 1);
    expect(hits.map((h) => (h.track.id, h.line)), [(a.id, 'Is this the real life?')]);
    expect(await LyricsSearch.inLibrary([a, b], 'nowhere in these', 1), isEmpty);
  });

  test('online keeps the searched songs whose lyrics sing the fragment, quietly', () async {
    final a = _song('yt:ccccccccccc', 'Bohemian Rhapsody');
    final b = _song('yt:ddddddddddd', 'Landslide');
    LyricsService.remember(a, Lyrics(plain: text, source: 'LRCLIB'));
    LyricsService.remember(b, const Lyrics(plain: 'I took my love\nand I took it down', source: 'LRCLIB'));
    addTearDown(() {
      LyricsService.forget(a);
      LyricsService.forget(b);
    });

    final offline = MockClient((_) async => throw const SocketException('offline'));
    Future<List<Track>> noSongs(String _) async => const [];
    final hits = await LyricsSearch.online(Future.value([a, b]), 'no escape from reality', noSongs, client: offline);
    expect(hits.map((h) => (h.track.id, h.line)), [(a.id, 'No escape from reality')]);
    expect(
      await LyricsSearch.online(
        Future.error(const SocketException('offline')),
        'no escape from reality',
        noSongs,
        client: offline,
      ),
      isEmpty,
    );
    expect(await LyricsSearch.online(Future.value([a]), 'real', noSongs, client: offline), isEmpty);
  });

  // What NetEase's lyric search (type 1006) answers: matched words in <b>, snippets one per line.
  final netease = MockClient((req) async {
    if (req.url.host != 'music.163.com') return http.Response('', 500);
    expect(req.url.queryParameters, containsPair('type', '1006'));
    return http.Response(
      jsonEncode({
        'result': {
          'songs': [
            {
              'name': 'RADIO∶ON',
              'dt': 207000,
              'ar': [
                {'name': 'Vestia Zeta'},
              ],
              'lyrics': ['<b>this is our summer</b>(<b>this is our summer</b> night)', 'sing la-la-la'],
            },
            {
              'name': 'Out the Hood',
              'ar': [
                {'name': 'Gunna'},
              ],
              'lyrics': ['look at all <b>this</b> money'],
            },
          ],
        },
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });

  test('NetEase lyric search keeps the songs whose snippet has the fragment', () async {
    final hits = await LyricsSearch.netease('this is our summer', netease);
    expect(hits.map((h) => (h.title, h.artist, h.duration, h.line)), [
      ('RADIO∶ON', 'Vestia Zeta', const Duration(seconds: 207), 'this is our summer(this is our summer night)'),
    ]);
  });

  test('a song a lyric site names is played from its YouTube Music match', () async {
    final radio = Track.youtube(
      videoId: 'eeeeeeeeeee',
      title: 'RADIO:ON',
      artist: 'Vestia Zeta',
      duration: const Duration(seconds: 207),
    );
    final hits = await LyricsSearch.online(
      Future.value(const []),
      'this is our summer',
      (q) async => [radio],
      client: netease,
    );
    expect(hits.map((h) => (h.track.videoId, h.line)), [
      ('eeeeeeeeeee', 'this is our summer(this is our summer night)'),
    ]);
  });
}
