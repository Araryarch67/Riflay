import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import 'connection.dart';
import 'music_alarm.dart';
import 'play_history.dart';
import 'player_controller.dart';
import 'youtube_audio_source.dart';
import 'youtube_stream.dart';
import 'cache_policy.dart';

/// Get ready for offline (Settings › Sound › Streaming & Bandwidth): on Wi-Fi, the next alarm's songs and the most
/// played ones are downloaded whole into the kept songs, so an alarm rings and a favourite plays with no internet.
/// One song at a time with a pause between, never on mobile data or with Data saver, never while a song is opening,
/// and only up to most of the kept songs' room (the songs played lately aren't pushed out for them).
class OfflinePrep extends ChangeNotifier {
  OfflinePrep._();
  static final instance = OfflinePrep._();

  static const _key = 'offlinePrep.v1';
  static const _lastKey = 'offlinePrep.last';
  static const maxSongs = 30;
  static const every = Duration(hours: 6);

  bool enabled = true;
  bool _running = false;
  PlayerController? _player;

  /// Songs kept by the last run.
  int lastKept = 0;

  Future<void> load() async {
    enabled = (await SharedPreferences.getInstance()).getBool(_key) ?? true;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    enabled = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, value);
    if (value) unawaited(run());
  }

  /// Once at startup: a first run a minute after the app opened, then whenever the internet comes back.
  void attach(PlayerController player) {
    if (Host.isWeb || Host.environment.containsKey('FLUTTER_TEST')) return;
    _player = player;
    unawaited(load().then((_) => Future<void>.delayed(const Duration(minutes: 1))).then((_) => run()));
    Connection.instance.online.addListener(() {
      if (Connection.instance.online.value) unawaited(run());
    });
  }

  /// The songs to have whole, in order: each enabled alarm's song (a playlist alarm's first three), then the most
  /// played songs. YouTube songs only: a file in the library already plays offline.
  static List<String> pick({
    required Iterable<MusicAlarmConfig> alarms,
    required String? Function(String trackId) videoOfTrack,
    required List<String> Function(String playlistId) videosOfPlaylist,
    required Iterable<(SongInfo, int, int)> played,
    int limit = maxSongs,
  }) {
    final out = <String>{};
    for (final a in alarms.where((a) => a.enabled)) {
      if (a.trackId case final t?) {
        if (videoOfTrack(t) case final v?) out.add(v);
      } else if (a.playlistId case final p?) {
        out.addAll(videosOfPlaylist(p).take(3));
      }
    }
    final top = played.where((s) => s.$1.videoId != null && s.$2 >= 2).toList()
      ..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : b.$3.compareTo(a.$3));
    for (final s in top) {
      if (out.length >= limit) break;
      out.add(s.$1.videoId!);
    }
    return out.take(limit).toList();
  }

  bool get _allowed => enabled && !YoutubeStream.saver && !Connection.instance.cellularOnly;

  Future<void> run({bool force = false}) async {
    final c = _player;
    if (c == null || _running || !_allowed || CachePolicy.instance.lowSpace) return;
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.fromMillisecondsSinceEpoch(prefs.getInt(_lastKey) ?? 0);
    if (!force && DateTime.now().difference(last) < every) return;
    _running = true;
    var kept = 0;
    try {
      await PlayHistory.instance.load();
      final ids = pick(
        alarms: MusicAlarm.instance.alarms,
        videoOfTrack: (id) => c.library.where((t) => t.id == id).firstOrNull?.videoId,
        videosOfPlaylist: (id) => [for (final t in c.playlistById(id)?.tracks ?? const []) ?t.videoId],
        played: PlayHistory.instance.songs,
      );
      final room = YoutubeAudioSource.kept.maxBytes * 0.8;
      for (final id in ids) {
        if (!_allowed || YoutubeAudioSource.kept.bytes >= room) break;
        // A song opening has the connection to itself.
        while (c.isBuffering) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        try {
          if (await YoutubeAudioSource.keepWhole(id, yt: c.youtube.client)) kept++;
        } catch (e) {
          debugPrint('Offline prep: $id: $e');
        }
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      await prefs.setInt(_lastKey, DateTime.now().millisecondsSinceEpoch);
    } finally {
      _running = false;
      lastKept = kept;
      notifyListeners();
    }
  }
}
