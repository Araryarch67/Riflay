import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:timezone/timezone.dart' as tz;

import '../platform/host.dart';
import 'download_notifications.dart';
import 'language.dart';
import 'player_controller.dart';

/// One wake-up Music Alarm: when it rings, on which days (or once), what plays and how it fades in.
@immutable
class MusicAlarmConfig {
  const MusicAlarmConfig({
    this.id = '',
    this.label = '',
    this.enabled = false,
    this.hour = 7,
    this.minute = 0,
    this.fadeInSeconds = 20,
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
    this.playlistId,
    this.trackId,
    this.challenge = false,
  });

  final String id;

  /// The owner's name for it ("Gym"), or empty.
  final String label;
  final bool enabled;
  final int hour;
  final int minute;
  final int fadeInSeconds;

  /// ISO weekdays: 1 = Monday .. 7 = Sunday. Empty means one-shot next occurrence.
  final Set<int> weekdays;

  /// What plays: one song ([trackId], then the library on from it), a playlist, or else the current queue.
  final String? playlistId;
  final String? trackId;

  /// Stopped only by solving two sums on the wake screen: its notification has no Stop, and a pause elsewhere plays
  /// on. Snooze still takes one tap.
  final bool challenge;

  bool get repeats => weekdays.isNotEmpty;

  MusicAlarmConfig copyWith({
    String? id,
    String? label,
    bool? enabled,
    int? hour,
    int? minute,
    int? fadeInSeconds,
    Set<int>? weekdays,
    String? playlistId,
    String? trackId,
    bool? challenge,
    bool clearPlaylist = false,
    bool clearTrack = false,
  }) => MusicAlarmConfig(
    id: id ?? this.id,
    label: label ?? this.label,
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    fadeInSeconds: fadeInSeconds ?? this.fadeInSeconds,
    weekdays: weekdays ?? this.weekdays,
    playlistId: clearPlaylist ? null : (playlistId ?? this.playlistId),
    trackId: clearTrack ? null : (trackId ?? this.trackId),
    challenge: challenge ?? this.challenge,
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
    'id': id,
    if (label.isNotEmpty) 'label': label,
    'on': enabled,
    'h': hour,
    'm': minute,
    'fade': fadeInSeconds,
    'days': weekdays.toList()..sort(),
    if (playlistId != null) 'pl': playlistId,
    if (trackId != null) 'tr': trackId,
    if (challenge) 'ch': true,
  };

  static MusicAlarmConfig fromJson(Object? raw) {
    if (raw is! Map) return const MusicAlarmConfig();
    final days = raw['days'];
    final label = raw['label'];
    return MusicAlarmConfig(
      id: raw['id'] as String? ?? '',
      label: label is String ? label : '',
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
      challenge: raw['ch'] == true,
    );
  }
}

/// The wake-up Music Alarms: Riflay's music at set times, fading in, with a way to stop or snooze it. As many as the
/// owner likes, each with its own time, days, music and switch, as a clock app's.
///
/// On Android the system rings them (android/.../MusicAlarm.kt): it is handed the rings of the next two weeks and
/// sets the soonest as an alarm-clock alarm, which survives Doze, the app in the background or closed, and a
/// restart, and sets the next one itself once it rang. Elsewhere a timer in the running app rings them, and the
/// island says one is ringing ([ringing]).
class MusicAlarm extends ChangeNotifier {
  MusicAlarm._();

  static final instance = MusicAlarm._();

  static const _prefsKey = 'alarm.music.v2';
  static const _oldPrefsKey = 'alarm.music.v1';
  static const _lastKey = 'alarm.music.last';

  /// When the rings were last handed to the system's notifications (iPhone, Mac): a one-off due since then rang
  /// with the app closed.
  static const _armedKey = 'alarm.music.armedAt';

  /// iPhone and Mac: the app may be closed at the alarm's time, so each ring is also a scheduled notification, its
  /// tap opening the app to play the music. Ids from here up.
  static const _noteBase = 7400;

  /// At most this many: iOS keeps 64 pending notifications for the whole app.
  static const _noteMax = 24;

