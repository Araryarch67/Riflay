import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_audio_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Play on a restored queue opens the song on screen, even after a seek', () async {
    JustAudioPlatform.instance = FakeAudioPlatform();
    Track song(String id) => Track(id: id, uri: Uri.file('/music/$id.wav'), title: id, artist: 'Artist');
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.queue.v1': jsonEncode({
        'tracks': [song('first').toJson(), song('shown').toJson()],
        'index': 1,
        'positionMs': 5000,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    expect(c.currentTrack?.id, 'shown');
    await c.seek(const Duration(seconds: 8));
    unawaited(c.play());
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(FakePlayer.loads.last.initialIndex, 1, reason: 'the song on screen, not the first in the queue');
    expect(c.currentTrack?.id, 'shown');
  });

  test('the address of a restored YouTube song is looked up before Play, its sound is not fetched', () async {
    JustAudioPlatform.instance = FakeAudioPlatform();
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.queue.v1': jsonEncode({
        'tracks': [
          for (final id in ['restored-one', 'restored-two'])
            Track.youtube(videoId: id, title: id, artist: 'Artist').toJson(),
        ],
        'index': 1,
        'positionMs': 0,
      }),
    });
    final asked = <String>[];
    await http.runWithClient(
      () async {
        final c = PlayerController();
        addTearDown(c.dispose);
        await c.load();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      },
      () => MockClient((request) async {
        if (request.url.path.endsWith('/player')) asked.add((jsonDecode(request.body) as Map)['videoId'] as String);
        if (request.url.host.contains('googlevideo')) asked.add('${request.method} sound');
        return http.Response(
          jsonEncode({
            'responseContext': {'visitorData': 'test-visitor'},
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'adaptiveFormats': [
                {
                  'itag': 251,
                  'mimeType': 'audio/webm; codecs="opus"',
                  'bitrate': 128000,
                  'url': 'https://r1.googlevideo.com/s',
                },
              ],
            },
          }),
          200,
        );
      }),
    );
    expect(asked, ['restored-two', 'HEAD sound'], reason: 'connected to its server, no bytes asked for');
  });
}
