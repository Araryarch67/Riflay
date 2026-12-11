import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import 'language.dart';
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
    this.trackId,
  });

  final bool enabled;
  final int hour;
  final int minute;
  final int fadeInSeconds;

  /// ISO weekdays: 1 = Monday .. 7 = Sunday. Empty means one-shot next occurrence.
  final Set<int> weekdays;

  /// What plays: one song ([trackId], then the library on from it), a playlist, or else the current queue.
  final String? playlistId;
  final String? trackId;

  bool get repeats => weekdays.isNotEmpty;

  MusicAlarmConfig copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    int? fadeInSeconds,
    Set<int>? weekdays,
    String? playlistId,
    String? trackId,
    bool clearPlaylist = false,
    bool clearTrack = false,
  }) => MusicAlarmConfig(
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    fadeInSeconds: fadeInSeconds ?? this.fadeInSeconds,
    weekdays: weekdays ?? this.weekdays,
    playlistId: clearPlaylist ? null : (playlistId ?? this.playlistId),
    trackId: clearTrack ? null : (trackId ?? this.trackId),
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
    if (trackId != null) 'tr': trackId,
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
      trackId: raw['tr'] as String?,
    );
  }
}

/// The wake-up Music Alarm: Riflay's music at a set time, fading in, with a way to stop or snooze it.
///
/// On Android the system rings it (android/.../MusicAlarm.kt): an alarm-clock alarm that survives Doze, the app in
/// the background or closed, and a restart, with an alarm notification carrying Stop and Snooze. Elsewhere a timer
/// in the running app rings it, and the island says it is ringing ([ringing]).
class MusicAlarm extends ChangeNotifier {
  MusicAlarm._();

  static final instance = MusicAlarm._();

  static const _prefsKey = 'alarm.music.v1';
  static const snoozeMinutes = 9;
  static const _native = MethodChannel('riflay/alarm');

  MusicAlarmConfig _config = const MusicAlarmConfig();
  Timer? _timer;
  Timer? _fadeTimer;
  PlayerController? _player;
  Future<void>? _loading;
  bool _ringing = false;
  DateTime? _rangAt;

  /// Android rings through the system; tests can turn it off.
  @visibleForTesting
  static bool? debugNative;
  static bool get _usesNative => debugNative ?? (!kIsWeb && Host.isAndroid);

  MusicAlarmConfig get config => _config;
  DateTime? get nextFire => _config.enabled ? _config.nextTrigger(DateTime.now()) : null;

  /// Playing as an alarm now, until stopped or snoozed.
  bool get ringing => _ringing;

  /// Once at startup, with the app's player: from then on the alarm rings without its page ever opening.
  void attach(PlayerController player) {
    if (identical(_player, player)) return;
    _player = player;
    if (_usesNative) {
      _native.setMethodCallHandler((call) async {
        switch (call.method) {
          case 'fire':
            await _fire();
          case 'stop':
            await stop(fromNotification: true);
          case 'snooze':
            await snooze(fromNotification: true);
        }
      });
      // A ring that came while the app was closed (its notification, or the alarm starting the app).
      _native.invokeMethod<String>('launchAction').then((a) {
        if (a == 'fire') unawaited(_fire());
      }, onError: (Object e) => debugPrint('MusicAlarm.launchAction: $e'));
    }
    unawaited(load());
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
    final turningOn = next.enabled && !_config.enabled;
    _config = next;
    if (turningOn) unawaited(_askNotifications());
    _arm();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
  }

