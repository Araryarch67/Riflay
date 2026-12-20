import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_output.dart';
import 'connection.dart';
import 'youtube_stream.dart';

/// How much music is fetched ahead and kept, by network.
enum CacheMode {
  /// Wi-Fi or cable: songs kept whole, the ones around this one got ready.
  full,

  /// Mobile data: this song and (by [CachePolicy.cellularSongs]) the next only, nothing kept after.
  cellular,

  /// Data saver: this song only.
  saver,
}

/// Decides what music is fetched ahead and kept: everything the cache allows on Wi-Fi, only what is about to play
/// on mobile data, and nothing kept once the phone has less than [minFreeMb] free.
class CachePolicy extends ChangeNotifier {
  CachePolicy._();

  static final instance = CachePolicy._();

  static const _cellularKey = 'cache.cellularSongs';
  static const _minFreeKey = 'cache.minFreeMb';
  static const _keepDaysKey = 'cache.keepDays';

  /// Songs held on mobile data: 1 (this one) or 2 (this one and the next).
  int cellularSongs = 2;

  /// Space to leave free on the phone, in MB: below it nothing more is kept and the oldest kept songs go.
  int minFreeMb = 1024;

  /// Kept songs not played for this many days go; 0 keeps them with no limit (the default).
  int keepDays = 0;

  /// How long a kept song stays unplayed before it goes, or null (no limit).
  Duration? get maxAge => keepDays > 0 ? Duration(days: keepDays) : null;

  /// When a song last played at [used] goes, or null (no limit).
  DateTime? expiresAt(DateTime used) => maxAge == null ? null : used.add(maxAge!);

  /// Lets the kept songs past [maxAge] go (main frees them from both places songs are kept).
  Future<void> Function(Duration maxAge)? onExpire;

  /// Lets the songs past [maxAge] go: at start, when the limit changes, and every hour while there is one (the app
  /// runs for days).
  Future<void> expire() async {
    _hourly?.cancel();
    _hourly = null;
    final age = maxAge;
    if (age == null) return;
    _hourly = Timer.periodic(const Duration(hours: 1), (_) => onExpire?.call(age).ignore());
    await onExpire?.call(age);
  }

  Timer? _hourly;

  Future<void> setKeepDays(int days) async {
    keepDays = days;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(_keepDaysKey, days);
    await expire();
  }

  /// Free space last read (null where it can't be: off Android, or not read yet).
  int? freeBytes;

  /// The mode for the network now. [cellular] and [saver] stand in for the live state (tests).
  static CacheMode modeFor({required bool cellular, required bool saver}) =>
      saver ? CacheMode.saver : (cellular ? CacheMode.cellular : CacheMode.full);

  CacheMode get mode => modeFor(cellular: Connection.instance.cellularOnly, saver: YoutubeStream.saver);

  /// Less than [minFreeMb] left on the phone.
  bool get lowSpace => freeBytes != null && freeBytes! < minFreeMb << 20;

  /// Songs downloaded whole are kept for next time (Wi-Fi only, and only with room to spare).
  bool get keepsSongs => mode == CacheMode.full && !lowSpace;

  /// Songs after this one fetched ahead: 2 on Wi-Fi, [cellularSongs] − 1 on mobile data, none with Data saver.
  int get songsAhead => switch (mode) {
    CacheMode.full => 2,
    CacheMode.cellular => cellularSongs - 1,
    CacheMode.saver => 0,
  };

  /// The song before this one stays ready (Previous plays at once): Wi-Fi only.
  bool get keepsPrevious => mode == CacheMode.full;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    cellularSongs = (prefs.getInt(_cellularKey) ?? 2).clamp(1, 2);
    minFreeMb = prefs.getInt(_minFreeKey) ?? 1024;
    keepDays = prefs.getInt(_keepDaysKey) ?? 0;
    notifyListeners();
    await expire();
    await refreshFree();
  }

  Future<void> setCellularSongs(int n) async {
    cellularSongs = n.clamp(1, 2);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(_cellularKey, cellularSongs);
  }

  Future<void> setMinFreeMb(int mb) async {
    minFreeMb = mb;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(_minFreeKey, mb);
    await refreshFree(force: true);
  }

  DateTime? _readAt;

  /// Called when space runs low, with how many bytes should be freed (main frees kept songs).
  Future<void> Function(int bytes)? onLowSpace;

  /// Reads the free space again (at most once a minute unless [force]d), and frees kept songs when it is low.
  Future<void> refreshFree({bool force = false}) async {
    final now = DateTime.now();
    if (!force && _readAt != null && now.difference(_readAt!) < const Duration(minutes: 1)) return;
    _readAt = now;
    final free = await AndroidOutput.freeBytes();
    if (free == null) return;
    freeBytes = free;
    notifyListeners();
    if (lowSpace) await onLowSpace?.call((minFreeMb << 20) - free);
  }

  @visibleForTesting
  void resetForTest() {
    cellularSongs = 2;
    minFreeMb = 1024;
    keepDays = 0;
    onExpire = null;
    _hourly?.cancel();
    _hourly = null;
    freeBytes = null;
    _readAt = null;
    onLowSpace = null;
  }
}
