import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import 'audio_analysis.dart';
import 'play_history.dart';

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

  /// Conditional Markov probability P(toArtist | fromArtist) in `0..1`.
  double artistTransitionProb(String fromArtist, String toArtist) {
    final total = artistOutgoingTotals[fromArtist] ?? 0;
    if (total < 2) return 0;
    final count = artistTransitions[fromArtist]?[toArtist] ?? 0;
    return count / total;
  }

  /// Conditional Markov probability P(toTrack | fromTrack) in `0..1`.
  double trackTransitionProb(String fromId, String toId) {
    final total = trackOutgoingTotals[fromId] ?? 0;
    if (total < 1) return 0;
    final count = trackTransitions[fromId]?[toId] ?? 0;
    return count / total;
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
    // Log-dampened lift capped smoothly to [-0.3, +0.45].
    return (math.log(math.max(0.25, lift)) * 0.35).clamp(-0.30, 0.45);
  }
}

/// On-device, data-driven hybrid recommendation engine for Riflay Autoplay & Radio.
///
/// Zero genre guesswork — ranks every candidate from real measurable signals:
/// 1. **Persistent Markov Session Graph** (`PlayHistory`): learns real track→track and
///    artist→artist sequential listening transitions within 20-minute sessions.
/// 2. **Circadian Time-of-Day Taste Profile**: calculates TF-IDF/lift affinity for
///    Morning / Afternoon / Evening / Late Night from historical timestamps.
/// 3. **Persistent Skip & Completion Profile**: remembers long-term skip penalties across
///    app restarts (`SharedPreferences`) + historical average listening time per track.
/// 4. **Playlist Co-occurrence Graph**: collaborative-filtering proximity across user playlists.
/// 5. **Acoustic Energy Continuity** (`AudioAnalysis`): matches EBU R128 loudness (`lufs`)
///    and dynamic range (`dr`) when available, plus Gaussian duration continuity.
/// 6. **MMR Artist Anti-Clustering & Hard Cooldown**: prevents 2-hour repeats and consecutive
///    same-artist fatigue while surfacing forgotten gems (>14 days untouched).
class RecommendationEngine {
  RecommendationEngine._();

  static final RecommendationEngine instance = RecommendationEngine._();

  static const _skipPrefsKey = 'rec.persistentSkips.v1';
  static const _cooldownWindow = Duration(hours: 2);
  static const _forgottenThreshold = Duration(days: 14);
  static const _sessionGapSec = 20 * 60; // 20 minutes between consecutive plays = same session

  /// Real-time session artist weights: positive from full listens, negative from fast skips.
  final Map<String, double> _sessionArtistScore = {};

  /// Track IDs skipped quickly in this session.
  final Set<String> _sessionSkippedIds = {};

  /// Persistent cross-session skip counts (decayed when user listens to the track fully).
  final Map<String, int> _persistentTrackSkips = {};
  final Map<String, int> _persistentArtistSkips = {};
  bool _prefsLoaded = false;

  /// Recent played timestamps (ms) and engaged context tracks for this session.
  final Map<String, int> _sessionPlayedAtMs = {};
  final List<Track> _sessionEngaged = [];

  /// Cached PlayHistory behavioral profile, invalidated automatically on `history.revision`.
  _HistoryProfile? _cachedProfile;