  @visibleForTesting
  static bool? debugNotes;
  static bool get _usesNotes => debugNotes ?? (!kIsWeb && (Host.isIOS || Host.isMacOS));
  static const snoozeMinutes = 9;

  /// How long before a ring Android says it's coming, with a way to skip it (awake already).
  static const headsUpMinutes = 10;
  static const _native = MethodChannel('riflay/alarm');

  /// How far ahead Android is handed rings: long enough to outlast the app not being opened for a while.
  static const _ahead = Duration(days: 14);

  List<MusicAlarmConfig> _alarms = const [];
  Timer? _timer;
  Timer? _fadeTimer;

  /// The player's own volume before a fade-in turned it down to 5%: it comes back when the alarm stops, or a ring
  /// stopped mid-fade left the app's volume (saved) at the fade's level.
  double? _levelBefore;
  PlayerController? _player;
  Future<void>? _loading;
  bool _ringing = false;
  DateTime? _rangAt;

  /// The alarm that rang last: what a snooze rings again, and what the island and wake screen name.
  String? _lastId;

  /// Android rings through the system; tests can turn it off.
  @visibleForTesting
  static bool? debugNative;
  static bool get _usesNative => debugNative ?? (!kIsWeb && Host.isAndroid);

  /// Every alarm, earliest in the day first.
  List<MusicAlarmConfig> get alarms => _alarms;

  MusicAlarmConfig? byId(String id) => _alarms.where((a) => a.id == id).firstOrNull;

  /// The alarm ringing now, or that rang last.
  MusicAlarmConfig? get ringingAlarm => _lastId == null ? null : byId(_lastId!);

  /// When the next alarm rings, if any is on.
  DateTime? get nextFire => _next(DateTime.now())?.$2;

  /// Playing as an alarm now, until stopped or snoozed.
  bool get ringing => _ringing;

  (MusicAlarmConfig, DateTime)? _next(DateTime now) {
    (MusicAlarmConfig, DateTime)? best;
    for (final a in _alarms) {
      if (!a.enabled) continue;
      final at = a.nextTrigger(now);
      if (best == null || at.isBefore(best.$2)) best = (a, at);
    }
    return best;
  }

  /// A new alarm, off until saved; its time the next whole hour.
  MusicAlarmConfig create() {
    final r = Random.secure();
    final id = [for (var i = 0; i < 10; i++) r.nextInt(36).toRadixString(36)].join();
    return MusicAlarmConfig(id: id, hour: (DateTime.now().hour + 1) % 24);
  }

