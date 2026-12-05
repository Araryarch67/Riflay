import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/discord_mobile.dart';
import 'package:riflay/services/discord_presence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('riflay/discord_sdk');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() => calls = []);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  void native(Object? Function(MethodCall call) answer) => messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call);
    return answer(call);
  });

  Future<void> pushStatus(String state) => messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall('status', state)),
    (_) {},
  );

  group('sdkActivity mirrors the desktop options', () {
    final track = Track(id: 't', uri: Uri.parse('file:///song.flac'), title: 'Song', artist: 'Singer', album: 'Album', artworkUrl: 'https://img/cover.jpg');

    Map<String, Object?> mapped(DiscordOptions options, {bool playing = true}) {
      final presence = DiscordPresence('1')..options = options;
      return DiscordMobile.sdkActivity(
        presence.activity(
          track,
          position: const Duration(seconds: 10),
          duration: const Duration(minutes: 3),
          quality: 'FLAC · 24-bit / 96 kHz',
          playing: playing,
        ),
      );
    }

    test('everything on: cover, seconds-based times, quality, song in list, one button', () {
      final a = mapped(const DiscordOptions());
      expect(a['type'], 2);
      expect(a['statusDisplayType'], 2);
      expect(a['details'], 'Song');
      expect(a['state'], 'Singer');
      expect(a['largeImage'], 'https://img/cover.jpg');
      expect(a['largeText'], 'Album · FLAC 24/96');
      final start = a['start']! as int;
      expect((DateTime.now().millisecondsSinceEpoch ~/ 1000 - start - 10).abs(), lessThanOrEqualTo(1));
      expect(a['end'], start + 180);
      // No YouTube link on this track, so only the app's button.
      expect(a['buttonLabels'], ['Download Riflay']);
      expect(a['buttonUrls'], [DiscordPresence.downloadUrl]);
    });

    test('options off: logo, no times, no quality, app name in list, no buttons', () {
      final a = mapped(
        const DiscordOptions(cover: false, time: false, quality: false, songInList: false, appButton: false),
      );
      expect(a['largeImage'], 'openmusic');
      expect(a['start'], isNull);
      expect(a['end'], isNull);
      expect(a['largeText'], 'Album');
      expect(a['statusDisplayType'], 0);
      expect(a['buttonLabels'], isEmpty);
    });

    test('paused: no clock, marked paused', () {
      final a = mapped(const DiscordOptions(whilePaused: true), playing: false);
      expect(a['start'], isNull);
      expect(a['smallText'], contains('FLAC'));
    });

    test('idle activity keeps the app start time and type', () {
      final presence = DiscordPresence('1')..appStartTimeForTesting = DateTime.fromMillisecondsSinceEpoch(5000000);
      final a = DiscordMobile.sdkActivity(presence.idleActivity(location: 'library'));
      expect(a['type'], 0);
      expect(a['start'], 5000);
      expect(a['largeImage'], 'openmusic');
    });
  });

  group('link state', () {
    test('no native SDK: unavailable, and nothing is sent', () async {
      native((_) => throw MissingPluginException());
      final link = DiscordMobile();
      await link.start('1');
      expect(link.state, DiscordLinkState.unavailable);
      calls.clear();
      await link.setActivity({'type': 0});
      await link.connect();
      expect(calls, isEmpty);
    });

    test('connect, native reports connected, then disconnect', () async {
      native((call) => call.method == 'start' ? 'disconnected' : null);
      final link = DiscordMobile();
      await link.start('42');
      expect(calls.single.arguments, '42');
      expect(link.state, DiscordLinkState.disconnected);

      await link.connect();
      expect(link.state, DiscordLinkState.connecting);
      await pushStatus('connected');
      expect(link.state, DiscordLinkState.connected);

      await link.disconnect();
      expect(calls.map((c) => c.method), ['start', 'connect', 'disconnect']);
      expect(link.state, DiscordLinkState.disconnected);
    });

    test('a saved link starts connected; revoked and offline come from native', () async {
      native((call) => call.method == 'start' ? 'connected' : null);
      final link = DiscordMobile();
      await link.start('1');
      expect(link.state, DiscordLinkState.connected);
      await pushStatus('offline');
      expect(link.state, DiscordLinkState.offline);
      await pushStatus('revoked');
      expect(link.state, DiscordLinkState.revoked);
    });

    test('a refused authorization falls back to disconnected', () async {
      native((call) => call.method == 'connect' ? throw PlatformException(code: 'x') : 'disconnected');
      final link = DiscordMobile();
      await link.start('1');
      await link.connect();
      expect(link.state, DiscordLinkState.disconnected);
    });

    test('clearing sends null', () async {
      native((call) => call.method == 'start' ? 'connected' : null);
      final link = DiscordMobile();
      await link.start('1');
      await link.setActivity(null);
      expect(calls.last.method, 'setActivity');
      expect(calls.last.arguments, isNull);
    });
  });
}
