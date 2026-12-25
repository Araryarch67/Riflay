@TestOn('linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart' show JustAudioPlatform;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/media_session/media_session_service.dart';
import 'package:riflay/services/media_session/mpris_controls.dart';
import 'package:riflay/services/media_session/mpris_player.dart';
import 'package:riflay/services/media_session/player_binding.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_audio_platform.dart';

class _Player extends ChangeNotifier implements MprisPlayer {
  @override
  Listenable get changes => this;
  @override
  Duration position = const Duration(seconds: 30);
  @override
  double volume = 0.5;
  @override
  double rate = 1;
  @override
  (double, double) rates = (0.5, 2.0);
  final calls = <String>[];

  @override
  Future<void> setVolume(double v) async {
    volume = v;
    notifyListeners();
  }

  @override
  Future<void> setRate(double v) async => calls.add('rate $v');
  @override
  Future<void> setShuffle(bool on) async => calls.add('shuffle $on');
  @override
  Future<void> setRepeat(MediaRepeat repeat) async => calls.add('repeat ${repeat.name}');
  @override
  Future<void> raise() async => calls.add('raise');
  @override
  Future<void> quit() async => calls.add('quit');
}

const _root = 'org.mpris.MediaPlayer2', _iface = 'org.mpris.MediaPlayer2.Player';

const _playing = MediaSessionState(
  track: MediaTrackInfo(id: 'yt:abc', title: 'Song', artist: 'Singer', duration: Duration(minutes: 3)),
  playing: true,
  processing: MediaProcessing.ready,
  position: Duration(seconds: 30),
  canNext: true,
  canPrevious: true,
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 80));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DBusServer server;
  late DBusClient app, desktop;
  late DBusRemoteObject remote;
  late _Player player;
  late MprisControls controls;
  late List<MediaCommand> commands;

  setUp(() async {
    server = DBusServer();
    final address = await server.listenAddress(DBusAddress.unix(dir: Directory.systemTemp));
    app = DBusClient(address);
    desktop = DBusClient(address);
    remote = DBusRemoteObject(desktop, name: MprisControls.busName, path: DBusObjectPath('/org/mpris/MediaPlayer2'));
    player = _Player();
    commands = [];
    controls = MprisControls(player, bus: app);
    expect(await controls.attach(commands.add), isTrue);
  });
  tearDown(() async {
    await controls.detach();
    await app.close();
    await desktop.close();
    await server.close();
  });

  Future<Object?> get(String name, [String interface = _iface]) async =>
      (await remote.getProperty(interface, name)).toNative();
  Future<void> call(String name, [List<DBusValue> values = const [], String interface = _iface]) =>
      remote.callMethod(interface, name, values);

  test('nothing playing: stopped, and no buttons offered', () async {
    expect(await get('PlaybackStatus'), 'Stopped');
    for (final name in ['CanGoNext', 'CanGoPrevious', 'CanPlay', 'CanPause', 'CanSeek']) {
      expect(await get(name), isFalse, reason: name);
    }
    expect(await get('DesktopEntry', _root), 'riflay');
  });

  test('the song, its place as it moves on, repeat, shuffle and volume', () async {
    await controls.update(_playing);
    expect(await get('PlaybackStatus'), 'Playing');
    expect(await get('LoopStatus'), 'None');
    expect(await get('Volume'), 0.5);
    final song = await get('Metadata') as Map;
    expect(song['xesam:title'], 'Song');
    expect(song['xesam:artist'], ['Singer']);
    expect(song['mpris:length'], 180000000);
    expect(song.containsKey('mpris:artUrl'), isFalse, reason: 'no cover is left out, not "null"');
    expect(await get('Position'), 30000000);
    player.position = const Duration(seconds: 42);
    expect(await get('Position'), 42000000, reason: 'asked of the player, not the last update');
  });

  test('tells what changed once, and a jump in the song', () async {
    await controls.update(_playing);
    final changes = <Map<String, DBusValue>>[], jumps = <int>[];
    final subs = [
      remote.propertiesChanged.listen((s) => changes.add(s.changedProperties)),
      DBusRemoteObjectSignalStream(
        object: remote,
        interface: _iface,
        name: 'Seeked',
      ).listen((s) => jumps.add(s.values.single.asInt64())),
    ];
    await _settle();
    await controls.update(_playing);
    await _settle();
    expect(changes, isEmpty);
    expect(jumps, isEmpty);

    await controls.update(
      const MediaSessionState(
        track: MediaTrackInfo(id: 'yt:abc', title: 'Song', artist: 'Singer', duration: Duration(minutes: 3)),
        processing: MediaProcessing.ready,
        position: Duration(seconds: 90),
        canPrevious: true,
        shuffle: true,
        repeat: MediaRepeat.one,
      ),
    );
    await player.setVolume(0.8);
    await _settle();
    expect({for (final c in changes) ...c}.map((k, v) => MapEntry(k, v.toNative())), {
      'PlaybackStatus': 'Paused',
      'LoopStatus': 'Track',
      'Shuffle': true,
      'CanGoNext': false,
      'Volume': 0.8,
    });
    expect(jumps, [90000000]);
    for (final s in subs) {
      await s.cancel();
    }
  });

  test('every button, and seeking', () async {
    await controls.update(_playing);
    for (final name in ['Play', 'Pause', 'PlayPause', 'Stop', 'Next', 'Previous']) {
      await call(name);
    }
    expect(commands.map((c) => c.kind), [
      MediaCommandKind.play,
      MediaCommandKind.pause,
      MediaCommandKind.togglePlayPause,
      MediaCommandKind.stop,
      MediaCommandKind.next,
      MediaCommandKind.previous,
    ]);
    commands.clear();

    // Quick presses add up; before the start is the start.
    await call('Seek', [const DBusInt64(10000000)]);
    await call('Seek', [const DBusInt64(10000000)]);
    await call('Seek', [const DBusInt64(-900000000)]);
    expect(commands.map((c) => c.position), const [Duration(seconds: 40), Duration(seconds: 50), Duration.zero]);
    commands.clear();
    await call('Seek', [const DBusInt64(900000000)]);
    expect(commands.single.kind, MediaCommandKind.next, reason: 'past the end is Next');
    commands.clear();

    final id = ((await remote.getProperty(_iface, 'Metadata')).asStringVariantDict())['mpris:trackid']!;
    await call('SetPosition', [id, const DBusInt64(75000000)]);
    await call('SetPosition', [DBusObjectPath('/other/song'), const DBusInt64(5000000)]);
    await call('SetPosition', [id, const DBusInt64(999000000)]);
    expect(commands.single.position, const Duration(seconds: 75));
  });

  test('shuffle, repeat, volume, speed, the window and quitting', () async {
    await controls.update(_playing);
    await remote.setProperty(_iface, 'Shuffle', const DBusBoolean(true));
    await remote.setProperty(_iface, 'LoopStatus', const DBusString('Playlist'));
    await remote.setProperty(_iface, 'Rate', const DBusDouble(9));
    await remote.setProperty(_iface, 'Volume', const DBusDouble(3));
    expect(player.volume, 1);
    await remote.setProperty(_iface, 'Rate', const DBusDouble(0));
    expect(commands.single.kind, MediaCommandKind.pause);
    await call('Raise', const [], _root);
    await call('Quit', const [], _root);
    await _settle();
    expect(player.calls, ['shuffle true', 'repeat all', 'rate 2.0', 'raise', 'quit']);
    await expectLater(
      remote.setProperty(_iface, 'LoopStatus', const DBusString('Twice')),
      throwsA(isA<DBusInvalidArgsException>()),
    );
    await expectLater(
      remote.setProperty(_iface, 'CanSeek', const DBusBoolean(false)),
      throwsA(isA<DBusPropertyReadOnlyException>()),
    );
  });

  test('a second Riflay gets a name of its own', () async {
    final other = DBusClient((await server.listenAddress(DBusAddress.unix(dir: Directory.systemTemp))));
    addTearDown(other.close);
    final second = MprisControls(_Player(), bus: other);
    expect(await second.attach((_) {}), isTrue);
    final names = (await desktop.listNames()).where((n) => n.startsWith(MprisControls.busName));
    expect(names, unorderedEquals([MprisControls.busName, '${MprisControls.busName}.instance$pid']));
    await second.detach();
  });

  test("runs on the app's own player", () async {
    JustAudioPlatform.instance = FakeAudioPlatform();
    final songs = [for (final n in 'abc'.split('')) Track(id: n, uri: Uri.file('/music/$n.wav'), title: n, artist: n)];
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'autoplay.v1': false,
      'discord.enabled': false,
      'playback.queue.v1': jsonEncode({
        'tracks': [for (final t in songs) t.toJson()],
        'index': 0,
        'positionMs': 12000,
      }),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await c.load();
    final mpris = ControllerMprisPlayer(c);
    expect(mpris.position, const Duration(seconds: 12));
    var told = 0;
    mpris.changes.addListener(() => told++);
    await mpris.setVolume(0.4);
    expect(mpris.volume, 0.4);
    expect(told, greaterThan(0));
    await mpris.setShuffle(true);
    await mpris.setShuffle(true);
    expect(c.shuffle, isTrue);
    await mpris.setRepeat(MediaRepeat.one);
    expect(c.loopMode, LoopMode.one);
    await mpris.setRepeat(MediaRepeat.off);
    expect(c.loopMode, LoopMode.off);
  });
}
