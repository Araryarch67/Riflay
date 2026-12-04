import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/soloist.dart';
import 'package:riflay/services/soloist_audio_source.dart';

class _Soloist implements SoloistControl {
  final sent = <String>[];
  @override
  String? itemUri;
  @override
  bool playing = false;
  @override
  Duration? position;

  @override
  void play(String uri) {
    sent.add('play $uri');
    itemUri = uri;
    playing = true;
  }

  @override
  void resume() => sent.add('resume');
  @override
  void pause() => sent.add('pause');
  @override
  void seek(Duration to) => sent.add('seek ${to.inSeconds}');
}

void main() {
  const a = 'spotify:track:a', b = 'spotify:track:b';
  late _Soloist soloist;
  late DateTime now;
  late SoloistFollower follow;

  setUp(() {
    soloist = _Soloist();
    now = DateTime(2026, 12, 4);
    follow = SoloistFollower(soloist, now: () => now);
  });

  Duration? look(String? uri, {bool playing = true, int at = 0, bool seeked = false}) =>
      follow.update(uri: uri, playing: playing, position: Duration(seconds: at), seeked: seeked);

  test('a Spotify song starts on Soloist once, and stops there when the queue moves to another source', () {
    look(a);
    look(a);
    expect(soloist.sent, ['play $a']);
    look(null);
    expect(soloist.sent, ['play $a', 'pause']);
  });

  test('play / pause and seeks are passed on; the next song is loaded', () {
    look(a);
    look(a, playing: false);
    look(a, playing: false, at: 50, seeked: true);
    look(a, at: 50);
    look(b);
    expect(soloist.sent, ['play $a', 'pause', 'seek 50', 'resume', 'play $b']);
  });

  test('a song loaded while paused, or part-way in, starts there and stays paused', () {
    look(a, playing: false, at: 30);
    expect(soloist.sent, ['play $a', 'seek 30', 'pause']);
  });

  test('the silent track follows Soloist when they drift apart, but not while Soloist settles', () {
    look(a);
    soloist.position = const Duration(seconds: 1);
    now = now.add(const Duration(seconds: 1));
    expect(look(a, at: 5), isNull, reason: 'Soloist still starting');
    now = now.add(const Duration(seconds: 3));
    soloist.position = const Duration(seconds: 4);
    expect(look(a, at: 5), isNull, reason: 'within tolerance');
    soloist.position = const Duration(seconds: 2);
    expect(look(a, at: 7), const Duration(seconds: 2));
  });

  test('Soloist going on to a song of its own is paused once', () {
    look(a);
    now = now.add(const Duration(seconds: 3));
    soloist.itemUri = b;
    look(a, at: 179);
    look(a, at: 180);
    expect(soloist.sent, ['play $a', 'pause']);
  });

  test('Soloist events: sign-in, song, play state and position', () {
    final s = Soloist();
    s.handle(jsonEncode({'type': 'auth_state', 'logged_in': false}));
    expect(s.status, SoloistStatus.needsPairing);
    s.handle(jsonEncode({'type': 'auth_state', 'logged_in': true}));
    expect(s.ready, isTrue);
    final at = DateTime.now().millisecondsSinceEpoch;
    s.handle(jsonEncode({
      'type': 'playback_state',
      'status': 'playing',
      'item': {'uri': a, 'entity_type': 'track'},
      'position': {'position_ms': 10000, 'timestamp_ms': at, 'speed': 1.0},
    }));
    expect(s.itemUri, a);
    expect(s.playing, isTrue);
    expect(s.position!.inSeconds, inInclusiveRange(10, 11));
    s.handle(jsonEncode({'type': 'playback_changed', 'status': 'paused'}));
    expect(s.playing, isFalse);
    s.handle('not json');
  });

  test('the silent track is a valid WAV of the song length, whatever range is asked', () async {
    final source = SoloistAudioSource('a', const Duration(seconds: 3));
    expect(source.length, 44 + 24000);
    final whole = source.bytes(0, source.length);
    expect(ascii.decode(whole.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(whole.sublist(36, 40)), 'data');
    expect(ByteData.sublistView(whole).getUint32(40, Endian.little), 24000);
    expect(whole.sublist(44).every((b) => b == 0x80), isTrue);
    expect(source.bytes(40, 48), whole.sublist(40, 48));
    final part = await source.request(100, 200);
    expect(part.contentLength, 100);
    expect(part.sourceLength, source.length);
  });
}
