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

  /// Songs held on mobile data: 1 (this one) or 2 (this one and the next).
  int cellularSongs = 2;

  /// Space to leave free on the phone, in MB: below it nothing more is kept and the oldest kept songs go.
  int minFreeMb = 1024;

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
    notifyListeners();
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
    freeBytes = null;
    _readAt = null;
    onLowSpace = null;
  }
}