  /// Android 13+: the alarm's Stop and Snooze live in a notification, which needs the permission.
  Future<void> _askNotifications() async {
    if (!_usesNative) return;
    try {
      final android = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.areNotificationsEnabled() != true) await android?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('MusicAlarm notifications: $e');
    }
  }

  /// What plays, in words, for the notification.
  String _soundName() {
    final c = _player;
    if (c == null) return '';
    if (_config.trackId case final id?) {
      final t = c.library.where((t) => t.id == id).firstOrNull;
      if (t != null) return '${t.title} · ${t.artist}';
    }
    if (_config.playlistId case final id?) {
      final pl = c.playlists.where((p) => p.id == id).firstOrNull;
      if (pl != null) return pl.name;
    }
    return tr.musicAlarmCurrentQueue;
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (_player == null) return;
    if (_usesNative) {
      if (!_config.enabled) {
        _native.invokeMethod<void>('cancel').ignore();
        return;
      }
      _native.invokeMethod<void>('schedule', {
        'at': _config.nextTrigger(DateTime.now()).millisecondsSinceEpoch,
        'title': tr.musicAlarmTitle,
        'body': '${_config.formattedTime()} · ${_soundName()}',
        'stop': tr.musicAlarmStop,
        'snooze': tr.musicAlarmSnooze(snoozeMinutes),
        'snoozeMinutes': snoozeMinutes,
      }).ignore();
      return;
    }
    if (!_config.enabled) return;
    final delay = _config.nextTrigger(DateTime.now()).difference(DateTime.now());
    _timer = Timer(delay, _fire);
  }

  /// Rings now ("Try it now" too). Android only calls it for an alarm it set, a snooze included, so it doesn't ask
  /// whether the alarm is still on: a one-off turns itself off on its first ring and may still be snoozed.
  Future<void> ring() => _fire(test: true);

  Future<void> _fire({bool test = false}) async {
    final c = _player;
    if (c == null) return;
    // The same ring twice (the alarm and the app's own start): once. A ring left on (paused from the player
    // instead of stopped) doesn't keep the next one from ringing.
    final now = DateTime.now();
    if (_ringing && _rangAt != null && now.difference(_rangAt!) < const Duration(minutes: 1)) return;
    _ringing = true;
    _rangAt = now;
    notifyListeners();
    try {
      final targetVol = c.volume.clamp(0.2, 1.0);
      final fadeSecs = _config.fadeInSeconds;
      if (fadeSecs > 0 && c.canSetVolume) {
        await c.setVolume(0.05);
      }
      final trackId = _config.trackId;
      final plId = _config.playlistId;
      final song = trackId == null ? -1 : c.library.indexWhere((t) => t.id == trackId);
      final pl = plId == null ? null : c.playlists.where((p) => p.id == plId).firstOrNull;
      if (song >= 0) {
        // The song, then the library on from it: the music doesn't stop before the alarm does.
        await c.playList(c.library, song);
      } else if (pl != null && c.playlistCollection(pl).tracks.isNotEmpty) {
        await c.playList(c.playlistCollection(pl).tracks, 0, from: pl.name);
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
    if (test) return;
    if (!_config.repeats && _config.enabled) {
      await update(_config.copyWith(enabled: false));
    } else {
      _arm();
    }
  }

  /// Android: the app's window over the lock screen, the screen turned on, while the wake screen is up.
  void showOverLock(bool on) {
    if (_usesNative) _native.invokeMethod<void>('overLock', {'on': on}).ignore();
  }

  /// Stops the ringing: the music pauses and the alarm notification goes.
  Future<void> stop({bool fromNotification = false}) async {
    _fadeTimer?.cancel();
    if (_ringing) {
      _ringing = false;
      notifyListeners();
      await _player?.pause();
    }
    if (_usesNative && !fromNotification) _native.invokeMethod<void>('dismiss').ignore();
  }

  /// Stops it for [snoozeMinutes], then it rings again.
  Future<void> snooze({bool fromNotification = false}) async {
    await stop(fromNotification: true);
    if (_usesNative) {
      if (!fromNotification) _native.invokeMethod<void>('snooze').ignore();
    } else {
      _timer?.cancel();
      _timer = Timer(const Duration(minutes: snoozeMinutes), () {
        _fire().whenComplete(_arm);
      });
    }
  }

  @visibleForTesting
  void resetForTest() {
    _timer?.cancel();
    _fadeTimer?.cancel();
    _loading = null;
    _ringing = false;
    _player = null;
    _config = const MusicAlarmConfig();
  }
}
