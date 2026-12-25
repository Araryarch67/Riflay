import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_audio_platform.dart';

/// Reports the new place of the song playing a little after each move, as mpv does.
class _Player extends FakePlayer {
  _Player(super.id);

  final _moves = StreamController<PlaybackEventMessage>.broadcast();
  final seekedTo = <int?>[];
  int index = 0;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _moves.stream;

  void _tell() => _moves.add(
    PlaybackEventMessage(
      processingState: ProcessingStateMessage.ready,
      updateTime: DateTime.now(),
      updatePosition: const Duration(seconds: 30),
      bufferedPosition: Duration.zero,
      duration: const Duration(minutes: 3),
      icyMetadata: null,
      currentIndex: index,
      androidAudioSessionId: null,
    ),
  );

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    index = request.initialIndex ?? 0;
    _tell();
    return LoadResponse(duration: const Duration(minutes: 3));
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    seekedTo.add(request.index);
    index = request.index ?? index;
    _tell();
    return SeekResponse();
  }

  @override
  Future<ConcatenatingMoveResponse> concatenatingMove(ConcatenatingMoveRequest request) async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
    final from = request.currentIndex, to = request.newIndex;
    if (index == from) {
      index = to;
    } else if (from < index && to >= index) {
      index--;
    } else if (from > index && to <= index) {
      index++;
    }
    _tell();
    return ConcatenatingMoveResponse();
  }
}

class _Platform extends FakeAudioPlatform {
  final players = <_Player>[];

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final player = _Player(request.id);
    players.add(player);
    return player;
  }
}

Track _song(String title) => Track(id: title, uri: Uri.file('/music/$title.wav'), title: title, artist: 'By $title');

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Platform platform;

  Future<PlayerController> playing(List<Track> queue, int index) async {
    JustAudioPlatform.instance = platform = _Platform();
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.fadeOnPause.v1': false,
      'skipInstrumentals.v1': true,
      'playback.queue.v1': jsonEncode({
        'tracks': [for (final t in queue) t.toJson()],
        'index': index,
        'positionMs': 0,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    await c.playQueueIndex(index);
    await _settle();
    return c;
  }

  List<String> titles(PlayerController c) => [for (final t in c.queue) t.title];

  // An instrumental among them: a song wrongly taken for the one playing would be passed over too.
  final songs = [for (var i = 0; i < 12; i++) _song(i.isEven ? 'S$i' : 'S$i (Instrumental)')];

  test('turning shuffle on and off never shows another song, and the queue changes once', () async {
    final c = await playing(songs, 6);
    final engine = platform.players.last..seekedTo.clear();
    final raw = <String>{}, shown = <String?>{}, orders = <String>{};
    final sub = c.player.sequenceStateStream.listen((s) => raw.add((s.currentSource!.tag as Track).title));
    c.addListener(() {
      shown.add(c.currentTrack?.title);
      orders.add(titles(c).join());
    });

    for (final on in [true, false]) {
      orders.clear();
      final done = c.toggleShuffle();
      expect(c.shuffle, on, reason: 'the button answers at once');
      final at = c.queueIndex!;
      expect(at, on ? 0 : 6);
      final order = titles(c);
      await done;
      await _settle();
      expect(titles(c), order);
      expect([for (final s in c.player.sequenceState.sequence) (s.tag as Track).title], order);
      expect(orders, {order.join()});
    }
    await sub.cancel();

    expect(raw.length, greaterThan(1), reason: 'the engine itself does name others in between');
    expect(shown, {'S6'});
    expect(titles(c), [for (final t in songs) t.title]);
    expect(c.recentlyPlayed.map((t) => t.title).toSet().difference({'S6'}), isEmpty);
    expect(engine.seekedTo, isEmpty, reason: 'the song playing is left alone');
  });

  test('Next and a song picked while shuffle is applied play the song shown there', () async {
    final c = await playing(songs, 6);
    var done = c.toggleShuffle();
    final next = c.nextTrack!.title;
    await c.next();
    await done;
    await _settle();
    expect(c.currentTrack?.title, next);
    expect(c.shuffle, isTrue);

    done = c.toggleShuffle();
    final picked = titles(c)[10];
    await c.playQueueIndex(10);
    await done;
    await _settle();
    expect(c.currentTrack?.title, picked);
    expect(titles(c), [for (final t in songs) t.title]);
  });
}
