import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'blend_session.dart';
import 'listen_together/internet.dart';
import 'listening_stats.dart';
import 'play_history.dart';

/// Songs in a saved Blend each day, like Spotify's.
const blendDailySize = 50;

/// Source id of "your taste": the songs played most lately, instead of a picked playlist.
const blendTasteSourceId = 'taste:recent';

/// Days since the epoch in local time: a saved Blend's seed, so its songs change once a day.
int blendDay(DateTime now) =>
    DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

/// The streamed songs played most in the last 90 days (all time when that is too few), most played first.
List<Track> tasteTracks(PlayHistory h, {DateTime? now}) {
  now ??= DateTime.now();
  List<Track> since(int? fromSec) {
    final plays = [
      for (var i = 0; i < h.length; i++)
        if (fromSec == null || h.atSec(i) >= fromSec)
          if (h.songInfo(h.songIndex(i)).videoId != null) (h.atSec(i), h.songInfo(h.songIndex(i)), h.heardSec(i)),
    ];
    final stats = ListeningStats.fromPlays(plays, StatsPeriod.allTime, now: now!, top: maxBlendShareTracks);
    return [for (final s in stats.topSongs) s.sample.toTrack()];
  }

  final recent = since(now.subtract(const Duration(days: 90)).millisecondsSinceEpoch ~/ 1000);
  return recent.length >= 20 ? recent : since(null);
}

/// A Blend kept in the Library: both sides' songs, re-mixed every day and swapped again on "Sync".
class SavedBlend {
  const SavedBlend({
    required this.id,
    required this.mine,
    required this.partner,
    required this.mySources,
    required this.mode,
    required this.syncedAt,
    this.refreshedDay = 0,
    this.pair,
    this.partnerAt = 0,
    this.autoDay = 0,
  });

  final String id;
  final BlendPlaylistPayload mine;
  final BlendPlaylistPayload partner;

  /// Ids of the sources [mine] came from, so the day's Blend can follow what you play now.
  final List<String> mySources;
  final BlendMode mode;

  /// When the songs were last swapped with the friend.
  final DateTime syncedAt;

  /// The [blendDay] [mine] was last read again from [mySources].
  final int refreshedDay;

  /// What lets this Blend update itself with the friend; null when they swapped from an older version.
  final BlendPair? pair;

  /// When (ms) the friend left the songs in [partner] on the broker; an older message is never taken.
  final int partnerAt;

  /// The [blendDay] of the last automatic sync.
  final int autoDay;

  String get partnerName => partner.userName;

  /// Today's Blend: the first [blendDailySize] songs of a sequence seeded by the day.
  BlendResult today(DateTime now, {BlendMode? mode, int shuffle = 0}) => BlendEngine.compute(
    mine: mine,
    partner: partner,
    mode: mode ?? this.mode,
    seed: blendDay(now) * 31 + shuffle,
    limit: blendDailySize,
    jitter: 24,
  );

  SavedBlend copyWith({
    BlendPlaylistPayload? mine,
    BlendPlaylistPayload? partner,
    BlendMode? mode,
    DateTime? syncedAt,
    int? refreshedDay,
    int? partnerAt,
    int? autoDay,
  }) => SavedBlend(
    id: id,
    mine: mine ?? this.mine,
    partner: partner ?? this.partner,
    mySources: mySources,
    mode: mode ?? this.mode,
    syncedAt: syncedAt ?? this.syncedAt,
    refreshedDay: refreshedDay ?? this.refreshedDay,
    pair: pair,
    partnerAt: partnerAt ?? this.partnerAt,
    autoDay: autoDay ?? this.autoDay,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'mine': mine.toJson(),
    'partner': partner.toJson(),
    'sources': mySources,
    'mode': mode.name,
    'synced': syncedAt.millisecondsSinceEpoch,
    'day': refreshedDay,
    'pair': ?pair?.toJson(),
    'partnerAt': partnerAt,
    'autoDay': autoDay,
  };

