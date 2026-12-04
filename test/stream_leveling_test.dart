import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/audio_engine.dart';

void main() {
  test('a proxied YouTube stream is known by the song mpv opens, anything else is not', () {
    const proxied = 'http://127.0.0.1:41234/id/3f2a';
    Media(
      proxied,
      extras: {
        'riflayTag': Track(id: 'yt', uri: Uri.parse('yt:abc'), title: 'Song', artist: 'Artist', videoId: 'abcdefghijk'),
      },
    );
    expect(AudioEngine.streamVideoId(proxied), 'abcdefghijk');

    const local = 'http://127.0.0.1:41234/id/9c1d';
    Media(
      local,
      extras: {'riflayTag': Track(id: 'f', uri: Uri.parse('file:///a.flac'), title: 'A', artist: 'B')},
    );
    expect(AudioEngine.streamVideoId(local), isNull, reason: 'no video behind it');

    expect(AudioEngine.streamVideoId(r'C:\Music\a.flac'), isNull);
    expect(AudioEngine.streamVideoId('https://rr1.googlevideo.com/videoplayback?id=1'), isNull);
  });
}
