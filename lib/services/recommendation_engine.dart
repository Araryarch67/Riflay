import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'audio_analysis.dart';
import 'play_history.dart';

/// Controls how aggressively [RecommendationEngine] favors familiar comfort tracks
/// versus fresh unplayed discoveries.
enum DiscoveryMode {
  familiar,
  balanced,
  explore,
}

/// Explainable scored recommendation item produced by [RecommendationEngine].
class ScoredRecommendation {
  const ScoredRecommendation({
    required this.track,
    required this.score,
    required this.reason,
  });

  final Track track;
  final double score;
  final String reason;
}

/// Cached behavioral model distilled from [PlayHistory] (rebuilt lazily only when
/// `PlayHistory.revision` advances — takes ~1-2ms for thousands of plays).
class _HistoryProfile {
  _HistoryProfile({
    required this.revision,
    required this.artistTransitions,
    required this.artistOutgoingTotals,
    required this.trackTransitions,
    required this.trackOutgoingTotals,
    required this.circadianArtistCounts,
    required this.circadianTotals,
    required this.artistTotalCounts,
    required this.avgHeardSecByTrack,
    required this.recencyArtistScore,
    required this.maxRecencyArtistScore,
  });

  final int revision;

  /// Markov transition counts: `fromArtist -> {toArtist: count}` within 20-minute sessions.
  final Map<String, Map<String, int>> artistTransitions;
  final Map<String, int> artistOutgoingTotals;

  /// Direct track-to-track Markov transition counts within 20-minute sessions.
  final Map<String, Map<String, int>> trackTransitions;
  final Map<String, int> trackOutgoingTotals;

  /// Circadian 4-bucket artist play counts: bucket (0..3) -> {artist: count}.
  final List<Map<String, int>> circadianArtistCounts;
  final List<int> circadianTotals;
  final Map<String, int> artistTotalCounts;

  /// Historical mean listening duration (seconds) per track key.
  final Map<String, double> avgHeardSecByTrack;

  /// Exponentially time-decayed (21-day half-life) artist play score.
  final Map<String, double> recencyArtistScore;
  final double maxRecencyArtistScore;

  /// Conditional Markov probability P(toArtist | fromArtist) in `0..1`.
  double artistTransitionProb(String fromArtist, String toArtist) {
    final total = artistOutgoingTotals[fromArtist] ?? 0;
    if (total < 2) return 0;
    final count = artistTransitions[fromArtist]?[toArtist] ?? 0;
    return count / total;
  }

  /// 2-hop Markov probability: `sum_mid P(mid | fromArtist) * P(toArtist | mid)`.
  /// Captures indirect listening flow (e.g. A -> B and B -> C implies A ~ C).
  double artistTwoHopProb(String fromArtist, String toArtist) {
    if (fromArtist == toArtist) return 0;
    final firstHops = artistTransitions[fromArtist];
    final totalFrom = artistOutgoingTotals[fromArtist] ?? 0;
    if (firstHops == null || totalFrom < 2) return 0;
    var acc = 0.0;
    for (final e in firstHops.entries) {
      final mid = e.key;
      if (mid == fromArtist || mid == toArtist) continue;
      final p1 = e.value / totalFrom;
      if (p1 < 0.08) continue;
      final p2 = artistTransitionProb(mid, toArtist);
      if (p2 > 0) acc += p1 * p2;
    }
    return acc.clamp(0.0, 1.0);
  }

  /// Conditional Markov probability P(toTrack | fromTrack) in `0..1`.
  double trackTransitionProb(String fromId, String toId) {
    final total = trackOutgoingTotals[fromId] ?? 0;
    if (total < 1) return 0;
    final count = trackTransitions[fromId]?[toId] ?? 0;
    return count / total;
  }

  /// Normalized recency-weighted artist affinity in `0..1` (21-day half-life).
  double normalizedRecencyAffinity(String artist) {
    if (maxRecencyArtistScore <= 0) return 0;
    final raw = recencyArtistScore[artist] ?? 0;
    if (raw <= 0) return 0;
    return (raw / maxRecencyArtistScore).clamp(0.0, 1.0);
  }

  /// Circadian lift: >0 when [artist] is played disproportionately more during [bucket]
  /// compared to the user's overall baseline.
  double circadianLift(String artist, int bucket) {
    final totalArtist = artistTotalCounts[artist] ?? 0;
    final bucketTotal = circadianTotals[bucket];
    final grandTotal = circadianTotals.fold<int>(0, (a, b) => a + b);
    if (totalArtist < 3 || bucketTotal < 5 || grandTotal < 15) return 0;
    final inBucket = circadianArtistCounts[bucket][artist] ?? 0;
    final pArtistGivenBucket = inBucket / bucketTotal;
    final pArtistOverall = totalArtist / grandTotal;
    if (pArtistOverall <= 0) return 0;
    final lift = pArtistGivenBucket / pArtistOverall;
    // Log-dampened lift capped smoothly to [-0.30, +0.45].
    return (math.log(math.max(0.25, lift)) * 0.35).clamp(-0.30, 0.45);
  }
}

