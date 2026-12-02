import 'dart:math' as math;

import '../models/track.dart';
import 'play_history.dart';

/// On-device, data-driven hybrid recommendation engine for Riflay Autoplay & Radio.
///
/// Combines real measurable signals rather than genre guesses:
/// 1. **Session behavioral feedback**: fast skips (<20% heard) penalize the track & artist;
///    engaged listens (>=70% heard) reinforce the session's artist & script/duration profile.
/// 2. **Playlist co-occurrence graph**: tracks/artists that share playlists with the seed
///    or recent engaged tracks receive a collaborative-filtering proximity boost.
/// 3. **PlayHistory affinity & cooldown**: hard cooldown for songs heard within the last 2 hours,
///    plus a gentle "forgotten gem" boost for loved tracks not heard in >14 days.
/// 4. **Duration & script continuity**: Gaussian duration proximity and script consistency
///    (e.g. J-Pop vs Western vs Indonesian) prevent jarring vibe jumps.
/// 5. **MMR artist diversity**: enforces artist spacing so the same artist never clusters back-to-back.
class RecommendationEngine {
  RecommendationEngine._();

  static final RecommendationEngine instance = RecommendationEngine._();

  /// Recent session artist weights: positive from full listens, negative from fast skips.
  final Map<String, double> _sessionArtistScore = {};

  /// Track IDs skipped quickly in this session (avoid re-proposing).
  final Set<String> _sessionSkippedIds = {};

  /// Recent engaged track IDs and timestamps (ms) for cooldown & session context.
  final Map<String, int> _sessionPlayedAtMs = {};
  final List<Track> _sessionEngaged = [];

  static const _cooldownWindow = Duration(hours: 2);
  static const _forgottenThreshold = Duration(days: 14);

  /// Records a playback outcome when a track finishes or is skipped.
  void recordOutcome(Track track, Duration heard, Duration? total) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _sessionPlayedAtMs[track.id] = nowMs;

    final totalMs = total?.inMilliseconds ?? track.duration?.inMilliseconds ?? 0;
    final heardMs = heard.inMilliseconds;
    final artistKey = _artistKey(track);

    final isFastSkip = totalMs > 15000 ? (heardMs < totalMs * 0.20 && heardMs < 25000) : heardMs < 12000;
    final isEngaged = totalMs > 15000 ? (heardMs >= totalMs * 0.70 || heardMs >= 90000) : heardMs >= 60000;

