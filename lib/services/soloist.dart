import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/host.dart';
import 'private_files.dart';

/// Where Soloist stands, for the Spotify page.
enum SoloistStatus {
  /// Turned off, or not set up (no program or key yet).
  off,
  starting,

  /// Running, but no Spotify account yet: choose this device once in a Spotify app (Spotify Connect).
  needsPairing,
  ready,

  /// The build is past its 90 days: download a new one from Spotify.
  expired,
  failed,
}

/// What [SoloistFollower] asks of Soloist (tests answer for it).
abstract class SoloistControl {
  /// The Spotify URI Soloist is on, null before it reports one.
  String? get itemUri;
  bool get playing;

  /// Where Soloist is in [itemUri] now, null before it reports one.
  Duration? get position;
  void play(String uri);
  void resume();
  void pause();
  void seek(Duration to);
}

/// Spotify Soloist: Spotify's own headless player, which Riflay can use for Spotify songs in place of librespot.
/// Each user downloads it from Spotify and makes their own key ([downloadsPage], [keyPage]): Spotify allows
/// neither to be shipped. Riflay starts the program the user chose, with the key, and drives it over its local
/// WebSocket. Its sound goes straight to the system output, so Riflay's effects don't apply to it.
class Soloist extends ChangeNotifier implements SoloistControl {
  Soloist();

  static final instance = Soloist();

  static const downloadsPage = 'https://developer.spotify.com/documentation/soloist/reference/downloads-and-updates';
  static const keyPage = 'https://developer.spotify.com/dashboard/soloist';

  /// Spotify builds it for Windows x64, Apple Silicon Macs and Linux; never phones.
  static bool get supported => Host.isWindows || Host.isMacOS || Host.isLinux;

  static const _file = 'soloist.json';

  bool enabled = false;
  String? program;
  String? _key;
  bool get hasKey => _key?.isNotEmpty ?? false;
  bool get configured => program != null && hasKey;

  SoloistStatus status = SoloistStatus.off;

  /// Why it [SoloistStatus.failed], for the log line under the status.
  String? problem;

  bool get ready => status == SoloistStatus.ready;

  /// The Spotify Connect name to choose in a Spotify app when pairing.
  final String deviceName = 'Riflay (${Platform.localHostname})';

  @override
  String? itemUri;
  @override
  bool playing = false;
  int _anchorMs = 0;
  int _anchorAt = 0;
  double _speed = 0;

  @override
  Duration? get position {
    if (_anchorAt == 0) return null;
    final ms = _anchorMs + (DateTime.now().millisecondsSinceEpoch - _anchorAt) * _speed;
    return Duration(milliseconds: ms.round());
  }

  Process? _process;
  WebSocket? _socket;
  bool _stopping = false;
  Future<void>? _loading;
  Future<void>? _starting;

  Future<void> load() => _loading ??= () async {
    try {
      final f = await PrivateFiles.file(_file);
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map;
      enabled = j['enabled'] == true;
      program = j['program'] as String?;
      _key = j['key'] as String?;
    } catch (e) {
      debugPrint('Soloist: settings not read: $e');
    }
    notifyListeners();
    if (enabled && configured && supported) start().ignore();
  }();

  Future<void> _save() async {
    try {
      await PrivateFiles.write(
        await PrivateFiles.file(_file),
        jsonEncode({'enabled': enabled, 'program': program, 'key': _key}),
        secret: true,
      );
    } catch (e) {
      debugPrint('Soloist: settings not saved: $e');
    }
  }

  /// Changes the setup; Soloist starts (again) when it is on and complete, and stops when turned off.
  Future<void> configure({bool? enabled, String? program, String? key}) async {
    await load();
    final changed = (program != null && program != this.program) || (key != null && key.trim() != _key);
    if (enabled != null) this.enabled = enabled;
    if (program != null) this.program = program;
    if (key != null) _key = key.trim();
    notifyListeners();
    await _save();
    if (!this.enabled || !configured) return stop();
    if (changed || _process == null) {
      await stop();
      await start();
    }
  }

  Future<Directory> _dir(String name) async {
    final d = Directory(p.join((await PrivateFiles.dir()).path, 'soloist', name));
    await d.create(recursive: true);
    return d;
  }

  Future<void> start() => _starting ??= _start().whenComplete(() => _starting = null);

