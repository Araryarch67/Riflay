import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/subsonic.dart';

void main() {
  setUp(() {
    SubsonicClient.instance.resetForTest();
  });

  test('SubsonicClient builds salted MD5 auth params and lossless stream URL', () {
    const cfg = SubsonicConfig(
      serverUrl: 'https://music.example.com/',
      username: 'ararya',
      password: 'secret',
      losslessRaw: true,
    );

    final uri = SubsonicClient.instance.streamUri(cfg, 'song-42', fixedSalt: 'testsalt');
    expect(uri.scheme, 'https');
    expect(uri.host, 'music.example.com');
    expect(uri.path, '/rest/stream');
    expect(uri.queryParameters['id'], 'song-42');
    expect(uri.queryParameters['format'], 'raw');
    expect(uri.queryParameters['u'], 'ararya');
    expect(uri.queryParameters['s'], 'testsalt');
    expect(uri.queryParameters['t'], isNotEmpty);
    expect(uri.queryParameters['v'], SubsonicClient.apiVersion);
  });

  test('SubsonicClient parses songs with lossless hi-res quality badges', () {
    const cfg = SubsonicConfig(serverUrl: 'https://nas.local:4533', username: 'user', password: 'pw');
    final songs = SubsonicClient.instance.parseSongs(cfg, [
      {
        'id': '101',
        'title': 'Unravel',
        'artist': 'TK',
        'album': 'Fantastic Magic',
        'duration': 238,
        'track': 1,
        'suffix': 'flac',
        'bitDepth': 24,
        'samplingRate': 96000,
        'coverArt': 'al-5',
      },
    ], fixedSalt: 's1');

    expect(songs.length, 1);
    final t = songs.single;
    expect(t.id, 'sub:101');
    expect(t.title, 'Unravel');
    expect(t.duration, const Duration(seconds: 238));
    expect(t.audioQuality, 'FLAC 24-bit / 96 kHz');
    expect(t.artworkUrl, contains('/rest/getCoverArt'));
  });
}
