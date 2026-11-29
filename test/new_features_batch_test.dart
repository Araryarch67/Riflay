import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/batch_lyrics.dart';
import 'package:riflay/services/connect/connect_channel.dart';
import 'package:riflay/services/connect/connect_lan.dart';
import 'package:riflay/services/connect/connect_protocol.dart';
import 'package:riflay/services/custom_smart_playlists.dart';
import 'package:riflay/services/internet_radio.dart';
import 'package:riflay/services/jellyfin.dart';
import 'package:riflay/services/library_tools.dart';
import 'package:riflay/services/listen_together/protocol.dart' show SharedTrack;
import 'package:riflay/services/music_alarm.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('JellyfinClient builds static lossless stream URI and parses tracks', () {
    const cfg = JellyfinConfig(
      serverUrl: 'https://jf.example.com/',
      username: 'ararya',
      userId: 'u1',
      accessToken: 'tok123',
      losslessStatic: true,
    );
    final tracks = JellyfinClient.parseTracks(cfg, [
      {
        'Id': 'item-1',
        'Name': 'Idol',
        'Artists': ['YOASOBI'],
        'Album': 'THE BOOK 3',
        'RunTimeTicks': 2130000000,
        'IndexNumber': 1,
        'MediaSources': [
          {'Container': 'flac', 'Bitrate': 1100000},
        ],
      },
    ]);
    expect(tracks.single.id, 'jf:item-1');
    expect(tracks.single.duration, const Duration(seconds: 213));
    expect(tracks.single.audioQuality, 'FLAC');
    expect(tracks.single.uri.queryParameters['static'], 'true');
  });

  test('RadioStation parses Radio Browser JSON and marks FLAC lossless', () {
    final s = RadioStation.fromJson({
      'stationuuid': 'st-1',
      'name': 'Radio Paradise FLAC',
      'url_resolved': 'https://stream.radioparadise.com/flacm',
      'country': 'USA',
      'codec': 'FLAC',
      'bitrate': 0,
    });
    expect(s, isNotNull);
    expect(s!.isLossless, isTrue);
    expect(s.qualityLabel, 'FLAC Lossless');
    expect(s.toTrack().id, 'radio:st-1');
  });

  test('LibraryOrganizer sanitizes paths and PlaylistExporter writes valid M3U8 & XSPF', () {
    final t = Track(
      id: 'local:1',
      uri: Uri.file('/raw/01.flac'),
      title: 'A/B: Test?',
      artist: 'Artist*1',
      album: 'Album<1>',
      trackNumber: 3,
      duration: const Duration(seconds: 185),
    );
    final target = LibraryOrganizer.targetPathFor(t, rootDir: '/Music');
    expect(p.basename(target), '03 - A_B_ Test_.flac');
    expect(target, contains('Artist_1'));

    final m3u = PlaylistExporter.toM3u8('Favs', [t]);
    expect(m3u, contains('#EXTM3U'));
    expect(m3u, contains('#EXTINF:185,Artist*1 - A/B: Test?'));

    final xspf = PlaylistExporter.toXspf('Favs & More', [t]);
    expect(xspf, contains('<title>Favs &amp; More</title>'));
    expect(xspf, contains('<duration>185000</duration>'));
  });

  test('CustomSmartPlaylist evaluates rules and persists to SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    CustomSmartPlaylists.instance.resetForTest();
    final t1 = Track(
      id: '1',
      uri: Uri.file('/a.flac'),
      title: 'Kyapi',
      artist: 'Houshou Marine',
      audioQuality: 'FLAC 24-bit / 96 kHz',
      duration: const Duration(seconds: 210),
    );
    final t2 = Track(
      id: '2',
      uri: Uri.file('/b.mp3'),
      title: 'Short',
      artist: 'Other',
      audioQuality: 'MP3 320 kbps',
      duration: const Duration(seconds: 90),
    );
    const pl = CustomSmartPlaylist(
      id: 'csp:1',
      name: 'Hi-Res Long',
      rules: [
        SmartRule(field: SmartRuleField.lossless, op: SmartRuleOp.equals, value: 'true'),
        SmartRule(field: SmartRuleField.durationSec, op: SmartRuleOp.greaterOrEqual, value: '180'),
      ],
    );
    expect(pl.evaluate([t1, t2]).map((e) => e.id).toList(), ['1']);

    await CustomSmartPlaylists.instance.save(pl);
    CustomSmartPlaylists.instance.resetForTest();
    await CustomSmartPlaylists.instance.load();
    expect(CustomSmartPlaylists.instance.all.single.name, 'Hi-Res Long');
  });

  test('BatchLyricsDownloader computes sidecar .lrc path', () {
    expect(BatchLyricsDownloader.sidecarPathFor('/music/album/01.flac'), p.join('/music/album', '01.lrc'));
  });

  test('MusicAlarmConfig computes nextTrigger across weekdays', () {
    // 2026-11-30 is Monday (weekday == 1).
    final mon = DateTime(2026, 11, 30, 8, 0);
    const cfg = MusicAlarmConfig(enabled: true, hour: 7, minute: 30, weekdays: {3}); // Wednesday only
    final next = cfg.nextTrigger(mon);
    expect(next.weekday, 3);
    expect(next.hour, 7);
    expect(next.minute, 30);
  });

  test('ConnectLanServer and ConnectLanLink exchange encrypted ConnectChannel frames over loopback', () async {
    final server = ConnectLanServer();
    final port = await server.start(address: InternetAddress.loopbackIPv4);
    addTearDown(server.stop);

    final linkA = await ConnectLanLink.connect('127.0.0.1', port);
    final linkB = await ConnectLanLink.connect('127.0.0.1', port);
    addTearDown(() async {
      await linkA.close();
      await linkB.close();
    });

    final secret = Uint8List.fromList(List.generate(32, (i) => i + 5));
    final keys = ConnectKeys.paired(secret);
    final chA = ConnectChannel(linkA, keys.key, sendTopic: keys.toHost, receiveTopic: keys.toController);
    final chB = ConnectChannel(linkB, keys.key, sendTopic: keys.toController, receiveTopic: keys.toHost);

    final received = chB.messages.first;
    final cmd = ConnectHandoff(
      const SharedTrack(videoId: 'dQw4w9WgXcQ', title: 'Song', artist: 'Artist'),
      positionMs: 42000,
      playing: true,
    );
    chA.send({...cmd.toJson(), 'n': 1});
    final msg = await received.timeout(const Duration(seconds: 3));
    final parsed = ConnectCommand.fromJson(msg);
    expect(parsed, isA<ConnectHandoff>());
    expect((parsed as ConnectHandoff).positionMs, 42000);
  });
}