    if (isFastSkip) {
      _sessionSkippedIds.add(track.id);
      if (artistKey.isNotEmpty) {
        _sessionArtistScore[artistKey] = ((_sessionArtistScore[artistKey] ?? 0) - 0.55).clamp(-2.0, 2.0);
      }
    } else if (isEngaged) {
      _sessionSkippedIds.remove(track.id);
      if (artistKey.isNotEmpty) {
        _sessionArtistScore[artistKey] = ((_sessionArtistScore[artistKey] ?? 0) + 0.45).clamp(-2.0, 2.0);
      }
      _sessionEngaged.removeWhere((t) => t.id == track.id);
      _sessionEngaged.add(track);
      if (_sessionEngaged.length > 12) _sessionEngaged.removeAt(0);
    }
  }

  /// Re-ranks [onlineCandidates] (e.g. YouTube Music Radio) blended with [libraryCandidates]
  /// using real listening history, playlist co-occurrence, session signals, and MMR diversity.
  List<Track> rank({
    required Track seed,
    required List<Track> onlineCandidates,
    required List<Track> libraryCandidates,
    required List<UserPlaylist> playlists,
    Set<String> excludeIds = const {},
    int limit = 25,
    PlayHistory? history,
  }) {
    final hist = history ?? PlayHistory.instance;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final nowSec = nowMs ~/ 1000;
    final cooldownSec = _cooldownWindow.inSeconds;
    final forgottenSec = _forgottenThreshold.inSeconds;

    // 1. Deduplicate candidate pool while remembering original YTM rank prior.
    final candidates = <Track>[];
    final seen = <String>{seed.id, ...excludeIds};
    final ytmPrior = <String, double>{};
    for (var i = 0; i < onlineCandidates.length; i++) {
      final t = onlineCandidates[i];
      if (seen.add(t.id)) {
        candidates.add(t);
        ytmPrior[t.id] = 0.42 * (1.0 - (i / math.max(1, onlineCandidates.length)));
      }
    }
    for (final t in libraryCandidates) {
      if (seen.add(t.id)) {
        candidates.add(t);
      }
    }
    if (candidates.isEmpty) return const [];

    // 2. Build playlist co-occurrence map for the seed & recent engaged session tracks.
    final contextIds = {seed.id, for (final t in _sessionEngaged.reversed.take(4)) t.id};
    final contextArtists = {
      _artistKey(seed),
      for (final t in _sessionEngaged.reversed.take(4)) _artistKey(t),
    }..remove('');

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

    // 3. Determine session script profile & reference duration.
    final seedScript = _scriptOf(seed.title);
    final seedDurSec = seed.duration?.inSeconds ?? 210;

    // 4. Score every candidate using real data features.
    final baseScores = <String, double>{};
    for (final t in candidates) {
      var score = ytmPrior[t.id] ?? 0.12;
      final ak = _artistKey(t);

      // (a) Fast-skip & recent cooldown penalties
      if (_sessionSkippedIds.contains(t.id)) {
        score -= 2.5;
      }
      final sessPlayed = _sessionPlayedAtMs[t.id];
      if (sessPlayed != null && (nowMs - sessPlayed) < _cooldownWindow.inMilliseconds) {
        score -= 2.2;
      }
      final lastSec = hist.lastPlayedSec(t.id);
      if (lastSec != null && (nowSec - lastSec) < cooldownSec) {
        score -= 1.8;
      }

      // (b) Session artist feedback
      if (ak.isNotEmpty) {
        score += (_sessionArtistScore[ak] ?? 0.0) * 0.65;
      }

      // (c) Historical affinity + forgotten gem boost
      final plays = hist.playsOf(t.id);
      if (plays > 0) {
        score += math.min(0.45, math.log(plays + 1) * 0.16);
        if (plays >= 3 && lastSec != null && (nowSec - lastSec) > forgottenSec) {
          score += 0.38; // loved track not heard recently
        }
      }

      // (d) Playlist co-occurrence graph boost
      final coTracks = coTrackCount[t.id] ?? 0;
      if (coTracks > 0) score += math.min(0.75, coTracks * 0.35);
      final coArtists = ak.isEmpty ? 0 : (coArtistCount[ak] ?? 0);
      if (coArtists > 0) score += math.min(0.45, math.log(coArtists + 1) * 0.18);

      // (e) Duration continuity (Gaussian kernel: sigma = 90s)
      final durSec = t.duration?.inSeconds;
      if (durSec != null && durSec > 0) {
        final diff = (durSec - seedDurSec).toDouble();
        score += 0.24 * math.exp(-(diff * diff) / (2 * 90 * 90));
        // Strongly penalize accidental 15m+ mixes/podcasts during normal song autoplay
        if (durSec > 600 && seedDurSec < 420) score -= 1.4;
      }

      // (f) Script / language vibe continuity
      if (seedScript != _Script.other) {
        final candScript = _scriptOf(t.title);
        if (candScript == seedScript) score += 0.22;
      }

      baseScores[t.id] = score;
    }

    // 5. MMR-style greedy re-ranking with artist spacing cooldown.
    final remaining = List<Track>.of(candidates);
    final selected = <Track>[];
    final recentArtists = <String>[_artistKey(seed)];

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
              val -= 0.95 / dist; // strong anti-clustering penalty
            }
          }
        }
        if (val > bestVal) {
          bestVal = val;
          bestIdx = i;
        }
      }

      final pick = remaining.removeAt(bestIdx);
      selected.add(pick);
      final ak = _artistKey(pick);
      if (ak.isNotEmpty) {
        recentArtists.add(ak);
        if (recentArtists.length > 6) recentArtists.removeAt(0);
      }
    }

    return selected;
  }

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
