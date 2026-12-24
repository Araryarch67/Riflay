import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/discord_presence.dart';
import 'package:riflay/ui/debug_switches.dart';

/// Discord's answer to a message: READY for the handshake, a reply for every command.
List<int> _reply(int op, Map<String, dynamic> json) {
  final body = utf8.encode(
    jsonEncode(
      op == 0
          ? {
              'cmd': 'DISPATCH',
              'evt': 'READY',
              'data': {'v': 1},
            }
          : {'cmd': json['cmd'], 'evt': null, 'nonce': json['nonce'], 'data': {}},
    ),
  );
  final header = ByteData(8)
    ..setInt32(0, 1, Endian.little)
    ..setInt32(4, body.length, Endian.little);
  return [...header.buffer.asUint8List(), ...body];
}

/// Minimal stand-in for Discord's IPC server: a Unix socket, or on Windows a
/// named pipe served by a small PowerShell script.
class FakeDiscord {
  FakeDiscord._(this.path, this._close);

  final String path;
  final Future<void> Function() _close;
  final frames = <(int, Map<String, dynamic>)>[];
  final _received = StreamController<void>.broadcast();

  void _frame(int op, Map<String, dynamic> json) {
    frames.add((op, json));
    _received.add(null);
  }

  static Future<FakeDiscord> start({int replyDelayMs = 0}) => Platform.isWindows ? _pipe(replyDelayMs) : _socket();

  static Future<FakeDiscord> _socket() async {
    final dir = Directory.systemTemp.createTempSync('fake-discord');
    final path = '${dir.path}/discord-ipc-0';
    final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    final clients = <Socket>[];
    // Quitting hangs up on the app too: closing only the server leaves its connections open.
    final fake = FakeDiscord._(path, () async {
      await server.close();
      for (final client in clients) {
        client.destroy();
      }
    });
    server.listen((client) {
      clients.add(client);
      client.done.ignore();
      var buf = <int>[];
      client.listen((data) {
        buf = [...buf, ...data];
        while (buf.length >= 8) {
          final h = ByteData.sublistView(Uint8List.fromList(buf.sublist(0, 8)));
          final op = h.getInt32(0, Endian.little), len = h.getInt32(4, Endian.little);
          if (buf.length < 8 + len) break;
          final json = jsonDecode(utf8.decode(buf.sublist(8, 8 + len))) as Map<String, dynamic>;
          buf = buf.sublist(8 + len);
          fake._frame(op, json);
          client.add(_reply(op, json));
        }
        // The app may already have hung up (dispose, pause): a late reply then fails to write.
      }, onError: (Object _) {});
    });
    return fake;
  }

  /// Answers like Discord and prints each frame it gets as `FRAME <op> <json>`.
  static const _pipeServer = r"""
# The frames carry text like "Opus · 160 kbps": print them as UTF-8, not the console's code page.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$s = New-Object System.IO.Pipes.NamedPipeServerStream('PIPE_NAME', [System.IO.Pipes.PipeDirection]::InOut)
[Console]::Out.WriteLine('LISTENING'); [Console]::Out.Flush()
$s.WaitForConnection()
function ReadN($n) {
  $buf = New-Object byte[] $n; $got = 0
  while ($got -lt $n) { $r = $s.Read($buf, $got, $n - $got); if ($r -eq 0) { exit }; $got += $r }
  return ,$buf
}
while ($true) {
  $h = ReadN 8
  $body = ReadN ([BitConverter]::ToInt32($h, 4))
  [Console]::Out.WriteLine('FRAME ' + [BitConverter]::ToInt32($h, 0) + ' ' + [Text.Encoding]::UTF8.GetString($body))
  [Console]::Out.Flush()
  $op = [BitConverter]::ToInt32($h, 0)
  if ($op -eq 1) { Start-Sleep -Milliseconds DELAY_MS }
  $json = if ($op -eq 0) { '{"cmd":"DISPATCH","evt":"READY","data":{"v":1}}' } else { '{"cmd":"SET_ACTIVITY","evt":null,"data":{}}' }
  $body = [Text.Encoding]::UTF8.GetBytes($json)
  $reply = [BitConverter]::GetBytes([int]1) + [BitConverter]::GetBytes([int]$body.Length) + $body
  $s.Write($reply, 0, $reply.Length); $s.Flush()
}
""";

