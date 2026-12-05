import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_audio_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pausing with a fade goes back to where the fade began, so Play misses nothing', () async {
    JustAudioPlatform.instance = FakeAudioPlatform();
    final song = Track(id: 'a', uri: Uri.file('/music/a.wav'), title: 'a', artist: 'Artist');
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.queue.v1': jsonEncode({
        'tracks': [song.toJson()],
        'index': 0,
        'positionMs': 5000,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    expect(c.fadeOnPauseMs, PlayerController.defaultFadeOnPauseMs);
    expect(PlayerController.defaultFadeOnPauseMs, 1000);
    await c.setFadeOnPauseMs(PlayerController.minFadeOnPauseMs);
    await c.play();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(c.player.playing, isTrue);
    final began = c.player.position;
    FakePlayer.seeks.clear();
    await c.pause();
    expect(c.player.playing, isFalse);
    final back = FakePlayer.seeks.last.position!;
    expect(back.inMilliseconds, closeTo(began.inMilliseconds, 60), reason: 'where the fade began');
    expect(c.player.position.inMilliseconds, closeTo(began.inMilliseconds, 60));
  });

  test('Next fades the song out first, then moves on; a second press skips at once', () async {
    JustAudioPlatform.instance = FakeAudioPlatform();
    Track song(String id) => Track(id: id, uri: Uri.file('/music/$id.wav'), title: id, artist: 'Artist');
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.queue.v1': jsonEncode({
        'tracks': [song('a').toJson(), song('b').toJson(), song('c').toJson()],
        'index': 0,
        'positionMs': 0,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    await c.setFadeOnPauseMs(400);
    await c.play();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    FakePlayer.seeks.clear();
    final skipping = c.next();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(FakePlayer.seeks.where((s) => s.index != null), isEmpty, reason: 'still fading the song out');
    await skipping;
    expect(FakePlayer.seeks.last.index, 1);

    await Future<void>.delayed(const Duration(milliseconds: 100));
    FakePlayer.seeks.clear();
    final first = c.next();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await c.next();
    // The fake player doesn't report the index it moved to, so only when it moved is checked here.
    expect(FakePlayer.seeks.where((s) => s.index != null), hasLength(1), reason: 'the second press skipped without waiting');
    await first;
    expect(FakePlayer.seeks.where((s) => s.index != null).length, 1, reason: 'the first fade gave way, no double skip');
  });
}