/// On-device, data-driven hybrid recommendation engine (v3) for Riflay Autoplay,
/// Radio, and Discovery Swipe.
///
/// Ranks every candidate from real measurable signals:
/// 1. **Persistent 1-Hop & 2-Hop Markov Session Graph** (`PlayHistory`): learns real
///    track→track and artist→artist sequential transitions within 20-minute sessions.
/// 2. **21-Day Exponential Recency Decay**: prioritizes current taste phases while
///    preserving long-term favorites for forgotten-gem resurfacing.
/// 3. **Circadian Time-of-Day Taste Profile**: TF-IDF/lift affinity for
///    Morning / Afternoon / Evening / Late Night from historical timestamps.
/// 4. **Explicit Like / Dislike & Persistent Skip Profile**: remembers likes, hard-suppressed
///    dislikes, and long-term skip counts across app restarts (`SharedPreferences`).
/// 5. **Multi-Artist Credit Awareness**: credits featured/collaborating artists across
///    Markov transitions, playlist co-occurrence, taste feedback, and MMR spacing.
/// 6. **Playlist Co-occurrence Graph**: collaborative-filtering proximity across playlists.
/// 7. **Acoustic Energy Continuity** (`AudioAnalysis`): matches EBU R128 loudness (`lufs`)
///    and dynamic range (`dr`) when available, plus Gaussian duration & script continuity.
/// 8. **Discovery Mode Dial** (`familiar` / `balanced` / `explore`) + **MMR Artist Anti-Clustering**.
class RecommendationEngine {
  RecommendationEngine._();

  static final RecommendationEngine instance = RecommendationEngine._();

  static const _skipPrefsKey = 'rec.persistentSkips.v1';
  static const _tastePrefsKey = 'rec.tasteFeedback.v1';
  static const _modePrefsKey = 'rec.discoveryMode.v1';
  static const _experimentPrefsKey = 'rec.experiment.v1';

  /// Share of autoplay batches left in YouTube Music's own order, so skip rates show whether ranking helps.
  static const controlShare = 0.2;
  static const _servedTtlMs = 3 * 60 * 60 * 1000;
  static const _cooldownWindow = Duration(hours: 2);
  static const _forgottenThreshold = Duration(days: 14);
  static const _sessionGapSec = 20 * 60; // 20 minutes between consecutive plays = same session
  static const _recencyHalfLifeDays = 21.0;

  /// Real-time session artist weights: positive from full listens/likes, negative from skips/dislikes.
  final Map<String, double> _sessionArtistScore = {};

  /// Track IDs skipped quickly in this session.
  final Set<String> _sessionSkippedIds = {};

  /// Persistent cross-session skip counts (decayed when user listens to the track fully).
  final Map<String, int> _persistentTrackSkips = {};

  /// How often [trackId] was skipped quickly, lately (0–10).
  int skipsOf(String trackId) => _persistentTrackSkips[trackId] ?? 0;
  final Map<String, int> _persistentArtistSkips = {};

  /// Persistent explicit user likes & dislikes (from YouTube Music, About Music, Discovery Swipe).
  final Set<String> _likedTrackIds = {};
  final Set<String> _dislikedTrackIds = {};
  final Map<String, int> _likedArtistCounts = {};
  final Map<String, int> _dislikedArtistCounts = {};

  /// Current discovery dial (`familiar` / `balanced` / `explore`).
  DiscoveryMode _discoveryMode = DiscoveryMode.balanced;
  DiscoveryMode get discoveryMode => _discoveryMode;

  Future<void>? _loading;

  /// Songs handed to autoplay: id -> (YouTube Music's order?, when). An entry counts once, on its first outcome.
  final Map<String, (bool, int)> _served = {};

  /// Per arm: [songs played, fast skips, full listens].
  final Map<bool, List<int>> _armCounts = {
    true: [0, 0, 0],
    false: [0, 0, 0],
  };

  /// Songs played, fast skips and full listens from autoplay batches in YouTube Music's order ([control]) or Riflay's.
  ({int plays, int skips, int engaged}) armStats({required bool control}) {
    final c = _armCounts[control]!;
    return (plays: c[0], skips: c[1], engaged: c[2]);
  }

  /// Notes the songs of one autoplay batch and which order they came in.
  void noteServed(Iterable<Track> tracks, {required bool control, DateTime? now}) {
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    for (final t in tracks) {
      _served.remove(t.id);
      _served[t.id] = (control, at);
    }
    while (_served.length > 300) {
      _served.remove(_served.keys.first);
    }
  }

  /// Recent played timestamps (ms) and engaged context tracks for this session.
  final Map<String, int> _sessionPlayedAtMs = {};
  final List<Track> _sessionEngaged = [];

  /// Read-only view of recently engaged tracks in this session (newest last) for multi-seed radio.
  List<Track> get recentEngaged => List.unmodifiable(_sessionEngaged);

  /// Explainable reason labels from the most recent ranking batch.
  final Map<String, String> _lastReasons = {};
  String? reasonFor(String trackId) => _lastReasons[trackId];

  /// Cached PlayHistory behavioral profile, invalidated automatically on `history.revision`.
  _HistoryProfile? _cachedProfile;

  /// Loads persistent skip, taste feedback, and discovery mode once (safe to call repeatedly).
  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final modeIdx = prefs.getInt(_modePrefsKey);
      if (modeIdx != null && modeIdx >= 0 && modeIdx < DiscoveryMode.values.length) {
        _discoveryMode = DiscoveryMode.values[modeIdx];
      }

      final rawExperiment = prefs.getString(_experimentPrefsKey);
      if (rawExperiment != null) {
        final decoded = jsonDecode(rawExperiment);
        if (decoded is Map<String, dynamic>) {
          for (final (control, key) in [(true, 'youtube'), (false, 'engine')]) {
            final counts = decoded[key];
            if (counts is List && counts.length == 3 && counts.every((v) => v is int)) {
              // Outcomes recorded before the load finished add to the saved ones.
              final live = _armCounts[control]!;
              for (var i = 0; i < 3; i++) {
                live[i] += counts[i] as int;
              }
            }
          }
        }
      }