  static SavedBlend? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['id'];
    final mine = BlendPlaylistPayload.fromJson(raw['mine']);
    final partner = BlendPlaylistPayload.fromJson(raw['partner']);
    final synced = raw['synced'];
    if (id is! String || mine == null || partner == null || synced is! int) return null;
    final sources = raw['sources'];
    return SavedBlend(
      id: id,
      mine: mine,
      partner: partner,
      mySources: [
        if (sources is List)
          for (final s in sources)
            if (s is String) s,
      ],
      mode: BlendMode.values.asNameMap()[raw['mode']] ?? BlendMode.smart,
      syncedAt: DateTime.fromMillisecondsSinceEpoch(synced),
      refreshedDay: raw['day'] is int ? raw['day'] as int : 0,
      pair: BlendPair.fromJson(raw['pair']),
      partnerAt: raw['partnerAt'] is int ? raw['partnerAt'] as int : 0,
      autoDay: raw['autoDay'] is int ? raw['autoDay'] as int : 0,
    );
  }
}

/// A pair's key and the two topics: each side leaves its songs on its own one, retained, for the other to read.
(Uint8List key, String mine, String theirs) _pairTopics(BlendPair p) {
  final keys = InternetRoomKeys.fromSecret(
    base64Url.decode(p.secret),
    label: 'riflay-blend-pair-v1',
    base: 'riflay/bp1',
  );
  return (keys.key, keys.topic(p.host ? 'h' : 'g'), keys.topic(p.host ? 'g' : 'h'));
}

/// The friend's songs in [data] (a retained message from [topic]), with when they left them; null unless it is
/// genuine and newer than [partnerAt], so a stale message replayed by the broker can't roll the Blend back.
@visibleForTesting
(BlendPlaylistPayload, int)? readPairMessage(
  Uint8List key,
  String topic,
  Uint8List data, {
  required int partnerAt,
  required int nowMs,
}) {
  final m = InternetCrypto.decrypt(key, topic, data, nowMs: nowMs, maxSkew: null);
  if (m == null) return null;
  try {
    final j = jsonDecode(m.message);
    if (j is! Map<String, dynamic>) return null;
    final at = j['at'];
    if (at is! int || at <= partnerAt || at > nowMs + Duration.millisecondsPerDay) return null;
    final payload = BlendPlaylistPayload.fromJson(j['p']);
    return payload == null ? null : (payload, at);
  } catch (_) {
    return null;
  }
}

/// The message [mine] leaves on the pair's broker.
@visibleForTesting
Uint8List pairMessage(Uint8List key, String topic, BlendPlaylistPayload mine, int nowMs) =>
    InternetCrypto.encrypt(key, topic, jsonEncode({'at': nowMs, 'p': mine.toJson()}), nowMs: nowMs);

/// Leaves [mine] on the broker for the friend and reads what they left there: their newer songs, or null.
Future<(BlendPlaylistPayload, int)?> _exchangeWithPair(
  BlendPair pair,
  BlendPlaylistPayload mine, {
  required int partnerAt,
}) async {
  final (key, mineTopic, theirsTopic) = _pairTopics(pair);
  final link = await InternetLink.open(internetBrokers[pair.broker]);
  StreamSubscription<(String, Uint8List)>? sub;
  try {
    final got = Completer<Uint8List>();
    sub = link.messages.stream.listen((e) {
      if (e.$1 == theirsTopic && e.$2.isNotEmpty && !got.isCompleted) got.complete(e.$2);
    });
    link.subscribe(theirsTopic);
    final now = DateTime.now().millisecondsSinceEpoch;
    link.publish(mineTopic, pairMessage(key, mineTopic, mine, now), retain: true);
    // The broker sends a retained message right after subscribing; none in time means the friend left nothing yet.
    final data = await got.future.timeout(const Duration(seconds: 6), onTimeout: () => Uint8List(0));
    return readPairMessage(key, theirsTopic, data, partnerAt: partnerAt, nowMs: now);
  } finally {
    await sub?.cancel();
    await link.close();
  }
}

/// Takes this device's songs off the pair's broker (a removed or replaced Blend).
Future<void> _clearPair(BlendPair pair) async {
  try {
    final (_, mineTopic, _) = _pairTopics(pair);
    final link = await InternetLink.open(internetBrokers[pair.broker]);
    link.publish(mineTopic, Uint8List(0), retain: true);
    await link.close();
  } catch (e) {
    debugPrint('SavedBlends: clearing pair: $e');
  }
}

/// The Blends kept on this device. Each side's songs also wait, encrypted, on a broker for the other side to read,
/// so a Blend updates itself when both open Riflay.
class SavedBlends extends ChangeNotifier {
  SavedBlends._();

  static final instance = SavedBlends._();

  static const _prefsKey = 'blends.saved.v1';