  /// Once at startup, with the app's player: from then on the alarms ring without their page ever opening.
  ///
  /// [ready] is the library being read: an alarm that started the app waits for it (and for the alarms), or it
  /// had nothing to play and rang in silence.
  void attach(PlayerController player, {Future<void>? ready}) {
    if (identical(_player, player)) return;
    _player = player;
    _libraryReady = ready;
    if (_usesNative) {
      _native.setMethodCallHandler((call) async {
        switch (call.method) {
          case 'fire':
            await _fire();
          case 'stop':
            await stop(fromNotification: true);
          case 'snooze':
            await snooze(fromNotification: true);
          case 'skip':
            await _applySkips();
        }
      });
      // A ring that came while the app was closed (its notification, or the alarm starting the app).
      _native.invokeMethod<String>('launchAction').then((a) {
        if (a == 'fire') unawaited(_fire());
      }, onError: (Object e) => debugPrint('MusicAlarm.launchAction: $e'));
    }
    if (_usesNotes) DownloadNotifications.registerRingAlarm(() => unawaited(fromNote()));
    unawaited(load());
  }

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        _alarms = _sorted([for (final a in jsonDecode(raw) as List) MusicAlarmConfig.fromJson(a)]);
      } else if (prefs.getString(_oldPrefsKey) case final old?) {
        // The one alarm there was before there could be several.
        _alarms = [MusicAlarmConfig.fromJson(jsonDecode(old)).copyWith(id: create().id)];
      }
    } catch (e) {
      debugPrint('MusicAlarm: failed to load alarms: $e');
    }
    _lastId = prefs.getString(_lastKey);
    await _rangWhileClosed(prefs, DateTime.now());
    _arm();
    notifyListeners();
    // A ring skipped from its heads-up while the app was closed.
    await _applySkips();
  }

  /// A one-off whose time came while the app was closed (its notification rang) is done: off, not ringing tomorrow.
  Future<void> _rangWhileClosed(SharedPreferences prefs, DateTime now) async {
    if (!_usesNotes) return;
    final ms = prefs.getInt(_armedKey);
    if (ms == null) return;
    final armed = DateTime.fromMillisecondsSinceEpoch(ms);
    final done = [
      for (final a in _alarms)
        if (a.enabled && !a.repeats && a.nextTrigger(armed).isBefore(now)) a.copyWith(enabled: false),
    ];
    if (done.isEmpty) return;
    _alarms = _sorted([for (final a in _alarms) done.where((d) => d.id == a.id).firstOrNull ?? a]);
    await prefs.setString(_prefsKey, jsonEncode([for (final a in _alarms) a.toJson()]));
  }

  /// A tap on an alarm's notification: the music, if an alarm's time is now or just passed. A tap hours later only
  /// opens the app.
  Future<void> fromNote() async {
    await load();
    final now = DateTime.now();
    final due = _alarms.any(
      (a) => !a.nextTrigger(now.subtract(const Duration(minutes: 30))).isAfter(now.add(const Duration(seconds: 30))),
    );
    if (due) await _fire();
  }

  /// The next rings as notifications (iPhone, Mac), the old ones gone.
  Future<void> _scheduleNotes(List<(MusicAlarmConfig, DateTime)> rings) async {
    try {
      final plugin = await DownloadNotifications.sharedPlugin();
      if (plugin == null) return;
      for (var i = 0; i < _noteMax; i++) {
        await plugin.cancel(id: _noteBase + i);
      }
      // In front, the app rings itself: the notification only sounds when it's away.
      const darwin = DarwinNotificationDetails(
        presentAlert: false,
        presentBanner: false,
        presentList: true,
        presentSound: false,
        interruptionLevel: InterruptionLevel.timeSensitive,
      );
      for (final (i, (a, at)) in rings.take(_noteMax).indexed) {
        await plugin.zonedSchedule(
          id: _noteBase + i,
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          title: [a.formattedTime(), if (a.label.isNotEmpty) a.label].join(' · '),
          body: _soundName(a),
          notificationDetails: const NotificationDetails(iOS: darwin, macOS: darwin),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: musicAlarmPayload,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_armedKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('MusicAlarm notifications not scheduled: $e');
    }
  }

  /// A one-off whose ring was skipped from the heads-up is done, as if it had rung: off. (A repeating one rings on
  /// its next day; Android left the skipped ring out itself.)
  Future<void> _applySkips() async {
    if (!_usesNative) return;
    final List<Object?> skipped;
    try {
      skipped = await _native.invokeMethod<List<Object?>>('skipped') ?? const [];
    } catch (e) {
      return debugPrint('MusicAlarm.skipped: $e');
    }
    for (final ms in skipped.whereType<int>()) {
      final t = DateTime.fromMillisecondsSinceEpoch(ms);
      for (final a in List.of(_alarms)) {
        if (a.enabled && !a.repeats && a.nextTrigger(t.subtract(const Duration(minutes: 1))) == t) {
          await save(a.copyWith(enabled: false));
        }
      }
    }
  }

  static List<MusicAlarmConfig> _sorted(List<MusicAlarmConfig> list) =>
      list..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));

  /// Adds [alarm], or replaces the one with its id.
  Future<void> save(MusicAlarmConfig alarm) async {
    final was = byId(alarm.id);
    if (alarm.enabled && was?.enabled != true) unawaited(_askNotifications());
    _alarms = _sorted([
      for (final a in _alarms)
        if (a.id != alarm.id) a,
      alarm,
    ]);
    await _changed();
  }

  Future<void> remove(String id) async {
    _alarms = [
      for (final a in _alarms)
        if (a.id != id) a,
    ];
    await _changed();
  }

  Future<void> _changed() async {
    _arm();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode([for (final a in _alarms) a.toJson()]));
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

  /// What [a] plays, in words, for the notification.
  String _soundName(MusicAlarmConfig a) {
    final c = _player;
    if (c == null) return '';
    if (a.trackId case final id?) {
      final t = c.library.where((t) => t.id == id).firstOrNull;
      if (t != null) return '${t.title} · ${t.artist}';
    }
    if (a.playlistId case final id?) {
      final pl = c.playlists.where((p) => p.id == id).firstOrNull;
      if (pl != null) return pl.name;
    }
    return tr.musicAlarmCurrentQueue;
  }

  /// Every ring of every alarm that's on, from [now] to [_ahead] later, soonest first.
  List<(MusicAlarmConfig, DateTime)> _rings(DateTime now) {
    final until = now.add(_ahead);
    final rings = <(MusicAlarmConfig, DateTime)>[];
    for (final a in _alarms) {
      if (!a.enabled) continue;
      var at = a.nextTrigger(now);
      while (!at.isAfter(until)) {
        rings.add((a, at));
        if (!a.repeats) break;
        at = a.nextTrigger(at);
      }
    }
    return rings..sort((x, y) => x.$2.compareTo(y.$2));
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (_player == null) return;
    final now = DateTime.now();
    if (_usesNative) {
      final rings = _rings(now).take(64).toList();
      if (rings.isEmpty) {
        _native.invokeMethod<void>('cancel').ignore();
        return;
      }
      String body(MusicAlarmConfig a) =>
          [a.formattedTime(), if (a.label.isNotEmpty) a.label, _soundName(a)].join(' · ');
      _native.invokeMethod<void>('schedule', {
        'at': rings.first.$2.millisecondsSinceEpoch,
        'body': body(rings.first.$1),
        // The rest for Android to set one after another itself, should the app not be opened in between.
        'times': [for (final r in rings) r.$2.millisecondsSinceEpoch],
        'bodies': [for (final r in rings) body(r.$1)],
        'challenges': [for (final r in rings) r.$1.challenge],
        'title': tr.musicAlarmTitle,
        'stop': tr.musicAlarmStop,
        'snooze': tr.musicAlarmSnooze(snoozeMinutes),
        'snoozeMinutes': snoozeMinutes,
        'soonTitle': tr.musicAlarmSoon(headsUpMinutes),
        'skip': tr.musicAlarmSkip,
        'soonMinutes': headsUpMinutes,
      }).ignore();
      return;
    }
    if (_usesNotes) unawaited(_scheduleNotes(_rings(now)));
    final next = _next(now);
    if (next == null) return;
    // The wall clock, looked at every few seconds: one long timer doesn't count the time the computer slept, and
    // rang that much late.
    final at = next.$2;
    _timer = Timer.periodic(const Duration(seconds: 5), (t) {
      if (DateTime.now().isBefore(at)) return;
      t.cancel();
      // Asleep through it by more than a few minutes: too late to wake anyone, the next one is set instead.
      DateTime.now().difference(at) > const Duration(minutes: 5) ? _arm() : _fire();
    });
  }

  /// The alarm whose time just came (within a few minutes, a late ring included), or else the one that rang last
  /// (a snooze), or else the first.
  MusicAlarmConfig? _due(DateTime now) {
    (MusicAlarmConfig, DateTime)? best;
    for (final a in _alarms) {
      if (!a.enabled) continue;
      final at = a.nextTrigger(now.subtract(const Duration(minutes: 5)));
      if (at.isAfter(now.add(const Duration(seconds: 30)))) continue;
      if (best == null || at.isAfter(best.$2)) best = (a, at);
    }
    return best?.$1 ?? ringingAlarm ?? _alarms.firstOrNull;
  }

  /// Rings [id] now ("Try it now"), or the alarm whose time it is.
  Future<void> ring([String? id]) => _fire(id: id, test: true);

  Future<void>? _libraryReady;

  Future<void> _fire({String? id, bool test = false}) async {
    final c = _player;
    if (c == null) return;
    await load();
    try {
      await _libraryReady;
    } catch (_) {}
    // The same ring twice (the alarm and the app's own start): once. A ring left on (paused from the player
    // instead of stopped) doesn't keep the next one from ringing.
    final now = DateTime.now();
    if (_ringing && _rangAt != null && now.difference(_rangAt!) < const Duration(minutes: 1)) return;
    final alarm = (id == null ? null : byId(id)) ?? _due(now) ?? const MusicAlarmConfig();
    _ringing = true;
    _rangAt = now;
    _lastId = alarm.id.isEmpty ? null : alarm.id;
    notifyListeners();
    if (_lastId case final last?) {
      unawaited(SharedPreferences.getInstance().then((p) => p.setString(_lastKey, last)));
    }
    // Android: rings at the phone's alarm volume, not the media volume (MusicAlarm.kt).
    if (_usesNative) _native.invokeMethod<void>('alarmVolume', {'on': true}).ignore();
    try {
      final targetVol = c.volume.clamp(0.2, 1.0);
      final fadeSecs = alarm.fadeInSeconds;
      if (fadeSecs > 0 && c.canSetVolume) {
        _levelBefore ??= c.volume;
        await c.setVolume(0.05);
      }
      final trackId = alarm.trackId;
      final plId = alarm.playlistId;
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

      _stopOnPause(c);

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
    // A one-off turns itself off once it rang (it may still be snoozed).
    if (!alarm.repeats && alarm.enabled && byId(alarm.id) != null) {
      await save(alarm.copyWith(enabled: false));
    } else {
      _arm();
    }
  }

  /// Paused from the player or its notification while ringing: that stops the alarm too, so the media volume the
  /// ring raised goes back (only [stop] did that, and a ring paused there kept the phone at the alarm's level).
  void _stopOnPause(PlayerController c) {
    var heard = false;
    void watch() {
      if (!_ringing) return c.removeListener(watch);
      // A song still opening, being tried again or moving to the next one isn't a pause.
      if (c.player.playing || c.isBuffering) {
        heard = true;
      } else if (heard && (ringingAlarm?.challenge ?? false)) {
        // Only the wake screen's sums stop this one.
        c.play().ignore();
      } else if (heard) {
        c.removeListener(watch);
        stop().ignore();
      }
    }

    c.addListener(watch);
  }

  /// Android: the app's window over the lock screen, the screen turned on, while the wake screen is up.
  void showOverLock(bool on) {
    if (_usesNative) _native.invokeMethod<void>('overLock', {'on': on}).ignore();
  }

  /// Stops the ringing: the music pauses and the alarm notification goes.
  Future<void> stop({bool fromNotification = false}) async {
    _fadeTimer?.cancel();
    if (_usesNative) _native.invokeMethod<void>('alarmVolume', {'on': false}).ignore();
    if (_ringing) {
      _ringing = false;
      notifyListeners();
      await _player?.pause();
    }
    if (_levelBefore case final level?) {
      _levelBefore = null;
      await _player?.setVolume(level);
    }
    if (_usesNative && !fromNotification) _native.invokeMethod<void>('dismiss').ignore();
  }

  /// Stops it for [snoozeMinutes], then the same alarm rings again.
  Future<void> snooze({bool fromNotification = false}) async {
    await stop(fromNotification: true);
    if (_usesNative) {
      if (!fromNotification) _native.invokeMethod<void>('snooze').ignore();
    } else {
      final id = _lastId;
      _timer?.cancel();
      _timer = Timer(const Duration(minutes: snoozeMinutes), () {
        _fire(id: id).whenComplete(_arm);
      });
    }
  }

  @visibleForTesting
  void resetForTest() {
    _timer?.cancel();
    _fadeTimer?.cancel();
    _levelBefore = null;
    _loading = null;
    _ringing = false;
    _player = null;
    _libraryReady = null;
    _alarms = const [];
    _lastId = null;
  }
}
