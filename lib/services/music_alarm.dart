import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'player_controller.dart';

/// Persisted settings for the wake-up Music Alarm (gentle fade-in playback at a scheduled time).
@immutable
class MusicAlarmConfig {
  const MusicAlarmConfig({
    this.enabled = false,
    this.hour = 7,
    this.minute = 0,
    this.fadeInSeconds = 20,
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
    this.playlistId,
  });

  final bool enabled;
  final int hour;
  final int minute;
  final int fadeInSeconds;

  /// ISO weekdays: 1 = Monday .. 7 = Sunday. Empty means one-shot next occurrence.
  final Set<int> weekdays;
  final String? playlistId;

  MusicAlarmConfig copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    int? fadeInSeconds,
    Set<int>? weekdays,
    String? playlistId,
    bool clearPlaylist = false,
  }) => MusicAlarmConfig(
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    fadeInSeconds: fadeInSeconds ?? this.fadeInSeconds,
    weekdays: weekdays ?? this.weekdays,
    playlistId: clearPlaylist ? null : (playlistId ?? this.playlistId),
  );

  /// Computes the next wall-clock [DateTime] after [now] when this alarm should trigger.
  DateTime nextTrigger(DateTime now) {
    var candidate = DateTime(now.year, now.month, now.day, hour, minute);
    if (!candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    if (weekdays.isEmpty) return candidate;
    for (var i = 0; i < 8; i++) {
      if (weekdays.contains(candidate.weekday)) return candidate;
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  String formattedTime() => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'on': enabled,
    'h': hour,
    'm': minute,
    'fade': fadeInSeconds,
    'days': weekdays.toList()..sort(),
    if (playlistId != null) 'pl': playlistId,
  };

  static MusicAlarmConfig fromJson(Object? raw) {
    if (raw is! Map) return const MusicAlarmConfig();
    final days = raw['days'];
    return MusicAlarmConfig(
      enabled: raw['on'] == true,
      hour: ((raw['h'] as num?)?.toInt() ?? 7).clamp(0, 23),
      minute: ((raw['m'] as num?)?.toInt() ?? 0).clamp(0, 59),
      fadeInSeconds: ((raw['fade'] as num?)?.toInt() ?? 20).clamp(0, 120),
      weekdays: days is List
          ? {
              for (final d in days)
                if (d is int && d >= 1 && d <= 7) d,
            }
          : const {1, 2, 3, 4, 5, 6, 7},
      playlistId: raw['pl'] as String?,
    );
  }
}

/// Schedules a wake-up Music Alarm that starts playback with a gentle volume fade-in.
class MusicAlarm extends ChangeNotifier {
  MusicAlarm._();

  static final instance = MusicAlarm._();

  static const _prefsKey = 'alarm.music.v1';

  MusicAlarmConfig _config = const MusicAlarmConfig();
  Timer? _timer;
  Timer? _fadeTimer;
  PlayerController? _player;
  Future<void>? _loading;

  MusicAlarmConfig get config => _config;
  DateTime? get nextFire => _config.enabled ? _config.nextTrigger(DateTime.now()) : null;

  void attach(PlayerController player) {
    _player = player;
    _arm();
  }

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        _config = MusicAlarmConfig.fromJson(jsonDecode(raw));
      } catch (e) {
        debugPrint('MusicAlarm: failed to load config: $e');
      }
    }
    _arm();
    notifyListeners();
  }

  Future<void> update(MusicAlarmConfig next) async {
    _config = next;
    _arm();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (!_config.enabled || _player == null) return;
    final delay = _config.nextTrigger(DateTime.now()).difference(DateTime.now());
    _timer = Timer(delay, _fire);
  }

  Future<void> _fire() async {
    final c = _player;
    if (c == null || !_config.enabled) return;
    try {
      final targetVol = c.volume.clamp(0.2, 1.0);
      final fadeSecs = _config.fadeInSeconds;
      if (fadeSecs > 0 && c.canSetVolume) {
        await c.setVolume(0.05);
      }
      final plId = _config.playlistId;
      if (plId != null) {
        final pl = c.playlists.where((p) => p.id == plId).firstOrNull;
        if (pl != null) {
          final tracks = c.playlistCollection(pl).tracks;
          if (tracks.isNotEmpty) await c.playList(tracks, 0, from: pl.name);
        }
      } else if (c.hasQueue) {
        await c.play();
      } else if (c.library.isNotEmpty) {
        await c.playList(c.library, 0);
      }

      if (fadeSecs > 0 && c.canSetVolume) {
        _fadeTimer?.cancel();
        var step = 0;
        const steps = 20;
        final interval = Duration(milliseconds: (fadeSecs * 1000 ~/ steps).clamp(100, 3000));
        _fadeTimer = Timer.periodic(interval, (t) {
          step++;
          final frac = (step / steps).clamp(0.0, 1.0);
          unawaited(c.setVolume(0.05 + (targetVol - 0.05) * frac));
          if (step >= steps) t.cancel();
        });
      }
    } catch (e) {
      debugPrint('MusicAlarm._fire: $e');
    }
    if (_config.weekdays.isEmpty) {
      await update(_config.copyWith(enabled: false));
    } else {
      _arm();
    }
  }

  @visibleForTesting
  void resetForTest() {
    _timer?.cancel();
    _fadeTimer?.cancel();
    _loading = null;
    _config = const MusicAlarmConfig();
  }
}