  /// Loads persistent skip telemetry once (safe to call repeatedly; never throws).
  Future<void> ensureLoaded() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_skipPrefsKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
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
    } catch (_) {}
  }

  void _savePersistentSkips() {
    unawaited(() async {
      try {
        // Keep bounded to the 300 most-skipped tracks & 150 artists.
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

  /// Resets in-memory session state (useful for tests).
  void resetSessionForTest() {
    _sessionArtistScore.clear();
    _sessionSkippedIds.clear();
    _persistentTrackSkips.clear();
    _persistentArtistSkips.clear();
    _sessionPlayedAtMs.clear();
    _sessionEngaged.clear();
    _cachedProfile = null;
  }

  /// Records a playback outcome when a track finishes or is skipped.
  void recordOutcome(Track track, Duration heard, Duration? total, {DateTime? now}) {
    unawaited(ensureLoaded());
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    _sessionPlayedAtMs[track.id] = nowMs;

    final totalMs = total?.inMilliseconds ?? track.duration?.inMilliseconds ?? 0;
    final heardMs = heard.inMilliseconds;
    final artistKey = _artistKey(track);

    final isFastSkip = totalMs > 15000 ? (heardMs < totalMs * 0.20 && heardMs < 25000) : heardMs < 12000;
    final isEngaged = totalMs > 15000 ? (heardMs >= totalMs * 0.70 || heardMs >= 90000) : heardMs >= 60000;

    if (isFastSkip) {
      _sessionSkippedIds.add(track.id);
      _persistentTrackSkips[track.id] = math.min(10, (_persistentTrackSkips[track.id] ?? 0) + 1);
      if (artistKey.isNotEmpty) {
        _sessionArtistScore[artistKey] = ((_sessionArtistScore[artistKey] ?? 0) - 0.55).clamp(-2.0, 2.0);
        _persistentArtistSkips[artistKey] = math.min(10, (_persistentArtistSkips[artistKey] ?? 0) + 1);
      }
      _savePersistentSkips();
    } else if (isEngaged) {
      _sessionSkippedIds.remove(track.id);
      // Forgive prior skip penalty when the user intentionally listens fully!
      final prevTrackSkips = _persistentTrackSkips[track.id] ?? 0;
      if (prevTrackSkips > 0) {
        if (prevTrackSkips <= 1) {
          _persistentTrackSkips.remove(track.id);
        } else {
          _persistentTrackSkips[track.id] = prevTrackSkips - 1;
        }
        _savePersistentSkips();
      }
      if (artistKey.isNotEmpty) {
        _sessionArtistScore[artistKey] = ((_sessionArtistScore[artistKey] ?? 0) + 0.45).clamp(-2.0, 2.0);
        final prevArtistSkips = _persistentArtistSkips[artistKey] ?? 0;
        if (prevArtistSkips > 0) {
          if (prevArtistSkips <= 1) {
            _persistentArtistSkips.remove(artistKey);
          } else {
            _persistentArtistSkips[artistKey] = prevArtistSkips - 1;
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
  }) {
    unawaited(ensureLoaded());
    final hist = history ?? PlayHistory.instance;
    final profile = _profileFor(hist);
    final clock = now ?? DateTime.now();
    final nowMs = clock.millisecondsSinceEpoch;
    final nowSec = nowMs ~/ 1000;
    final bucket = _circadianBucket(clock.hour);
    final cooldownSec = _cooldownWindow.inSeconds;
    final forgottenSec = _forgottenThreshold.inSeconds;

    // 1. Deduplicate candidate pool while recording YTM neural rank prior.
    final candidates = <Track>[];
    final seen = <String>{seed.id, ...excludeIds};
    final ytmPrior = <String, double>{};
    for (var i = 0; i < onlineCandidates.length; i++) {
      final t = onlineCandidates[i];
      if (seen.add(t.id)) {
        candidates.add(t);
        ytmPrior[t.id] = 0.40 * (1.0 - (i / math.max(1, onlineCandidates.length)));
      }
    }
    for (final t in libraryCandidates) {
      if (seen.add(t.id)) {
        candidates.add(t);
      }
    }
    if (candidates.isEmpty) return const [];

    // 2. Build playlist co-occurrence graph for seed & recent engaged tracks.
    final contextTracks = <Track>[seed, ..._sessionEngaged.reversed.take(4)];
    final contextIds = {for (final t in contextTracks) t.id};
    final contextArtists = {for (final t in contextTracks) _artistKey(t)}..remove('');

    final coTrackCount = <String, int>{};
    final coArtistCount = <String, int>{};
    for (final pl in playlists) {
      final matchesContext = pl.tracks.any(
        (t) => contextIds.contains(t.id) || contextArtists.contains(_artistKey(t)),
      );
      if (!matchesContext) continue;
      for (final t in pl.tracks) {
        coTrackCount[t.id] = (coTrackCount[t.id] ?? 0) + 1;
        final ak = _artistKey(t);
        if (ak.isNotEmpty) coArtistCount[ak] = (coArtistCount[ak] ?? 0) + 1;
      }
    }

    // 3. Acoustic reference profile (LUFS & Dynamic Range) + script/duration reference.
    AudioReport? lookupReport(Track t) {
      if (audioReportOf != null) return audioReportOf(t);
      final path = AudioAnalysis.fileOf(t);
      return path == null ? null : AudioAnalysis.savedFor(path);
    }

    final seedReport = lookupReport(seed);
    final seedArtist = _artistKey(seed);
    final seedScript = _scriptOf(seed.title);
    final seedDurSec = seed.duration?.inSeconds ?? 210;

    // 4. Multi-signal data scoring for every candidate.
    final baseScores = <String, double>{};
    final topReasons = <String, String>{};

    for (final t in candidates) {
      var score = ytmPrior[t.id] ?? 0.12;
      var bestFactor = ytmPrior.containsKey(t.id) ? 0.30 : 0.10;
      var reason = ytmPrior.containsKey(t.id) ? 'Related radio' : 'From your library';
      void noteFactor(double delta, String label) {
        if (delta > bestFactor) {
          bestFactor = delta;
          reason = label;
        }
      }

      final ak = _artistKey(t);

      // (a) Session + Persistent skip & 2-hour cooldown penalties
      if (_sessionSkippedIds.contains(t.id)) {
        score -= 2.6;
      }
      final pTrackSkips = _persistentTrackSkips[t.id] ?? 0;
      if (pTrackSkips > 0) {
        score -= math.min(1.6, pTrackSkips * 0.45);
      }
      final pArtistSkips = ak.isEmpty ? 0 : (_persistentArtistSkips[ak] ?? 0);
      if (pArtistSkips >= 2) {
        score -= math.min(0.95, (pArtistSkips - 1) * 0.25);
      }
      final sessPlayed = _sessionPlayedAtMs[t.id];
      if (sessPlayed != null && (nowMs - sessPlayed) < _cooldownWindow.inMilliseconds) {
        score -= 2.2;
      }
      final lastSec = hist.lastPlayedSec(t.id);
      if (lastSec != null && (nowSec - lastSec) < cooldownSec) {
        score -= 1.8;
      }

      // (b) Markov sequential transition probability from PlayHistory
      var markovBoost = 0.0;
      final directTrackProb = profile.trackTransitionProb(seed.id, t.id);
      if (directTrackProb > 0) {
        markovBoost += math.min(0.95, directTrackProb * 1.6);
      }
      if (seedArtist.isNotEmpty && ak.isNotEmpty) {
        final artistProb = profile.artistTransitionProb(seedArtist, ak);
        if (artistProb > 0) {
          markovBoost += math.min(0.70, artistProb * 1.3);
        }
      }
      if (markovBoost > 0) {
        score += markovBoost;
        noteFactor(markovBoost, 'Frequently played after ${seed.artist}');
      }

      // (c) Circadian time-of-day affinity (Morning / Afternoon / Evening / Late Night)
      if (ak.isNotEmpty) {
        final lift = profile.circadianLift(ak, bucket);
        score += lift;
        if (lift > 0.18) noteFactor(lift, '${_bucketLabel(bucket)} favorite');
      }

      // (d) Real-time session artist feedback
      if (ak.isNotEmpty) {
        final sessBoost = (_sessionArtistScore[ak] ?? 0.0) * 0.65;
        score += sessBoost;
        if (sessBoost > 0.25) noteFactor(sessBoost, 'Matches your session');
      }

      // (e) Historical completion quality + forgotten gem boost
      final plays = hist.playsOf(t.id);
      if (plays > 0) {
        score += math.min(0.45, math.log(plays + 1) * 0.15);
        final avgHeard = profile.avgHeardSecByTrack[t.id];
        final durSec = t.duration?.inSeconds ?? 0;
        if (avgHeard != null && durSec > 30) {
          final completionRatio = (avgHeard / durSec).clamp(0.0, 1.0);
          // Reward tracks consistently listened to completion, penalize habitually abandoned ones.
          score += (completionRatio - 0.45) * 0.50;
        }
        if (plays >= 3 && lastSec != null && (nowSec - lastSec) > forgottenSec) {
          score += 0.42;
          noteFactor(0.42, 'Forgotten gem');
        }
      }

      // (f) Playlist co-occurrence graph boost
      final coTracks = coTrackCount[t.id] ?? 0;
      final coArtists = ak.isEmpty ? 0 : (coArtistCount[ak] ?? 0);
      final coBoost = math.min(0.75, coTracks * 0.35) + math.min(0.42, math.log(coArtists + 1) * 0.17);
      if (coBoost > 0) {
        score += coBoost;
        noteFactor(coBoost, 'From your playlists');
      }

      // (g) Acoustic energy continuity (EBU R128 LUFS + Dynamic Range from AudioAnalysis)
      if (seedReport != null) {
        final candReport = lookupReport(t);
        if (candReport != null) {
          var acousticBoost = 0.0;
          if (seedReport.lufs != null && candReport.lufs != null) {
            final lufsDiff = (seedReport.lufs! - candReport.lufs!).abs();
            // Smooth Gaussian match within ±4 LUFS; gentle penalty beyond 8 LUFS.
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

      // (h) Duration & script continuity
      final durSec = t.duration?.inSeconds;
      if (durSec != null && durSec > 0) {
        final diff = (durSec - seedDurSec).toDouble();
        score += 0.22 * math.exp(-(diff * diff) / (2 * 90 * 90));
        if (durSec > 600 && seedDurSec < 420) score -= 1.4;
      }
      if (seedScript != _Script.other && _scriptOf(t.title) == seedScript) {
        score += 0.20;
      }

      baseScores[t.id] = score;
      topReasons[t.id] = reason;
    }

    // 5. MMR-style greedy re-ranking with artist spacing cooldown.
    final remaining = List<Track>.of(candidates);
    final selected = <ScoredRecommendation>[];
    final recentArtists = <String>[seedArtist];

    while (remaining.isNotEmpty && selected.length < limit) {
      var bestIdx = 0;
      var bestVal = double.negativeInfinity;

      for (var i = 0; i < remaining.length; i++) {
        final t = remaining[i];
        var val = baseScores[t.id] ?? 0.0;
        final ak = _artistKey(t);
        if (ak.isNotEmpty) {
          final lastPos = recentArtists.lastIndexOf(ak);
          if (lastPos >= 0) {
            final dist = recentArtists.length - lastPos;
            if (dist <= 3) {
              val -= 0.95 / dist;
            }
          }
        }
        if (val > bestVal) {
          bestVal = val;
          bestIdx = i;
        }
      }

      final pick = remaining.removeAt(bestIdx);
      selected.add(
        ScoredRecommendation(
          track: pick,
          score: bestVal,
          reason: topReasons[pick.id] ?? 'Recommended',
        ),
      );
      final ak = _artistKey(pick);
      if (ak.isNotEmpty) {
        recentArtists.add(ak);
        if (recentArtists.length > 6) recentArtists.removeAt(0);
      }
    }

    return selected;
  }

  /// Lazily distills Markov transition graph, circadian buckets, and average listening
  /// durations from the most recent 3,000 plays in [hist].
  _HistoryProfile _profileFor(PlayHistory hist) {
    final cached = _cachedProfile;
    if (cached != null && cached.revision == hist.revision) return cached;

    final artistTransitions = <String, Map<String, int>>{};
    final artistOutgoing = <String, int>{};
    final trackTransitions = <String, Map<String, int>>{};
    final trackOutgoing = <String, int>{};
    final circadianArtists = List.generate(4, (_) => <String, int>{});
    final circadianTotals = List<int>.filled(4, 0);
    final artistTotals = <String, int>{};
    final heardSum = <String, int>{};
    final heardCount = <String, int>{};

    final total = hist.length;
    final startIdx = math.max(0, total - 3000);
    String? prevTrackKey;
    String? prevArtist;
    int? prevAtSec;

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
    );
    _cachedProfile = built;
    return built;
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

  static String _normalizeArtist(String raw) => raw.split(RegExp(r'[,&•]')).first.trim().toLowerCase();

  static String _artistKey(Track t) => (t.artists.firstOrNull ?? t.artist).trim().toLowerCase();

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