      final rawSkips = prefs.getString(_skipPrefsKey);
      if (rawSkips != null) {
        final decoded = jsonDecode(rawSkips);
        if (decoded is Map<String, dynamic>) {
          final tracks = decoded['tracks'];
          if (tracks is Map) {
            for (final e in tracks.entries) {
              if (e.key is String && e.value is int) _persistentTrackSkips[e.key as String] = e.value as int;
            }
          }
          final artists = decoded['artists'];
          if (artists is Map) {
            for (final e in artists.entries) {
              if (e.key is String && e.value is int) _persistentArtistSkips[e.key as String] = e.value as int;
            }
          }
        }
      }

      final rawTaste = prefs.getString(_tastePrefsKey);
      if (rawTaste != null) {
        final decoded = jsonDecode(rawTaste);
        if (decoded is Map<String, dynamic>) {
          final liked = decoded['likedTracks'];
          if (liked is List) _likedTrackIds.addAll(liked.whereType<String>());
          final disliked = decoded['dislikedTracks'];
          if (disliked is List) _dislikedTrackIds.addAll(disliked.whereType<String>());
          final likedA = decoded['likedArtists'];
          if (likedA is Map) {
            for (final e in likedA.entries) {
              if (e.key is String && e.value is int) _likedArtistCounts[e.key as String] = e.value as int;
            }
          }
          final dislikedA = decoded['dislikedArtists'];
          if (dislikedA is Map) {
            for (final e in dislikedA.entries) {
              if (e.key is String && e.value is int) _dislikedArtistCounts[e.key as String] = e.value as int;
            }
          }
        }
      }
    } catch (_) {}
  }

  /// Updates the user's preferred discovery balance and persists it.
  void setDiscoveryMode(DiscoveryMode mode) {
    _discoveryMode = mode;
    unawaited(() async {
      try {
        await (await SharedPreferences.getInstance()).setInt(_modePrefsKey, mode.index);
      } catch (_) {}
    }());
  }

  void _savePersistentSkips() {
    unawaited(() async {
      try {
        while (_persistentTrackSkips.length > 300) {
          _persistentTrackSkips.remove(_persistentTrackSkips.keys.first);
        }
        while (_persistentArtistSkips.length > 150) {
          _persistentArtistSkips.remove(_persistentArtistSkips.keys.first);
        }
        final payload = jsonEncode({'tracks': _persistentTrackSkips, 'artists': _persistentArtistSkips});
        await (await SharedPreferences.getInstance()).setString(_skipPrefsKey, payload);
      } catch (_) {}
    }());
  }

  void _saveExperiment() {
    unawaited(() async {
      try {
        // After the load, or the saved counts would be overwritten and then added back twice.
        await ensureLoaded();
        final payload = jsonEncode({'youtube': _armCounts[true], 'engine': _armCounts[false]});
        await (await SharedPreferences.getInstance()).setString(_experimentPrefsKey, payload);
      } catch (_) {}
    }());
  }

  void _saveTasteFeedback() {
    unawaited(() async {
      try {
        while (_likedTrackIds.length > 500) {
          _likedTrackIds.remove(_likedTrackIds.first);
        }
        while (_dislikedTrackIds.length > 500) {
          _dislikedTrackIds.remove(_dislikedTrackIds.first);
        }
        while (_likedArtistCounts.length > 200) {
          _likedArtistCounts.remove(_likedArtistCounts.keys.first);
        }
        while (_dislikedArtistCounts.length > 200) {
          _dislikedArtistCounts.remove(_dislikedArtistCounts.keys.first);
        }
        final payload = jsonEncode({
          'likedTracks': _likedTrackIds.toList(),
          'dislikedTracks': _dislikedTrackIds.toList(),
          'likedArtists': _likedArtistCounts,
          'dislikedArtists': _dislikedArtistCounts,
        });
        await (await SharedPreferences.getInstance()).setString(_tastePrefsKey, payload);
      } catch (_) {}
    }());
  }

  /// Resets in-memory session & taste state (useful for unit tests).
  void resetSessionForTest() {
    _sessionArtistScore.clear();
    _sessionSkippedIds.clear();
    _persistentTrackSkips.clear();
    _persistentArtistSkips.clear();
    _likedTrackIds.clear();
    _dislikedTrackIds.clear();
    _likedArtistCounts.clear();
    _dislikedArtistCounts.clear();
    _sessionPlayedAtMs.clear();
    _sessionEngaged.clear();
    _lastReasons.clear();
    _discoveryMode = DiscoveryMode.balanced;
    _cachedProfile = null;
    _served.clear();
    for (final c in _armCounts.values) {
      c.fillRange(0, 3, 0);
    }
  }

  /// Records an explicit user Like (or unlike) from YouTube Music, About Music, or Discovery Swipe.
  void recordLike(Track track, {bool liked = true}) {
    unawaited(ensureLoaded());
    final artists = _artistKeys(track);
    if (liked) {
      _likedTrackIds.add(track.id);
      _dislikedTrackIds.remove(track.id);
      _sessionSkippedIds.remove(track.id);
      _persistentTrackSkips.remove(track.id);
      for (final ak in artists) {
        _likedArtistCounts[ak] = math.min(20, (_likedArtistCounts[ak] ?? 0) + 1);
        _sessionArtistScore[ak] = ((_sessionArtistScore[ak] ?? 0) + 0.65).clamp(-2.5, 2.5);
        final d = _dislikedArtistCounts[ak] ?? 0;
        if (d > 0) {
          if (d <= 1) {
            _dislikedArtistCounts.remove(ak);
          } else {
            _dislikedArtistCounts[ak] = d - 1;
          }
        }
      }
      _sessionEngaged.removeWhere((t) => t.id == track.id);
      _sessionEngaged.add(track);
      if (_sessionEngaged.length > 12) _sessionEngaged.removeAt(0);
    } else {
      _likedTrackIds.remove(track.id);
    }
    _saveTasteFeedback();
  }

  /// Records an explicit user Dislike (or un-dislike), strongly down-ranking the track & artist.
  void recordDislike(Track track, {bool disliked = true}) {
    unawaited(ensureLoaded());
    final artists = _artistKeys(track);
    if (disliked) {
      _dislikedTrackIds.add(track.id);
      _likedTrackIds.remove(track.id);
      _sessionSkippedIds.add(track.id);
      _sessionEngaged.removeWhere((t) => t.id == track.id);
      for (final ak in artists) {
        _dislikedArtistCounts[ak] = math.min(20, (_dislikedArtistCounts[ak] ?? 0) + 1);
        _sessionArtistScore[ak] = ((_sessionArtistScore[ak] ?? 0) - 0.85).clamp(-2.5, 2.5);
      }
    } else {
      _dislikedTrackIds.remove(track.id);
      _sessionSkippedIds.remove(track.id);
    }
    _saveTasteFeedback();
  }

  /// Records a playback outcome when a track finishes or is skipped.
  void recordOutcome(Track track, Duration heard, Duration? total, {DateTime? now}) {
    unawaited(ensureLoaded());
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    _sessionPlayedAtMs[track.id] = nowMs;

    final totalMs = total?.inMilliseconds ?? track.duration?.inMilliseconds ?? 0;
    final heardMs = heard.inMilliseconds;
    final artists = _artistKeys(track);

    final isFastSkip = totalMs > 15000 ? (heardMs < totalMs * 0.20 && heardMs < 25000) : heardMs < 12000;
    final isEngaged = totalMs > 15000 ? (heardMs >= totalMs * 0.70 || heardMs >= 90000) : heardMs >= 60000;

    final served = _served.remove(track.id);
    if (served != null && nowMs - served.$2 < _servedTtlMs) {
      final c = _armCounts[served.$1]!;
      c[0]++;
      if (isFastSkip) c[1]++;
      if (isEngaged) c[2]++;
      _saveExperiment();
    }

    if (isFastSkip) {
      // Dropped within seconds is a clear "no"; after most of the allowed window it is a milder one.
      final early = heardMs < 6000 ? 1.0 : 0.6;
      _sessionSkippedIds.add(track.id);
      _persistentTrackSkips[track.id] = math.min(10, (_persistentTrackSkips[track.id] ?? 0) + 1);
      for (final ak in artists) {
        _sessionArtistScore[ak] = ((_sessionArtistScore[ak] ?? 0) - 0.55 * early).clamp(-2.5, 2.5);
        _persistentArtistSkips[ak] = math.min(10, (_persistentArtistSkips[ak] ?? 0) + 1);
      }
      _savePersistentSkips();
    } else if (isEngaged) {
      _sessionSkippedIds.remove(track.id);
      final prevTrackSkips = _persistentTrackSkips[track.id] ?? 0;
      if (prevTrackSkips > 0) {
        if (prevTrackSkips <= 1) {
          _persistentTrackSkips.remove(track.id);
        } else {
          _persistentTrackSkips[track.id] = prevTrackSkips - 1;
        }
        _savePersistentSkips();
      }
      for (final ak in artists) {
        _sessionArtistScore[ak] = ((_sessionArtistScore[ak] ?? 0) + 0.45).clamp(-2.5, 2.5);
        final prevArtistSkips = _persistentArtistSkips[ak] ?? 0;
        if (prevArtistSkips > 0) {
          if (prevArtistSkips <= 1) {
            _persistentArtistSkips.remove(ak);
          } else {
            _persistentArtistSkips[ak] = prevArtistSkips - 1;
          }
          _savePersistentSkips();
        }
      }
      _sessionEngaged.removeWhere((t) => t.id == track.id);
      _sessionEngaged.add(track);
      if (_sessionEngaged.length > 12) _sessionEngaged.removeAt(0);
    }
  }

  /// Re-ranks [onlineCandidates] blended with [libraryCandidates] and returns the ordered tracks.
  List<Track> rank({
    required Track seed,
    required List<Track> onlineCandidates,
    required List<Track> libraryCandidates,
    required List<UserPlaylist> playlists,
    Set<String> excludeIds = const {},
    int limit = 25,
    PlayHistory? history,
    DateTime? now,
    AudioReport? Function(Track)? audioReportOf,
    DiscoveryMode? mode,
  }) => [
    for (final s in rankDetailed(
      seed: seed,
      onlineCandidates: onlineCandidates,
      libraryCandidates: libraryCandidates,
      playlists: playlists,
      excludeIds: excludeIds,
      limit: limit,
      history: history,
      now: now,
      audioReportOf: audioReportOf,
      mode: mode,
    ))
      s.track,
  ];

  /// Full explainable ranking with scores & top contributing reason per track.
  List<ScoredRecommendation> rankDetailed({
    required Track seed,
    required List<Track> onlineCandidates,
    required List<Track> libraryCandidates,
    required List<UserPlaylist> playlists,
    Set<String> excludeIds = const {},
    int limit = 25,
    PlayHistory? history,
    DateTime? now,
    AudioReport? Function(Track)? audioReportOf,
    DiscoveryMode? mode,
  }) {
    unawaited(ensureLoaded());
    final activeMode = mode ?? _discoveryMode;
    final hist = history ?? PlayHistory.instance;
    final clock = now ?? DateTime.now();
    final nowMs = clock.millisecondsSinceEpoch;
    final nowSec = nowMs ~/ 1000;
    final profile = _profileFor(hist, nowSec: nowSec);
    final bucket = _circadianBucket(clock.hour);
    final cooldownSec = _cooldownWindow.inSeconds;
    final forgottenSec = _forgottenThreshold.inSeconds;

    // 1. Deduplicate the pool. YouTube Music's order is the base: each place down costs [_placeStep].
    final candidates = <Track>[];
    final seen = <String>{seed.id, ...excludeIds};
    // The same song from a file and from YouTube (or listed twice) has different ids but one title + artist.
    final seenSongs = <String>{_songKey(seed)};
    final ytmPrior = <String, double>{};
    final libraryPrior = <String, double>{};
    final libraryIdBySong = <String, String>{};
    // Library copies first: when both exist, the local file wins over the stream.
    for (final t in libraryCandidates) {
      final song = _songKey(t);
      if (!seen.contains(t.id) && seenSongs.add(song)) {
        seen.add(t.id);
        candidates.add(t);
        libraryIdBySong[song] = t.id;
        // About one library song every third place.
        libraryPrior[t.id] = -_placeStep * (3 * libraryPrior.length + 1);
      }
    }
    for (var i = 0; i < onlineCandidates.length; i++) {
      final t = onlineCandidates[i];
      final song = _songKey(t);
      // The library copy of this song takes YouTube Music's place for it.
      if (libraryIdBySong[song] case final local?) {
        libraryPrior[local] = math.max(libraryPrior[local]!, -_placeStep * i);
      }
      if (!seen.contains(t.id) && seenSongs.add(song)) {
        seen.add(t.id);
        candidates.add(t);
        ytmPrior[t.id] = -_placeStep * i;
      }
    }
    if (candidates.isEmpty) return const [];

    // 2. Build playlist co-occurrence graph for seed & recent engaged tracks (all credited artists).
    final contextTracks = <Track>[seed, ..._sessionEngaged.reversed.take(4)];
    final contextIds = {for (final t in contextTracks) t.id};
    final contextArtists = <String>{
      for (final t in contextTracks) ..._artistKeys(t),
    };

    final coTrackCount = <String, int>{};
    final coArtistCount = <String, int>{};
    for (final pl in playlists) {
      final matchesContext = pl.tracks.any(
        (t) => contextIds.contains(t.id) || _artistKeys(t).any(contextArtists.contains),
      );
      if (!matchesContext) continue;
      for (final t in pl.tracks) {
        coTrackCount[t.id] = (coTrackCount[t.id] ?? 0) + 1;
        for (final ak in _artistKeys(t)) {
          coArtistCount[ak] = (coArtistCount[ak] ?? 0) + 1;
        }
      }
    }

    // 3. Acoustic reference profile (LUFS & Dynamic Range) + script/duration reference.
    AudioReport? lookupReport(Track t) {
      if (audioReportOf != null) return audioReportOf(t);
      final path = AudioAnalysis.fileOf(t);
      return path == null ? null : AudioAnalysis.savedFor(path);
    }

    final seedReport = lookupReport(seed);
    final seedArtists = _artistKeys(seed);
    final seedScript = _scriptOf(seed.title);
    final seedDurSec = seed.duration?.inSeconds ?? 210;

    // 4. Multi-signal data scoring for every candidate.
    final personalScores = <String, double>{};
    final hardScores = <String, double>{};
    final topReasons = <String, String>{};

    for (final t in candidates) {
      final isOnline = ytmPrior.containsKey(t.id);
      // Personal taste only nudges (see [_nudge]); [hard] is for songs that should not come up now at all.
      var score = 0.0;
      var hard = 0.0;
      var bestFactor = isOnline ? 0.30 : 0.10;
      var reason = isOnline ? 'Related radio' : 'From your library';
      void noteFactor(double delta, String label) {
        if (delta > bestFactor) {
          bestFactor = delta;
          reason = label;
        }
      }

      final artists = _artistKeys(t);

      // (a) Explicit Like / Dislike & Skip / Cooldown penalties
      if (_dislikedTrackIds.contains(t.id)) {
        hard -= 4.5;
      }
      if (_likedTrackIds.contains(t.id)) {
        score += 0.85;
        noteFactor(0.85, 'Liked by you');
      }
      if (_sessionSkippedIds.contains(t.id)) {
        hard -= 2.6;
      }
      final pTrackSkips = _persistentTrackSkips[t.id] ?? 0;
      if (pTrackSkips > 0) {
        hard -= math.min(1.6, pTrackSkips * 0.45);
      }

      // Multi-artist explicit feedback & persistent skip penalties (strongest artist signal).
      var maxLikedArtist = 0;
      var maxDislikedArtist = 0;
      var maxPersistentArtistSkips = 0;
      var bestSessionArtist = 0.0;
      var worstSessionArtist = 0.0;
      for (final ak in artists) {
        maxLikedArtist = math.max(maxLikedArtist, _likedArtistCounts[ak] ?? 0);
        maxDislikedArtist = math.max(maxDislikedArtist, _dislikedArtistCounts[ak] ?? 0);
        maxPersistentArtistSkips = math.max(maxPersistentArtistSkips, _persistentArtistSkips[ak] ?? 0);
        final s = _sessionArtistScore[ak] ?? 0.0;
        if (s > bestSessionArtist) bestSessionArtist = s;
        if (s < worstSessionArtist) worstSessionArtist = s;
      }
      if (maxLikedArtist > 0) {
        final likeArtistBoost = math.min(0.45, math.log(maxLikedArtist + 1) * 0.24);
        score += likeArtistBoost;
        noteFactor(likeArtistBoost, 'Artist you like');
      }
      if (maxDislikedArtist > 0) {
        hard -= math.min(1.8, maxDislikedArtist * 0.65);
      }
      if (maxPersistentArtistSkips >= 2) {
        score -= math.min(0.95, (maxPersistentArtistSkips - 1) * 0.25);
      }

      final sessPlayed = _sessionPlayedAtMs[t.id];
      if (sessPlayed != null && (nowMs - sessPlayed) < _cooldownWindow.inMilliseconds) {
        hard -= 2.2;
      }
      final lastSec = hist.lastPlayedSec(t.id);
      if (lastSec != null && (nowSec - lastSec) < cooldownSec) {
        hard -= 1.8;
      }

      // (b) 1-Hop & 2-Hop Markov sequential transition probability from PlayHistory
      var markovBoost = 0.0;
      var twoHopBoost = 0.0;
      final directTrackProb = profile.trackTransitionProb(seed.id, t.id);
      if (directTrackProb > 0) {
        markovBoost += math.min(0.95, directTrackProb * 1.6);
      }
      var best1Hop = 0.0;
      var best2Hop = 0.0;
      for (final sa in seedArtists) {
        for (final ca in artists) {
          final p1 = profile.artistTransitionProb(sa, ca);
          if (p1 > best1Hop) best1Hop = p1;
          if (p1 == 0) {
            final p2 = profile.artistTwoHopProb(sa, ca);
            if (p2 > best2Hop) best2Hop = p2;
          }
        }
      }
      if (best1Hop > 0) {
        markovBoost += math.min(0.70, best1Hop * 1.3);
      }
      if (best2Hop > 0) {
        twoHopBoost = math.min(0.42, best2Hop * 1.15);
      }
      if (markovBoost > 0) {
        score += markovBoost;
        noteFactor(markovBoost, 'Frequently played after ${seed.artist}');
      } else if (twoHopBoost > 0) {
        score += twoHopBoost;
        noteFactor(twoHopBoost, 'Connects via your listening flow');
      }

      // (c) 21-Day Exponential Recency Decay artist affinity
      var bestRecency = 0.0;
      for (final ak in artists) {
        final r = profile.normalizedRecencyAffinity(ak);
        if (r > bestRecency) bestRecency = r;
      }
      if (bestRecency > 0) {
        final recencyBoost = bestRecency * 0.34;
        score += recencyBoost;
        if (recencyBoost > 0.24) noteFactor(recencyBoost, 'In your recent rotation');
      }

      // (d) Circadian time-of-day affinity (Morning / Afternoon / Evening / Late Night)
      var bestLift = 0.0;
      for (final ak in artists) {
        final lift = profile.circadianLift(ak, bucket);
        if (lift.abs() > bestLift.abs()) bestLift = lift;
      }
      if (bestLift != 0) {
        score += bestLift;
        if (bestLift > 0.18) noteFactor(bestLift, '${_bucketLabel(bucket)} favorite');
      }

      // (e) Real-time session artist feedback
      final netSession = bestSessionArtist + worstSessionArtist;
      if (netSession != 0) {
        final sessBoost = netSession * 0.65;
        score += sessBoost;
        if (sessBoost > 0.25) noteFactor(sessBoost, 'Matches your session');
      }

      // (f) Historical completion quality, forgotten gem boost, & Discovery Mode dial
      final plays = hist.playsOf(t.id);
      if (plays > 0) {
        final familiarityWeight = switch (activeMode) {
          DiscoveryMode.familiar => 1.55,
          DiscoveryMode.balanced => 1.0,
          DiscoveryMode.explore => 0.45,
        };
        score += math.min(0.45, math.log(plays + 1) * 0.15) * familiarityWeight;
        final avgHeard = profile.avgHeardSecByTrack[t.id];
        final durSec = t.duration?.inSeconds ?? 0;
        if (avgHeard != null && durSec > 30) {
          final completionRatio = (avgHeard / durSec).clamp(0.0, 1.0);
          score += (completionRatio - 0.45) * 0.50;
        }
        if (plays >= 3 && lastSec != null && (nowSec - lastSec) > forgottenSec) {
          score += 0.42;
          noteFactor(0.42, 'Forgotten gem');
        }
        if (activeMode == DiscoveryMode.familiar) {
          score += 0.28;
        } else if (activeMode == DiscoveryMode.explore && plays >= 2) {
          score -= 0.40;
        }
      } else {
        // Unplayed discovery track!
        if (activeMode == DiscoveryMode.explore) {
          score += 0.72;
          noteFactor(0.72, 'Fresh discovery');
        } else if (activeMode == DiscoveryMode.familiar) {
          score -= 0.22;
        }
      }

      // (g) Playlist co-occurrence graph boost (multi-artist aware)
      final coTracks = coTrackCount[t.id] ?? 0;
      var coArtists = 0;
      for (final ak in artists) {
        coArtists = math.max(coArtists, coArtistCount[ak] ?? 0);
      }
      final coBoost = math.min(0.75, coTracks * 0.35) + math.min(0.42, math.log(coArtists + 1) * 0.17);
      if (coBoost > 0) {
        score += coBoost;
        noteFactor(coBoost, 'From your playlists');
      }

      // (h) Acoustic energy continuity (EBU R128 LUFS + Dynamic Range from AudioAnalysis)
      if (seedReport != null) {
        final candReport = lookupReport(t);
        if (candReport != null) {
          var acousticBoost = 0.0;
          if (seedReport.lufs != null && candReport.lufs != null) {
            final lufsDiff = (seedReport.lufs! - candReport.lufs!).abs();
            acousticBoost += 0.34 * math.exp(-(lufsDiff * lufsDiff) / (2 * 4.0 * 4.0));
          }
          if (seedReport.dr != null && candReport.dr != null) {
            final drDiff = (seedReport.dr! - candReport.dr!).abs().toDouble();
            acousticBoost += 0.22 * math.exp(-(drDiff * drDiff) / (2 * 3.0 * 3.0));
          }
          score += acousticBoost;
          if (acousticBoost > 0.30) noteFactor(acousticBoost, 'Matched audio dynamics');
        }
      }

      // (i) Duration & script continuity
      final durSec = t.duration?.inSeconds;
      if (durSec != null && durSec > 0) {
        final diff = (durSec - seedDurSec).toDouble();
        score += 0.22 * math.exp(-(diff * diff) / (2 * 90 * 90));
        if (durSec > 600 && seedDurSec < 420) hard -= 1.4;
      }
      if (seedScript != _Script.other && _scriptOf(t.title) == seedScript) {
        score += 0.20;
      }

      personalScores[t.id] = score;
      hardScores[t.id] = hard;
      topReasons[t.id] = reason;
    }

    // Against the batch's average, so signals every song shares (duration, script) don't use up the nudge.
    final meanPersonal = personalScores.values.fold(0.0, (a, b) => a + b) / personalScores.length;
    final baseScores = <String, double>{
      for (final t in candidates)
        t.id:
            (ytmPrior[t.id] ?? libraryPrior[t.id] ?? 0) +
            _nudge(personalScores[t.id]! - meanPersonal) +
            hardScores[t.id]!,
    };

    // 5. MMR-style greedy re-ranking with multi-artist spacing cooldown.
    final remaining = List<Track>.of(candidates);
    final selected = <ScoredRecommendation>[];
    final recentArtists = <String>[...seedArtists];
    final recentAlbums = <String>[?_albumKey(seed)];

    while (remaining.isNotEmpty && selected.length < limit) {
      var bestIdx = 0;
      var bestVal = double.negativeInfinity;

      for (var i = 0; i < remaining.length; i++) {
        final t = remaining[i];
        var val = baseScores[t.id] ?? 0.0;
        final artists = _artistKeys(t);
        var maxPenalty = 0.0;
        for (final ak in artists) {
          final lastPos = recentArtists.lastIndexOf(ak);
          if (lastPos >= 0) {
            final dist = recentArtists.length - lastPos;
            if (dist <= 3) {
              maxPenalty = math.max(maxPenalty, 3 * _placeStep / dist);
            }
          }
        }
        val -= maxPenalty;
        // A run from one album reads as a playlist of that album, not a mix.
        final album = _albumKey(t);
        if (album != null) {
          final inRecent = recentAlbums.where((a) => a == album).length;
          if (inRecent > 0) val -= _placeStep * math.min(3, inRecent);
        }
        if (val > bestVal) {
          bestVal = val;
          bestIdx = i;
        }
      }

      final pick = remaining.removeAt(bestIdx);
      final pickReason = topReasons[pick.id] ?? 'Recommended';
      selected.add(
        ScoredRecommendation(
          track: pick,
          score: bestVal,
          reason: pickReason,
        ),
      );
      _lastReasons[pick.id] = pickReason;
      if (_albumKey(pick) case final a?) {
        recentAlbums.add(a);
        if (recentAlbums.length > 6) recentAlbums.removeAt(0);
      }
      for (final ak in _artistKeys(pick)) {
        recentArtists.add(ak);
        if (recentArtists.length > 8) recentArtists.removeAt(0);
      }
    }

    // Keep cached reason map bounded.
    while (_lastReasons.length > 150) {
      _lastReasons.remove(_lastReasons.keys.first);
    }

    return selected;
  }

  /// Lazily distills 1-hop/2-hop Markov graph, circadian buckets, recency decay, and
  /// average listening durations from the most recent 3,000 plays in [hist].
  _HistoryProfile _profileFor(PlayHistory hist, {required int nowSec}) {
    final cached = _cachedProfile;
    if (cached != null && cached.revision == hist.revision) return cached;

    final artistTransitions = <String, Map<String, int>>{};
    final artistOutgoing = <String, int>{};
    final trackTransitions = <String, Map<String, int>>{};
    final trackOutgoing = <String, int>{};
    final circadianArtists = List.generate(4, (_) => <String, int>{});
    final circadianTotals = List<int>.filled(4, 0);
    final artistTotals = <String, int>{};
    final recencyScores = <String, double>{};
    final heardSum = <String, int>{};
    final heardCount = <String, int>{};

    final total = hist.length;
    final startIdx = math.max(0, total - 3000);
    String? prevTrackKey;
    String? prevArtist;
    int? prevAtSec;
    final decayLambda = math.ln2 / _recencyHalfLifeDays;

    for (var i = startIdx; i < total; i++) {
      final atSec = hist.atSec(i);
      final info = hist.songInfo(hist.songIndex(i));
      final heard = hist.heardSec(i);
      final artist = _normalizeArtist(info.artist);

      heardSum[info.key] = (heardSum[info.key] ?? 0) + heard;
      heardCount[info.key] = (heardCount[info.key] ?? 0) + 1;

      final hour = DateTime.fromMillisecondsSinceEpoch(atSec * 1000).hour;
      final bucket = _circadianBucket(hour);
      circadianTotals[bucket]++;
      if (artist.isNotEmpty) {
        artistTotals[artist] = (artistTotals[artist] ?? 0) + 1;
        circadianArtists[bucket][artist] = (circadianArtists[bucket][artist] ?? 0) + 1;

        final ageDays = math.max(0.0, (nowSec - atSec) / 86400.0);
        final weight = math.exp(-ageDays * decayLambda);
        recencyScores[artist] = (recencyScores[artist] ?? 0.0) + weight;
      }

      if (prevAtSec != null && prevTrackKey != null && (atSec - prevAtSec).abs() <= _sessionGapSec) {
        if (prevTrackKey != info.key) {
          final tt = trackTransitions.putIfAbsent(prevTrackKey, () => <String, int>{});
          tt[info.key] = (tt[info.key] ?? 0) + 1;
          trackOutgoing[prevTrackKey] = (trackOutgoing[prevTrackKey] ?? 0) + 1;
        }
        if (prevArtist != null && prevArtist.isNotEmpty && artist.isNotEmpty && prevArtist != artist) {
          final at = artistTransitions.putIfAbsent(prevArtist, () => <String, int>{});
          at[artist] = (at[artist] ?? 0) + 1;
          artistOutgoing[prevArtist] = (artistOutgoing[prevArtist] ?? 0) + 1;
        }
      }

      prevTrackKey = info.key;
      prevArtist = artist;
      prevAtSec = atSec;
    }

    var maxRecency = 0.0;
    for (final v in recencyScores.values) {
      if (v > maxRecency) maxRecency = v;
    }

    final avgHeard = <String, double>{
      for (final e in heardSum.entries) e.key: e.value / math.max(1, heardCount[e.key] ?? 1),
    };

    final built = _HistoryProfile(
      revision: hist.revision,
      artistTransitions: artistTransitions,
      artistOutgoingTotals: artistOutgoing,
      trackTransitions: trackTransitions,
      trackOutgoingTotals: trackOutgoing,
      circadianArtistCounts: circadianArtists,
      circadianTotals: circadianTotals,
      artistTotalCounts: artistTotals,
      avgHeardSecByTrack: avgHeard,
      recencyArtistScore: recencyScores,
      maxRecencyArtistScore: maxRecency,
    );
    _cachedProfile = built;
    return built;
  }

  /// What one place in YouTube Music's order is worth.
  static const _placeStep = 0.12;

  /// Squeezes the personal score into at most ±4 places, keeping its order: taste moves a song, it doesn't replace the list.
  static double _nudge(double personal) {
    final e = math.exp(2 * personal);
    return 4 * _placeStep * (e - 1) / (e + 1);
  }

  static int _circadianBucket(int hour) {
    if (hour >= 5 && hour < 12) return 0; // Morning
    if (hour >= 12 && hour < 18) return 1; // Afternoon
    if (hour >= 18 && hour < 23) return 2; // Evening
    return 3; // Late night
  }

  static String _bucketLabel(int bucket) => switch (bucket) {
    0 => 'Morning',
    1 => 'Afternoon',
    2 => 'Evening',
    _ => 'Late-night',
  };

  static final _artistSplitRe = RegExp(r'(?:,|&|•|\bfeat\.?(?:\s+|$)|\bft\.?(?:\s+|$))', caseSensitive: false);

  /// Title + primary artist with brackets, feat. tags and punctuation removed: one key for one song, whatever the source.
  static String _songKey(Track t) {
    final title = t.title
        .toLowerCase()
        .replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' ')
        .replaceAll(RegExp(r'(feat|ft)\.?\s.*$'), ' ')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .trim();
    return '$title|${_normalizeArtist(t.artist)}';
  }

  static String? _albumKey(Track t) {
    final a = t.album?.trim().toLowerCase();
    return a == null || a.isEmpty ? null : '$a|${_normalizeArtist(t.artist)}';
  }

  static String _normalizeArtist(String raw) => raw.split(_artistSplitRe).first.trim().toLowerCase();

  /// Returns all normalized artist keys for a track (primary + featured/collaborating artists).
  static List<String> _artistKeys(Track t) {
    final out = <String>[];
    final seen = <String>{};
    final sources = t.artists.isNotEmpty ? t.artists : [t.artist];
    for (final raw in sources) {
      for (final part in raw.split(_artistSplitRe)) {
        final cleaned = part.trim().toLowerCase();
        if (cleaned.isNotEmpty && seen.add(cleaned)) {
          out.add(cleaned);
        }
      }
    }
    return out;
  }

  static _Script _scriptOf(String text) {
    var jp = 0, kr = 0, latin = 0;
    for (final r in text.runes) {
      if ((r >= 0x3040 && r <= 0x30FF) || (r >= 0x4E00 && r <= 0x9FFF)) {
        jp++;
      } else if (r >= 0xAC00 && r <= 0xD7AF) {
        kr++;
      } else if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
        latin++;
      }
    }
    if (jp >= 2) return _Script.cjk;
    if (kr >= 2) return _Script.hangul;
    if (latin >= 3) return _Script.latin;
    return _Script.other;
  }
}

enum _Script { cjk, hangul, latin, other }
