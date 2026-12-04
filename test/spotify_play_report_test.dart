import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/spotify_bridge.dart';
import 'package:riflay/services/spotify_play_report.dart';

class _Bridge extends SpotifyBridge {
  final sent = <({String id, Duration heard, bool finished})>[];
  String? refuse;

  @override
  Future<void> reportListen(String trackId, {required DateTime startedAt, required Duration heard, required bool finished}) async {
    if (refuse case final reason?) throw SpotifyBridgeError(reason);
    sent.add((id: trackId, heard: heard, finished: finished));
  }
}

Track _song(String id, {Duration duration = const Duration(minutes: 3)}) =>
    Track(id: '${Track.spotifyPrefix}$id', title: 'Song $id', artist: 'A', uri: Uri.parse('spotify:track:$id'), duration: duration);

void main() {
  late _Bridge bridge;
  late SpotifyPlayReport report;

  setUp(() {
    bridge = _Bridge();
    report = SpotifyPlayReport(bridge: bridge)..enabled = true;
  });

  /// Plays [track] for [seconds] one-second ticks from [from], then awaits what was handed over.
  Future<void> play(Track? track, int seconds, {int from = 0, bool fromSpotify = true, bool ended = false}) async {
    for (var s = from; s <= from + seconds; s++) {
      await Future.wait(
        report.tick(track: track, position: Duration(seconds: s), ended: ended, fromSpotify: fromSpotify),
      );
    }
  }

  test('a Spotify song heard for 40 s is sent with the time heard once the next song starts', () async {
    await play(_song('a'), 40);
    expect(bridge.sent, isEmpty);
    await play(_song('b'), 1);
    expect(bridge.sent.single.id, 'a');
    expect(bridge.sent.single.heard, const Duration(seconds: 40));
    expect(bridge.sent.single.finished, isFalse);
    expect(report.last?.state, SpotifyListenState.sent);
    expect(report.sent, 1);
  });

  test('a song played from YouTube in Spotify\'s place is marked, never sent', () async {
    await play(_song('a'), 40, fromSpotify: false);
    await play(_song('b'), 1);
    expect(bridge.sent, isEmpty);
    expect(report.last?.state, SpotifyListenState.notFromSpotify);
  });

  test('under 30 s is not a listen', () async {
    await play(_song('a'), 20);
    await play(_song('b'), 1);
    expect(bridge.sent, isEmpty);
    expect(report.last, isNull);
  });

  test('a pause does not split the listen', () async {
    await play(_song('a'), 35);
    // Paused at 35 s for a while: the position stands still.
    for (var i = 0; i < 10; i++) {
      await Future.wait(report.tick(track: _song('a'), position: const Duration(seconds: 35), ended: false, fromSpotify: true));
    }
    await play(_song('a'), 20, from: 35);
    await play(_song('b'), 1);
    expect(bridge.sent.single.heard, const Duration(seconds: 55));
  });

  test('a song played to its end is reported as finished', () async {
    await play(_song('a', duration: const Duration(seconds: 60)), 60);
    await play(_song('b'), 1);
    expect(bridge.sent.single.finished, isTrue);
  });

  test('a refusal is marked with its reason', () async {
    bridge.refuse = 'failed';
    await play(_song('a'), 40);
    await play(_song('b'), 1);
    expect(report.last?.state, SpotifyListenState.failed);
    expect(report.last?.reason, 'failed');
  });

  test('off: nothing is looked at or sent', () async {
    report.enabled = false;
    await play(_song('a'), 40);
    await play(_song('b'), 1);
    expect(bridge.sent, isEmpty);
    expect(report.last, isNull);
  });
}
