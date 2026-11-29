import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/cast.dart';
import 'package:riflay/services/connect/connect_controller.dart';
import 'package:riflay/services/connect/connect_host.dart';
import 'package:riflay/services/connect/connect_protocol.dart';
import 'package:riflay/services/connect/connect_receiver.dart';
import 'package:riflay/services/connect/connect_rtc.dart';
import 'package:riflay/services/connect/connect_store.dart';
import 'package:riflay/services/connect/connect_stream.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_support.dart';

void main() {
  const song = ConnectTrack(ref: '0123456789abcdef', title: 'Mine', artist: 'Me', durationMs: 90000);

  group('the load command', () {
    Map<String, dynamic> roundTrip(ConnectCommand c) => jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>;

    test('a YouTube song and a streamed song survive the trip', () {
      final yt = ConnectCommand.fromJson(roundTrip(const ConnectLoad(song, videoId: 'abcdefghijk', ms: 5000)));
      expect(yt, isA<ConnectLoad>().having((c) => c.videoId, 'videoId', 'abcdefghijk').having((c) => c.ms, 'ms', 5000));
      final own = ConnectCommand.fromJson(roundTrip(const ConnectLoad(song, play: false))) as ConnectLoad?;
      expect(own!.videoId, isNull);
      expect(own.track.ref, song.ref);
      expect(own.play, isFalse);
    });

    test('a bad id, a ref that could be a path, or a negative start is refused', () {
      expect(ConnectCommand.fromJson(roundTrip(const ConnectLoad(song, videoId: '../etc'))), isNull);
      const path = ConnectTrack(ref: '/home/ana/a.flac', title: 'x', artist: 'y');
      expect(ConnectCommand.fromJson(roundTrip(const ConnectLoad(path))), isNull);
      expect(ConnectCommand.fromJson(roundTrip(const ConnectLoad(song, ms: -1))), isNull);
    });

    test('the end of a song is a stop within the last moments, not a pause midway', () {
      ConnectState at(int pos, {bool playing = false}) => ConnectState(
        playing: playing,
        positionMs: pos,
        durationMs: 90000,
        volume: 1,
        shuffle: false,
        repeat: ConnectRepeat.off,
        queue: const [],
        queueIndex: 0,
        atMs: 0,
      );
      expect(connectReceiverEnded(at(90000)), isTrue);
      expect(connectReceiverEnded(at(89000)), isTrue);
      expect(connectReceiverEnded(at(40000)), isFalse);
      expect(connectReceiverEnded(at(90000, playing: true)), isFalse);
    });
  });

  group('the desktop plays what it is sent', () {
    late FakeConnectPlayer p;
    setUp(() => p = FakeConnectPlayer()..loop = LoopMode.all);

    test('a YouTube song replaces the queue, starts where asked, and repeat is left to the controller', () async {
      await applyConnectCommand(p, const ConnectLoad(song, videoId: 'abcdefghijk', ms: 5000));
      expect(p.calls, ['cycle', 'cycle', 'list yt:abcdefghijk', 'seek 5000']);
      expect(p.loop, LoopMode.off);
      expect(p.currentTrack!.title, 'Mine');
    });

    test('a streamed song comes from the room that sent it, and is reported under the ref it was sent as', () async {
      await applyConnectCommand(p, const ConnectLoad(song, play: false), from: 'room1');
      expect(connectTrackParts(p.currentTrack!), (peerId: 'room1', ref: song.ref));
      expect(p.calls.last, 'pause');
      expect(connectSnapshot(p).track!.ref, song.ref);
    });

    test('a streamed song without a room to fetch it from is ignored', () async {
      p.loop = LoopMode.off;
      await applyConnectCommand(p, const ConnectLoad(song));
      expect(p.calls, isEmpty);
    });
  });

  group('this device as the controller, the desktop as its speaker', () {
    late FakeBroker broker;
    late FakeConnectPlayer desktop;
    late ConnectHost host;
    late ConnectController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      broker = FakeBroker();
      desktop = FakeConnectPlayer();
      final store = ConnectStore(await SharedPreferences.getInstance());
      host = ConnectHost(
        desktop,
        openStore: () async => store,
        opener: broker.open,
        stateDelay: const Duration(milliseconds: 10),
      );
      controller = ConnectController(openStore: () async => store, opener: broker.open);
      await host.load();
      await controller.load();
      await host.beginPairing();
      await until(() => host.pairingCode != null);
      final pairing = controller.pair(host.pairingCode!);
      await until(() => host.pending != null);
      await host.approve();
      await pairing;
      await until(() => controller.state == ConnectLinkState.connected);
    });

    tearDown(() {
      controller.dispose();
      host.dispose();
    });

    final yt = Track.youtube(videoId: 'abcdefghijk', title: 'First', artist: 'A');
    final file = Track.fromUri(Uri.file('/home/ana/Music/Secret Folder/Own.flac'));
    final other = Track.fromUri(Uri.file('/home/ana/Music/Not marked.flac'));
    CastItem item(Track t) => CastItem(key: t.id, media: (_) => throw UnimplementedError(), title: t.title, track: t);

    test('songs play on the desktop; play, pause, seek and the end of a song come back through the cast', () async {
      var ended = 0;
      final errors = <String>[];
      final cast = Cast(onEnded: () => ended++, onError: errors.add);
      addTearDown(cast.dispose);
      final receiver = ConnectReceiver(controller, ownership: ConnectOwnership({file.id}));
      await cast.connect(ReceiverTarget(receiver));
      expect(cast.active, isTrue);

      await cast.load(item(yt));
      await until(() => desktop.calls.contains('list yt:abcdefghijk'));
      await until(() => cast.playing && !cast.loading);
      expect(desktop.holdAutoplay, isTrue, reason: 'the queue on the controller decides what comes next');

      await cast.pause();
      await until(() => !desktop.playing);
      await cast.seek(const Duration(seconds: 30));
      await until(() => desktop.calls.contains('seek 30000'));
      await cast.play();
      await until(() => desktop.playing);

      // The desktop reaches the end of the song and stops there.
      desktop
        ..at = desktop.length!
        ..playing = false
        ..changed();
      await until(() => ended == 1);

      // A file of this device's owner, marked as theirs, streams from here: the desktop names this room.
      await cast.load(item(file));
      await until(() => desktop.currentTrack?.id.startsWith('connect:') ?? false);
      expect(connectTrackParts(desktop.currentTrack!)!.ref, connectRef(file.id));
      expect(desktop.currentTrack!.uri.toString(), isNot(contains('Secret')));
      await until(() => cast.playing && !cast.loading);
      expect(desktop.holdAutoplay, isTrue);

      // Something not marked and not on YouTube can't go: said so, nothing is sent, and the song before stops.
      final before = desktop.calls.length;
      await cast.load(item(other));
      expect(errors, hasLength(1));
      await until(() => !desktop.playing);
      expect(desktop.calls.skip(before), ['pause']);
      expect(ended, 1);
      await cast.play();
      await until(() => desktop.playing);

      // Back to this device: the desktop stops.
      await cast.disconnect();
      await until(() => !desktop.playing);
      expect(cast.active, isFalse);
    });

    test('the desktop moving on by itself ends the song here, and its autoplay is given back', () async {
      var ended = 0;
      final cast = Cast(onEnded: () => ended++, onError: (_) {});
      addTearDown(cast.dispose);
      await cast.connect(ReceiverTarget(ConnectReceiver(controller, ownership: ConnectOwnership({}))));
      await cast.load(item(yt));
      await until(() => cast.playing && !cast.loading);
      await desktop.playList([Track.youtube(videoId: 'zzzzzzzzzzz', title: 'Picked there', artist: 'B')], 0);
      await until(() => ended == 1);
      expect(desktop.holdAutoplay, isFalse);
    });

    test('stopping control hands playback back here', () async {
      final errors = <String>[];
      final cast = Cast(onEnded: () {}, onError: errors.add);
      addTearDown(cast.dispose);
      await cast.connect(ReceiverTarget(ConnectReceiver(controller, ownership: ConnectOwnership({}))));
      controller.disconnect();
      expect(cast.active, isFalse);
      expect(errors.single, contains('Riflay'), reason: 'the desktop is still named once the link is gone');
    });
  });
}
