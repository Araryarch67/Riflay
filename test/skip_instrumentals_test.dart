import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/instrumental_title.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_audio_platform.dart';

/// Moves through its playlist as a real engine does: on a seek, and by itself with [runOnTo].
class _Player extends FakePlayer {
  _Player(super.id);

  final _moves = StreamController<PlaybackEventMessage>.broadcast();
  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _moves.stream;

  void runOnTo(int index) => _moves.add(
    PlaybackEventMessage(
      processingState: ProcessingStateMessage.ready,
      updateTime: DateTime.now(),
      updatePosition: Duration.zero,
      bufferedPosition: Duration.zero,
      duration: const Duration(minutes: 3),
      icyMetadata: null,
      currentIndex: index,
      androidAudioSessionId: null,
    ),
  );

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    runOnTo(request.initialIndex ?? 0);
    return LoadResponse(duration: const Duration(minutes: 3));
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    if (request.index case final index?) runOnTo(index);
    return SeekResponse();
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

Track _song(String title) =>
    Track(id: title, uri: Uri.file('/music/${title.hashCode}.wav'), title: title, artist: 'Artist');

final _a = _song('A'), _aInst = _song('A (Instrumental)'), _bInst = _song('B - Instrument Version'), _b = _song('B');

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('titles that say instrumental, and ones that only look like it', () {
    for (final title in [
      'Song (Instrumental)',
      'Song - INSTRUMENTAL',
      'Song Instrument Version',
      'Lagu (Versi Instrumen)',
      'Song [Inst.]',
      'Song (inst)',
      'Song Inst. Ver.',
      'Song (Off Vocal)',
      '曲名（インストゥルメンタル）',
      '曲名 (インスト)',
    ]) {
      expect(isInstrumentalTitle(title), isTrue, reason: title);
    }
    for (final title in ['Song', 'Instruments of War', 'Instant Crush', 'Instinct', 'Instagram', 'Vocal']) {
      expect(isInstrumentalTitle(title), isFalse, reason: title);
    }
  });

  late _Platform platform;

  Future<PlayerController> open(List<Track> queue, {int index = 0, bool skip = true}) async {
    JustAudioPlatform.instance = platform = _Platform();
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.fadeOnPause.v1': false,
      if (skip) 'skipInstrumentals.v1': true,
      'playback.queue.v1': jsonEncode({
        'tracks': [for (final t in queue) t.toJson()],
        'index': index,
        'positionMs': 0,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    return c;
  }

  test('off by default, and kept when turned on', () async {
    final c = await open([_a, _aInst, _b], skip: false);
    expect(c.skipInstrumentals, isFalse);
    expect(c.nextTrack?.id, _aInst.id);
    await c.setSkipInstrumentals(true);
    expect(c.nextTrack?.id, _b.id);
    expect((await SharedPreferences.getInstance()).getBool('skipInstrumentals.v1'), isTrue);
  });

  test('Next and Previous pass over instrumentals', () async {
    final c = await open([_a, _aInst, _bInst, _b]);
    await c.next();
    await _settle();
    expect(c.currentTrack?.id, _b.id);
    await c.previousTrack();
    await _settle();
    expect(c.currentTrack?.id, _a.id);
  });

  test('nothing but instrumentals ahead: there is no next song', () async {
    final c = await open([_a, _aInst]);
    expect(c.hasNext, isFalse);
    expect(c.nextTrack, isNull);
  });

  test('a queue of only instrumentals plays as it is', () async {
    final c = await open([_aInst, _bInst]);
    expect(c.nextTrack?.id, _bInst.id);
  });

  test('a song running into an instrumental goes on to the one after', () async {
    final c = await open([_b]);
    await c.playList([_a, _aInst, _bInst, _b], 0);
    await _settle();
    expect(c.currentTrack?.id, _a.id);
    platform.players.last.runOnTo(1);
    await _settle();
    expect(c.currentTrack?.id, _b.id);
    expect(c.recentlyPlayed.map((t) => t.id), isNot(contains(_aInst.id)));
  });

  test('with nothing after it, playback stops there', () async {
    final c = await open([_b]);
    await c.playList([_a, _aInst], 0);
    await _settle();
    expect(c.player.playing, isTrue);
    platform.players.last.runOnTo(1);
    await _settle();
    expect(c.player.playing, isFalse);
  });

  test('Skip once passes over its song too, with the fade off', () async {
    final c = await open([_b], skip: false);
    await c.playList([_a, _aInst, _b], 0);
    await _settle();
    c.toggleSkip(c.player.sequenceState.sequence[1]);
    platform.players.last.runOnTo(1);
    await _settle();
    expect(c.currentTrack?.id, _b.id);
  });

  test('an instrumental the listener picks plays, from a list and from the queue', () async {
    final c = await open([_b]);
    await c.playList([_a, _aInst, _b], 1);
    await _settle();
    expect(c.currentTrack?.id, _aInst.id);
    await c.playQueueIndex(0);
    await _settle();
    await c.playQueueIndex(1);
    await _settle();
    expect(c.currentTrack?.id, _aInst.id);
  });

  test('Play on a collection starts at its first song that is not an instrumental', () async {
    final c = await open([_b]);
    final collection = c.playlistCollection(c.createPlaylist('Mix', tracks: [_aInst, _b, _a]));
    await c.playCollection(collection);
    await _settle();
    expect(c.currentTrack?.id, _b.id);
    await c.playCollection(collection, index: 0);
    await _settle();
    expect(c.currentTrack?.id, _aInst.id);
  });
}