  static Future<FakeDiscord> _pipe(int replyDelayMs) async {
    final name = 'riflay-test-discord-$pid';
    final proc = await Process.start('powershell', [
      '-NoProfile',
      '-Command',
      _pipeServer.replaceFirst('PIPE_NAME', name).replaceFirst('DELAY_MS', '$replyDelayMs'),
    ]);
    final listening = Completer<void>();
    late final FakeDiscord fake;
    fake = FakeDiscord._(r'\\?\pipe\' + name, () async {
      proc.kill();
      await proc.exitCode;
    });
    proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      if (line == 'LISTENING') listening.complete();
      final m = RegExp(r'^FRAME (\d+) (.*)$').firstMatch(line);
      if (m == null) return;
      fake._frame(int.parse(m[1]!), jsonDecode(m[2]!) as Map<String, dynamic>);
    });
    await listening.future.timeout(const Duration(seconds: 20));
    return fake;
  }

  Future<void> waitForFrames(int n) async {
    while (frames.length < n) {
      await _received.stream.first.timeout(const Duration(seconds: 10));
    }
  }

  Future<void> close() => _close();
}

void main() {
  setUp(() => DebugSwitches.offline = false);
  tearDown(() => DebugSwitches.offline = true);

  test('rapid skips send the latest song even while Discord is handling an earlier activity', () async {
    final fake = await FakeDiscord.start(replyDelayMs: 400);
    final rpc = DiscordPresence(
      'test',
      socketPaths: () => [fake.path],
      activityInterval: const Duration(milliseconds: 150),
    );
    addTearDown(fake.close);
    addTearDown(rpc.dispose);
    void show(String title) => rpc.update(
      track: Track(id: title, uri: Uri.file('/music/$title.flac'), title: title, artist: 'Artist'),
      playing: true,
      position: Duration.zero,
    );
    show('First song');
    await fake.waitForFrames(2);
    show('Skipped song');
    show('Current song');
    await fake.waitForFrames(3);
    expect(fake.frames.skip(1).map((frame) => frame.$2['args']['activity']['details']), ['First song', 'Current song']);
  });

  test('old Monochrome downloads recover their cover and send it over Discord IPC', () async {
    final fake = await FakeDiscord.start();
    final cover = Completer<String?>();
    final presence = DiscordPresence('id', socketPaths: () => [fake.path], monochromeCover: (_) => cover.future);
    try {
      final track = Track(
        id: 'file:///song.flac',
        uri: Uri.file('/song.flac'),
        title: 'I I I',
        artist: 'Artist',
        sourceUrl: 'https://monochrome.st/track/tracks:track:165781419838844928',
      );
      presence.update(track: track, playing: true, position: Duration.zero);
      await fake.waitForFrames(2);
      cover.complete('https://tracks.monochrome.st/proxy/mi/cover.jpg');
      await fake.waitForFrames(3);
      final activity = (fake.frames[2].$2['args'] as Map)['activity'] as Map;
      expect((activity['assets'] as Map)['large_image'], 'https://tracks.monochrome.st/proxy/mi/cover.jpg');
    } finally {
      presence.dispose();
      await fake.close();
    }
  });

  test('retries with backoff when Discord is not running yet, then shows the presence', () async {
    // Discord often starts after Riflay, or its pipe is not up when the first update comes.
    final missing = Platform.isWindows
        ? r'\\?\pipe\riflay-missing-discord-ipc'
        : '${Directory.systemTemp.path}/riflay-missing-discord-ipc';
    final paths = <String>[missing];
    final presence = DiscordPresence(
      '1561368591297941655',
      socketPaths: () => paths,
      heartbeat: const Duration(milliseconds: 100),
    )..options = const DiscordOptions(showWhenIdle: false);
    final fake = await FakeDiscord.start();
    final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: 'Luis Fonsi');
    try {
      presence.update(track: track, playing: true, position: Duration.zero);
      // The first attempt fails; no further update() comes, only the retry timer.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      paths
        ..clear()
        ..add(fake.path);

      await fake.waitForFrames(2);
      expect(fake.frames.first.$1, 0);
      final activity = (fake.frames[1].$2['args'] as Map)['activity'] as Map;
      expect(activity['details'], 'Despacito');
    } finally {
      presence.dispose();
      await fake.close();
    }
  });

  test('reconnects after Discord restarts and restores the presence by itself', () async {
    final first = await FakeDiscord.start();
    final paths = <String>[first.path];
    final presence = DiscordPresence(
      '1561368591297941655',
      socketPaths: () => paths,
      heartbeat: const Duration(milliseconds: 100),
    )..options = const DiscordOptions(showWhenIdle: false);
    final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: 'Luis Fonsi');
    FakeDiscord? second;
    try {
      presence.update(track: track, playing: true, position: Duration.zero);
      await first.waitForFrames(2);

      // Discord quits and comes back: the presence must return without another update().
      await first.close();
      final restarted = await FakeDiscord.start();
      second = restarted;
      paths
        ..clear()
        ..add(restarted.path);

      await restarted.waitForFrames(2);
      expect(restarted.frames.first.$1, 0);
      final activity = (restarted.frames[1].$2['args'] as Map)['activity'] as Map;
      expect(activity['details'], 'Despacito');
    } finally {
      presence.dispose();
      await second?.close();
    }
  });

  test('logs the endpoint, the handshake and the SET_ACTIVITY answer', () async {
    final logs = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    final fake = await FakeDiscord.start();
    final presence = DiscordPresence('1561368591297941655', socketPaths: () => [fake.path])
      ..options = const DiscordOptions(showWhenIdle: false);
    try {
      final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: 'Luis Fonsi');
      presence.update(track: track, playing: true, position: Duration.zero);
      await fake.waitForFrames(2);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final all = logs.join('\n');
      expect(all, contains('IPC connected: ${fake.path}'));
      expect(all, contains('handshake sent'));
      expect(all, contains('handshake accepted'));
      expect(all, contains('SET_ACTIVITY sent'));
      expect(all, contains('SET_ACTIVITY ok'));
    } finally {
      debugPrint = original;
      presence.dispose();
      await fake.close();
    }
  });

  test('scans discord-ipc-0 through discord-ipc-9, not only the first endpoint', () {
    final paths = DiscordPresence.candidatePaths().toList();
    for (var i = 0; i < 10; i++) {
      expect(paths, contains(endsWith('discord-ipc-$i')), reason: 'discord-ipc-$i must be tried');
    }
  });

  test('handshake, listening activity with progress and button, then clear on pause', () async {
    final fake = await FakeDiscord.start();
    final presence = DiscordPresence('1561368591297941655', socketPaths: () => [fake.path])
      ..options = const DiscordOptions(showWhenIdle: false);
    final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: 'Luis Fonsi');

    presence.update(
      track: track,
      playing: true,
      position: const Duration(seconds: 30),
      duration: const Duration(minutes: 4, seconds: 41),
    );
    await fake.waitForFrames(2);

    final (hsOp, handshake) = fake.frames[0];
    expect(hsOp, 0);
    expect(handshake, {'v': 1, 'client_id': '1561368591297941655'});

    final (op, cmd) = fake.frames[1];
    expect(op, 1);
    expect(cmd['cmd'], 'SET_ACTIVITY');
    final activity = (cmd['args'] as Map)['activity'] as Map;
    expect(activity['type'], 2);
    expect(activity['details'], 'Despacito');
    expect(activity['state'], 'Luis Fonsi');
    final ts = activity['timestamps'] as Map;
    expect((ts['end'] as int) - (ts['start'] as int), const Duration(minutes: 4, seconds: 41).inMilliseconds);
    expect((activity['assets'] as Map)['large_image'], startsWith('https://i.ytimg.com/vi/kJQP7kiw5Fk/'));
    expect(
      [for (final b in activity['buttons'] as List) (b as Map)['label']],
      ['Listen on YouTube Music', 'Download Riflay'],
    );
    expect(((activity['buttons'] as List).first as Map)['url'], 'https://music.youtube.com/watch?v=kJQP7kiw5Fk');
    expect(((activity['buttons'] as List).last as Map)['url'], 'https://github.com/Araryarch67/Riflay/releases/latest');

    // Pausing clears the presence (sent after the rate-limit window).
    presence.update(track: track, playing: false, position: const Duration(seconds: 31));
    await fake.waitForFrames(3);
    expect((fake.frames[2].$2['args'] as Map)['activity'], isNull);

    presence.dispose();
    await fake.close();
  });

  test('the artist is the state line; the quality sits on the logo over the cover', () async {
    final fake = await FakeDiscord.start();
    final presence = DiscordPresence('1561368591297941655', socketPaths: () => [fake.path])
      ..options = const DiscordOptions(showWhenIdle: false);
    final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: 'Luis Fonsi');
    Map activity(int i) => (fake.frames[i].$2['args'] as Map)['activity'] as Map;

    presence.update(track: track, playing: true, position: Duration.zero);
    await fake.waitForFrames(2);
    expect(activity(1)['state'], 'Luis Fonsi');
    expect(activity(1)['details_url'], 'https://music.youtube.com/watch?v=kJQP7kiw5Fk');
    expect((activity(1)['assets'] as Map)['small_text'], 'Riflay');

    // mpv reports the format a moment after the song starts.
    presence.update(track: track, playing: true, position: Duration.zero, quality: 'FLAC · 24-bit / 96 kHz');
    await fake.waitForFrames(3);
    expect(activity(2)['state'], 'Luis Fonsi');
    expect((activity(2)['assets'] as Map)['small_text'], 'FLAC · 24-bit / 96 kHz · Riflay');

    presence.dispose();
    await fake.close();
  });

  test('without an artist the state line is just the quality', () async {
    final fake = await FakeDiscord.start();
    final presence = DiscordPresence('1561368591297941655', socketPaths: () => [fake.path]);
    final track = Track.youtube(videoId: 'kJQP7kiw5Fk', title: 'Despacito', artist: '');

    presence.update(track: track, playing: true, position: Duration.zero, quality: 'Opus · 160 kbps');
    await fake.waitForFrames(2);
    expect(((fake.frames[1].$2['args'] as Map)['activity'] as Map)['state'], 'Opus · 160 kbps');

    presence.dispose();
    await fake.close();
  });

  test('when showWhenIdle is true, browsing and idle activities are sent', () async {
    final fake = await FakeDiscord.start();
    final startTime = DateTime(2026, 1, 1, 12, 0);
    final presence = DiscordPresence('1561368591297941655', socketPaths: () => [fake.path])
      ..appStartTimeForTesting = startTime;

    // No track: sends idle browsing activity.
    presence.update(track: null, playing: false, position: Duration.zero, browsingLocation: 'library');
    await fake.waitForFrames(2);
    final a1 = (fake.frames[1].$2['args'] as Map)['activity'] as Map;
    expect(a1['type'], 0);
    expect(a1['status_display_type'], 0);
    expect(a1['details'], 'Exploring library');
    expect(a1.containsKey('state'), isFalse);
    expect((a1['timestamps'] as Map)['start'], startTime.millisecondsSinceEpoch);
    expect((a1['assets'] as Map)['large_image'], 'openmusic');
    expect([for (final b in a1['buttons'] as List) (b as Map)['label']], ['Download Riflay']);

    // Changing location updates the browsing details.
    presence.update(track: null, playing: false, position: Duration.zero, browsingLocation: 'search');
    await fake.waitForFrames(3);
    final a2 = (fake.frames[2].$2['args'] as Map)['activity'] as Map;
    expect(a2['details'], 'Searching for music');

    presence.dispose();
    await fake.close();
  });

  group('options', () {
    final song = Track.youtube(
      videoId: 'v1',
      title: 'Kyapi',
      artist: 'Houshou Marine',
      artworkUrl: 'https://img/c.jpg',
      duration: const Duration(minutes: 3),
    );
    Map<String, dynamic> sent(DiscordOptions o, {bool playing = true}) =>
        (DiscordPresence('id', socketPaths: () => const [])..options = o).activity(
          song,
          position: const Duration(seconds: 30),
          duration: const Duration(minutes: 3),
          playing: playing,
        );

    test('the defaults show everything, as before', () {
      final a = sent(const DiscordOptions());
      expect((a['assets'] as Map)['large_image'], 'https://img/c.jpg');
      expect(a['timestamps'], isNotNull);
      expect(a['status_display_type'], 2);
      expect([for (final b in a['buttons'] as List) b['label']], ['Listen on YouTube Music', 'Download Riflay']);
    });

    test('each option leaves its part out', () {
      expect((sent(const DiscordOptions(cover: false))['assets'] as Map)['large_image'], 'openmusic');
      expect(sent(const DiscordOptions(time: false)).containsKey('timestamps'), isFalse);
      expect(sent(const DiscordOptions(songInList: false))['status_display_type'], 0);
      expect(
        [for (final b in sent(const DiscordOptions(listenButton: false))['buttons'] as List) b['label']],
        ['Download Riflay'],
      );
      expect(sent(const DiscordOptions(listenButton: false, appButton: false))['buttons'], isEmpty);
    });

    test('a paused song stays shown only when asked, with no clock and marked paused', () {
      final a = sent(const DiscordOptions(whilePaused: true), playing: false);
      expect(a.containsKey('timestamps'), isFalse, reason: 'a clock would run on');
      expect((a['assets'] as Map)['small_text'], startsWith('Paused'));
    });

    test('the quality shows for all on the line under the song, short', () {
      Map<String, dynamic> withQuality(DiscordOptions o, String q) =>
          (DiscordPresence('id', socketPaths: () => const [])..options = o).activity(
            Track.youtube(videoId: 'v1', title: 'Kyapi', artist: 'Houshou Marine').copyWith(album: 'Ahoy'),
            position: Duration.zero,
            quality: q,
          );
      expect(
        (withQuality(const DiscordOptions(), 'FLAC · 24-bit / 96 kHz')['assets'] as Map)['large_text'],
        'Ahoy · FLAC 24/96',
      );
      expect(
        (withQuality(const DiscordOptions(), 'Opus · 160 kbps')['assets'] as Map)['large_text'],
        'Ahoy · Opus 160 kbps',
      );
      expect(
        (withQuality(const DiscordOptions(quality: false), 'Opus · 160 kbps')['assets'] as Map)['large_text'],
        'Ahoy',
      );
      expect(DiscordPresence.shortQuality('FLAC · 16-bit / 44.1 kHz'), 'FLAC 16/44.1');
      expect(DiscordPresence.shortQuality('WAV · 32-bit float / 48 kHz'), 'WAV 32-bit float/48');
      expect(DiscordPresence.shortQuality('DSD128'), 'DSD128');
      expect(DiscordPresence.shortQuality('AAC'), 'AAC');
    });

    test('kept as JSON, and an old save without them keeps the defaults', () {
      const o = DiscordOptions(cover: false, whilePaused: true, quality: false, showWhenIdle: false);
      expect(DiscordOptions.fromJson(o.toJson()), o);
      expect(DiscordOptions.fromJson(const {}), const DiscordOptions());
    });
  });
}