  final List<SavedBlend> _items = [];
  Future<void>? _loading;

  List<SavedBlend> get all => List.unmodifiable(_items);

  SavedBlend? byId(String id) => _items.where((b) => b.id == id).firstOrNull;

  /// The Blend kept with [partnerName], which a new swap with them updates instead of adding another.
  SavedBlend? withPartner(String partnerName) {
    final key = partnerName.trim().toLowerCase();
    return _items.where((b) => b.partnerName.trim().toLowerCase() == key).firstOrNull;
  }

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    _items.clear();
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final b = SavedBlend.fromJson(item);
            if (b != null) _items.add(b);
          }
        }
      } catch (e) {
        debugPrint('SavedBlends: failed to parse: $e');
      }
    }
    notifyListeners();
  }

  /// Keeps [result] as a Blend, replacing Blend [id] (a sync) or else the one with the same friend; returns its id.
  Future<String> keep(
    BlendResult result, {
    required List<String> mySources,
    String? id,
    BlendPair? pair,
    DateTime? now,
  }) async {
    now ??= DateTime.now();
    final old = (id == null ? null : byId(id)) ?? withPartner(result.partnerName);
    final blend = SavedBlend(
      id: old?.id ?? 'blend-${now.microsecondsSinceEpoch}',
      mine: result.mine,
      partner: result.partner,
      mySources: mySources,
      mode: result.mode,
      syncedAt: now,
      refreshedDay: blendDay(now),
      pair: pair,
    );
    final oldPair = old?.pair;
    if (oldPair != null && oldPair != pair) unawaited(_clearPair(oldPair));
    await save(blend);
    return blend.id;
  }

  Future<void> save(SavedBlend blend) async {
    final idx = _items.indexWhere((b) => b.id == blend.id);
    if (idx >= 0) {
      _items[idx] = blend;
    } else {
      _items.add(blend);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    final pair = byId(id)?.pair;
    if (pair != null) unawaited(_clearPair(pair));
    _items.removeWhere((b) => b.id == id);
    notifyListeners();
    await _persist();
  }

  final _syncing = <String>{};

  /// Keeps [mine] (your side read again) in Blend [id] and, when it has a pair, swaps the latest songs with the
  /// friend through the broker. True when the friend's songs changed.
  Future<bool> refresh(String id, {BlendPlaylistPayload? mine, DateTime? now}) async {
    now ??= DateTime.now();
    final day = blendDay(now);
    final b = byId(id);
    if (b == null || !_syncing.add(id)) return false;
    try {
      final pair = b.pair;
      (BlendPlaylistPayload, int)? got;
      var reached = false;
      if (pair != null) {
        try {
          got = await _exchangeWithPair(pair, mine ?? b.mine, partnerAt: b.partnerAt);
          reached = true;
        } catch (e) {
          debugPrint('SavedBlends: sync with ${pair.host ? 'guest' : 'host'}: $e');
        }
      }
      final latest = byId(id);
      if (latest == null) return false;
      if (mine == null && !reached && got == null) return false;
      await save(
        latest.copyWith(
          mine: mine,
          refreshedDay: mine == null ? null : day,
          partner: got?.$1,
          partnerAt: got?.$2,
          syncedAt: got == null ? null : now,
          autoDay: reached ? day : null,
        ),
      );
      return got != null;
    } finally {
      _syncing.remove(id);
    }
  }

  /// Once a day (on launch): each Blend with a pair swaps the latest songs. A Blend made from your taste reads it
  /// again first, so your friend gets what you play now even if you never open the Blend.
  Future<void> syncDue({DateTime? now}) async {
    now ??= DateTime.now();
    final day = blendDay(now);
    for (final b in all) {
      if (b.pair == null || b.autoDay == day) continue;
      BlendPlaylistPayload? mine;
      if (b.refreshedDay != day && b.mySources.length == 1 && b.mySources.first == blendTasteSourceId) {
        final tracks = BlendSession.extractShareable(tasteTracks(PlayHistory.instance, now: now));
        if (tracks.isNotEmpty) {
          mine = BlendPlaylistPayload(userName: b.mine.userName, playlistName: b.mine.playlistName, tracks: tracks);
        }
      }
      await refresh(b.id, mine: mine, now: now);
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode([for (final b in _items) b.toJson()]));
  }

  @visibleForTesting
  void resetForTest() {
    _loading = null;
    _items.clear();
  }
}