  Future<void> _start() async {
    final program = this.program, key = _key;
    if (!supported || program == null || key == null || key.isEmpty) return;
    _set(SoloistStatus.starting);
    try {
      final data = await _dir('data');
      final cache = await _dir('cache');
      final port = File(p.join(data.path, 'ws.port'));
      // One left running by an earlier Riflay that didn't close properly: use it.
      if (!await _connect(port)) {
        if (await port.exists()) await port.delete();
        _stopping = false;
        final process = await Process.start(program, [
          '--device-name', deviceName,
          '--api-key', key,
          '--data-dir', data.path,
          '--cache-dir', cache.path,
          '--ws', '127.0.0.1:0',
        ]);
        _process = process;
        // Its lines can name the account; not kept.
        process.stdout.drain<void>().ignore();
        process.stderr.drain<void>().ignore();
        process.exitCode.then((code) => _exited(process, code)).ignore();
        final until = DateTime.now().add(const Duration(seconds: 20));
        while (!await _connect(port)) {
          if (_process != process) return; // it exited meanwhile: _exited said why
          if (DateTime.now().isAfter(until)) throw 'no WebSocket';
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
    } catch (e) {
      problem = '$e';
      debugPrint('Soloist not started: $e');
      await stop(status: SoloistStatus.failed);
    }
  }

  /// Opens the WebSocket named in [port]; false when it isn't there (yet).
  Future<bool> _connect(File port) async {
    if (!await port.exists()) return false;
    final n = int.tryParse((await port.readAsString()).trim());
    if (n == null) return false;
    try {
      final socket = await WebSocket.connect('ws://127.0.0.1:$n').timeout(const Duration(seconds: 3));
      _socket = socket;
      socket.listen(_event, onDone: () => _lost(socket), onError: (_) => _lost(socket));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _exited(Process process, int code) {
    if (_process != process) return;
    _process = null;
    if (_stopping) return;
    problem = code == 10 ? null : 'exit $code';
    stop(status: code == 10 ? SoloistStatus.expired : SoloistStatus.failed).ignore();
  }

  void _lost(WebSocket socket) {
    if (_socket != socket) return;
    _socket = null;
    if (!_stopping && _process == null) _set(SoloistStatus.failed);
  }

  @visibleForTesting
  void handle(String frame) => _event(frame);

  void _event(Object? frame) {
    if (frame is! String) return;
    final Map e;
    try {
      e = jsonDecode(frame) as Map;
    } catch (_) {
      return;
    }
    switch (e['type']) {
      case 'auth_state':
        _set(e['logged_in'] == true ? SoloistStatus.ready : SoloistStatus.needsPairing);
      case 'playback_state':
        _status(e['status']);
        _item(e['item']);
        _position(e['position']);
      case 'track_changed':
        _item(e['item']);
      case 'playback_changed':
        _status(e['status']);
      case 'position_sync':
        _position(e['position']);
      case 'error':
        debugPrint('Soloist: ${e['message']}');
    }
    notifyListeners();
  }

  void _status(Object? s) {
    if (s is String) playing = s == 'playing' || s == 'buffering';
  }

  void _item(Object? item) {
    if (item is Map && item['uri'] is String) itemUri = item['uri'] as String;
  }

  void _position(Object? at) {
    if (at is! Map) return;
    _anchorMs = (at['position_ms'] as num?)?.toInt() ?? 0;
    _anchorAt = (at['timestamp_ms'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    _speed = (at['speed'] as num?)?.toDouble() ?? 0;
  }

  void _send(String command, [Map<String, Object?> fields = const {}]) {
    if (!ready) return;
    _socket?.add(jsonEncode({'type': 'command', 'command': command, ...fields}));
  }

  @override
  void play(String uri) {
    itemUri = null;
    _send('play', {'uri': uri});
  }

  @override
  void resume() => _send('play');
  @override
  void pause() => _send('pause');
  @override
  void seek(Duration to) => _send('seek', {'position_ms': to.inMilliseconds});

  /// [level] 0-1, as Riflay's slider.
  void setVolume(double level) => _send('set_volume', {'volume': (level.clamp(0, 1) * 100).round()});

  /// Stops the program Riflay started (and forgets one it found running).
  Future<void> stop({SoloistStatus status = SoloistStatus.off}) async {
    _stopping = true;
    final socket = _socket, process = _process;
    _socket = null;
    _process = null;
    await socket?.close();
    process?.kill();
    itemUri = null;
    playing = false;
    _anchorAt = 0;
    _set(status);
  }

  void _set(SoloistStatus s) {
    if (status == s) return;
    status = s;
    notifyListeners();
  }
}

/// Keeps Soloist playing what Riflay's player plays. A Spotify song Soloist plays sits in Riflay's queue as a
/// silent track of its length ([SoloistAudioSource]), so the queue, next / previous and the songs around it
/// work as for any other; this mirrors that track's song, play / pause and seeks to Soloist, and has the
/// silent track follow Soloist when the two drift apart (Soloist is the one heard).
class SoloistFollower {
  SoloistFollower(this.soloist, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final SoloistControl soloist;
  final DateTime Function() _now;

  String? _loaded;
  bool _wantPlaying = false;
  DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _stoppedStray = false;

  /// How far apart the two may be before the silent track jumps to Soloist.
  static const tolerance = Duration(milliseconds: 1500);

  /// Soloist is given this long to act on a command before its reports count.
  static const settle = Duration(seconds: 2);

  /// One look at Riflay's player: [uri] is the silent track's song (null for any other source). Returns where
  /// the player should jump to follow Soloist, or null.
  Duration? update({required String? uri, required bool playing, required Duration position, bool seeked = false}) {
    final now = _now();
    if (uri == null) {
      if (_loaded != null && _wantPlaying) soloist.pause();
      _loaded = null;
      _wantPlaying = false;
      return null;
    }
    if (uri != _loaded) {
      _loaded = uri;
      _sentAt = now;
      _stoppedStray = false;
      soloist.play(uri);
      if (position > const Duration(seconds: 2)) soloist.seek(position);
      _wantPlaying = true;
      if (!playing) {
        soloist.pause();
        _wantPlaying = false;
      }
      return null;
    }
    if (seeked) {
      soloist.seek(position);
      _sentAt = now;
      return null;
    }
    if (playing != _wantPlaying) {
      playing ? soloist.resume() : soloist.pause();
      _wantPlaying = playing;
      _sentAt = now;
      return null;
    }
    if (now.difference(_sentAt) < settle) return null;
    final on = soloist.itemUri;
    if (on != null && on != uri) {
      // Soloist went on by itself (the song ended there first, then autoplay): only Riflay picks songs.
      if (!_stoppedStray && soloist.playing) soloist.pause();
      _stoppedStray = true;
      return null;
    }
    final there = soloist.position;
    if (!playing || !soloist.playing || on != uri || there == null) return null;
    if ((there - position).abs() <= tolerance) return null;
    _sentAt = now;
    return there;
  }
}
