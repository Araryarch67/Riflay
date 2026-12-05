import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'language.dart';

import 'package:flutter/foundation.dart';

import '../models/track.dart';
import 'listen_together/internet.dart';
import 'listen_together/protocol.dart';
import 'web_invites.dart';

/// Maximum tracks sent per person so encrypted MQTT payloads stay fast and reliable.
const maxBlendShareTracks = 80;

/// Payload embedded in Blend QR codes.
String blendQrPayload(String code) {
  final raw = normalizeBlendCode(code) ?? code;
  return Uri(scheme: 'riflay', host: 'blend', queryParameters: {'code': raw}).toString();
}

/// An invite link to the website ([webInviteLink]).
String blendWebLink(String code) => webInviteLink(InviteKind.blend, code);

/// Normalizes a 10-character Blend internet code (uppercase, no spaces/hyphens), or null if invalid.
String? normalizeBlendCode(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();
  return brokerForCode(cleaned) != null ? cleaned : null;
}

/// The Blend code in a link only: `riflay://blend?code=...` (the system opens Riflay with it: the website's "Open in
/// Riflay", a QR) or a [blendWebLink], alone or inside a whole invite message. Null for anything else.
String? blendCodeFromLink(String text) => switch (inviteFromLink(text)) {
  (InviteKind.blend, final code) => code,
  _ => null,
};

/// Extracts a Blend code from a link ([blendCodeFromLink]) or a raw/formatted code.
String? blendCodeFromQr(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return blendCodeFromLink(trimmed) ?? normalizeBlendCode(trimmed);
}

enum BlendPhase { idle, connecting, waitingForPartner, exchanging, ready, error }

enum BlendRole { none, host, guest }

/// What two friends keep after a swap so their saved Blend can update itself: a random secret the host sent inside
/// the encrypted reply (stronger than the short code, as it guards messages kept on the broker for days), the
/// broker, and which side this device is.
class BlendPair {
  const BlendPair({required this.secret, required this.broker, required this.host});

  /// 32 random bytes, base64url.
  final String secret;

  /// Index into [internetBrokers].
  final int broker;
  final bool host;

  Map<String, dynamic> toJson() => {'s': secret, 'b': broker, 'h': host};

  static BlendPair? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final s = raw['s'], b = raw['b'], h = raw['h'];
    if (s is! String || b is! int || h is! bool || b < 0 || b >= internetBrokers.length) return null;
    return BlendPair(secret: s, broker: b, host: h);
  }

  @override
  bool operator ==(Object other) => other is BlendPair && other.secret == secret && other.host == host;

  @override
  int get hashCode => Object.hash(secret, host);
}

String _newPairSecret() {
  final r = Random.secure();
  return base64Url.encode([for (var i = 0; i < 32; i++) r.nextInt(256)]);
}

/// Blending strategy that can be switched live after playlists are exchanged.
enum BlendMode {
  /// Full 4-tier smart algorithm: bridge anchors, mutual-artist picks, artist cooldown & pacing flow.
  smart,

  /// Prioritizes shared songs and mutual artists first for maximum harmony.
  harmony,

  /// Highlights unique artists & fresh picks from each side for maximum music discovery.
  discovery,
}

enum BlendOwner { both, mine, partner }

/// One track inside a Blended playlist, annotated with provenance & algorithm reason.
class BlendTrackEntry {
  const BlendTrackEntry({required this.track, required this.owner, required this.reason, required this.isMutualArtist});

  final Track track;
  final BlendOwner owner;
  final String reason;
  final bool isMutualArtist;
}

/// A single playlist payload shared by one side of a Blend exchange.
class BlendPlaylistPayload {
  const BlendPlaylistPayload({required this.userName, required this.playlistName, required this.tracks});

  final String userName;
  final String playlistName;
  final List<SharedTrack> tracks;

  Map<String, dynamic> toJson() => {
    'user': userName,
    'playlist': playlistName,
    'tracks': [for (final t in tracks.take(maxBlendShareTracks)) t.toJson()],
  };

  static BlendPlaylistPayload? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final user = raw['user'];
    final playlist = raw['playlist'];
    final tracksRaw = raw['tracks'];
    if (user is! String || playlist is! String || tracksRaw is! List) return null;
    final tracks = <SharedTrack>[];
    final seen = <String>{};
    for (final item in tracksRaw.take(maxBlendShareTracks)) {
      final parsed = SharedTrack.fromJson(item);
      if (parsed != null && seen.add(parsed.videoId)) {
        tracks.add(parsed);
      }
    }
    final cleanUser = user.trim();
    final cleanPlaylist = playlist.trim();
    return BlendPlaylistPayload(
      userName: cleanUser.isEmpty ? tr.blendFriend : (cleanUser.length > 48 ? cleanUser.substring(0, 48) : cleanUser),
      playlistName: cleanPlaylist.isEmpty
          ? 'Playlist'
          : (cleanPlaylist.length > 80 ? cleanPlaylist.substring(0, 80) : cleanPlaylist),
      tracks: tracks,
    );
  }
}

/// Internal candidate scored by [BlendEngine].
class _BlendCandidate {
  _BlendCandidate({
    required this.track,
    required this.canonicalKey,
    required this.primaryArtistKey,
    required this.artistKeys,
    required this.owner,
    required this.isMutualArtist,
    required this.reason,
    required this.baseScore,
    required this.durationSec,
    required this.tieBreaker,
  });

  final Track track;
  final String canonicalKey;
  final String primaryArtistKey;
  final Set<String> artistKeys;
  final BlendOwner owner;
  final bool isMutualArtist;
  final String reason;
  final double baseScore;
  final double durationSec;
  final double tieBreaker;
}

/// Result of exchanging and blending two users' playlists.
class BlendResult {
  const BlendResult({
    required this.mine,
    required this.partner,
    required this.mode,
    required this.seed,
    required this.matchPercent,
    required this.matchLabel,
    required this.sharedArtists,
    required this.mutualArtistPickCount,
    required this.sharedTracks,
    required this.entries,
    required this.myTracks,
    required this.partnerTracks,
    this.limit,
    this.jitter = 4.5,
  });

  final BlendPlaylistPayload mine;
  final BlendPlaylistPayload partner;
  final BlendMode mode;
  final int seed;
  final int matchPercent;
  final String matchLabel;
  final List<String> sharedArtists;
  final int mutualArtistPickCount;
  final List<Track> sharedTracks;
  final List<BlendTrackEntry> entries;
  final List<Track> myTracks;
  final List<Track> partnerTracks;

  /// Songs kept from the sequence (a saved Blend shows the day's first [limit]); null keeps them all.
  final int? limit;

  /// How far the seed may move a song in the sequence; a saved Blend uses more, so its daily songs change.
  final double jitter;

  String get myName => mine.userName;
  String get myPlaylistName => mine.playlistName;
  String get partnerName => partner.userName;
  String get partnerPlaylistName => partner.playlistName;
  List<Track> get blendTracks => [for (final e in entries) e.track];
  String get defaultBlendName => '$myName + $partnerName Blend';

  /// Recomputes the sequence with a different [BlendMode] or [seed] without re-exchanging over the network.
  BlendResult remix({BlendMode? mode, int? seed}) => BlendEngine.compute(
    mine: mine,
    partner: partner,
    mode: mode ?? this.mode,
    seed: seed ?? this.seed,
    limit: limit,
    jitter: jitter,
  );
}

/// Multi-signal Music Blending & DJ Sequencing Engine:
/// 1. Fuzzy cross-upload deduplication (strips Official Audio/Video/MV/Lyrics/feat tags).
/// 2. Multi-signal Taste Match (Artist Cosine Similarity + Canonical Song Overlap + Duration Profile).
/// 3. 4-Tier Relevance Scoring (Shared Bridges -> Mutual-Artist Discoveries -> Core Favorites -> Fresh Contrast).
/// 4. Greedy Constraint-Satisfaction Sequencer with Artist Cooldown, Running Fairness Balance,
///    Anchor Bridge Spacing, and Pacing Wave Arc.
abstract final class BlendEngine {
  static final _noiseParens = RegExp(
    r'[\(\[\{][^\)\]\}]*(?:official|audio|video|mv|m\/v|lyrics?|lyric|hd|4k|hq|remaster(?:ed)?|live|visualizer|topic|ver\.?|version|edit|feat\.?|ft\.?)[^\)\]\}]*[\)\]\}]',
    caseSensitive: false,
  );
  static final _featSuffix = RegExp(r'\s+(?:feat\.?|ft\.?|featuring)\s+.*$', caseSensitive: false);
  static final _artistSplit = RegExp(r'\s*(?:,|&|/|;|feat\.?|ft\.?|featuring|\bx\b|\band\b)\s*', caseSensitive: false);
  static final _nonAlnum = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  /// Normalizes a song title to match across different YouTube uploads (Topic vs Official MV vs Audio).
  static String normalizeTitle(String title) {
    var s = title.toLowerCase();
    s = s.replaceAll(_noiseParens, ' ');
    s = s.replaceAll(_featSuffix, ' ');
    s = s.replaceAll(_nonAlnum, ' ').trim();
    return s;
  }

  /// Extracts normalized artist tokens (primary artist first) from an artist credit string.
  static List<(String key, String display)> parseArtists(String artist) {
    final cleaned = artist.replaceAll(RegExp(r'\s*-\s*topic$', caseSensitive: false), '').trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'unknown artist') return const [];
    final parts = cleaned.split(_artistSplit);
    final result = <(String, String)>[];
    final seen = <String>{};
    for (final raw in parts) {
      final display = raw.trim();
      final key = display.toLowerCase().replaceAll(_nonAlnum, ' ').trim();
      if (key.isEmpty || key == 'various artists' || key == 'unknown artist') continue;
      if (seen.add(key)) result.add((key, display));
    }
    return result;
  }

  /// Canonical key combining normalized title + primary artist so duplicate YouTube uploads merge cleanly.
  static String canonicalSongKey(SharedTrack t) {
    final normTitle = normalizeTitle(t.title);
    final artists = parseArtists(t.artist);
    final primaryArtist = artists.isEmpty ? '' : artists.first.$1;
    if (normTitle.isEmpty) return 'id:${t.videoId}';
    return '$normTitle::$primaryArtist';
  }

  static BlendResult compute({
    required BlendPlaylistPayload mine,
    required BlendPlaylistPayload partner,
    BlendMode mode = BlendMode.smart,
    int seed = 42,
    int? limit,
    double jitter = 4.5,
  }) {
    final rng = Random(seed);
    final myList = [for (final t in mine.tracks) t.toTrack()];
    final partnerList = [for (final t in partner.tracks) t.toTrack()];

    // --- 1. Build artist frequency vectors (weighted slightly higher for earlier tracks in playlist) ---
    final myArtistFreq = <String, double>{};
    final partnerArtistFreq = <String, double>{};
    final artistDisplay = <String, String>{};

    void accumulateArtists(List<SharedTrack> tracks, Map<String, double> freq) {
      final n = max(1, tracks.length);
      for (var i = 0; i < tracks.length; i++) {
        // Position weight: 1.0 at top of playlist decaying gently to 0.65 at end
        final posWeight = 1.0 - (0.35 * (i / n));
        final parsed = parseArtists(tracks[i].artist);
        for (var j = 0; j < parsed.length; j++) {
          final (key, display) = parsed[j];
          artistDisplay.putIfAbsent(key, () => display);
          final roleWeight = j == 0 ? 1.0 : 0.55; // Primary artist vs featured artist
          freq[key] = (freq[key] ?? 0.0) + (posWeight * roleWeight);
        }
      }
    }

    accumulateArtists(mine.tracks, myArtistFreq);
    accumulateArtists(partner.tracks, partnerArtistFreq);

    // Cosine similarity between artist frequency vectors
    double dot = 0, normA = 0, normB = 0;
    for (final e in myArtistFreq.entries) {
      normA += e.value * e.value;
      final b = partnerArtistFreq[e.key];
      if (b != null) dot += e.value * b;
    }
    for (final v in partnerArtistFreq.values) {
      normB += v * v;
    }
    final artistCosine = (normA == 0 || normB == 0) ? 0.0 : dot / (sqrt(normA) * sqrt(normB));

    // Shared artists sorted by combined listening affinity (highest first!)
    final sharedArtistKeys = myArtistFreq.keys.where(partnerArtistFreq.containsKey).toList()
      ..sort((a, b) {
        final scoreB = (myArtistFreq[b] ?? 0) + (partnerArtistFreq[b] ?? 0);
        final scoreA = (myArtistFreq[a] ?? 0) + (partnerArtistFreq[a] ?? 0);
        return scoreB.compareTo(scoreA);
      });
    final sharedArtistSet = sharedArtistKeys.toSet();
    final sharedArtistNames = [for (final k in sharedArtistKeys) artistDisplay[k]!];

    // --- 2. Fuzzy + exact song deduplication & shared song detection ---
    final partnerByVideoId = <String, int>{};
    final partnerByCanonical = <String, int>{};
    for (var i = 0; i < partner.tracks.length; i++) {
      final t = partner.tracks[i];
      partnerByVideoId.putIfAbsent(t.videoId, () => i);
      partnerByCanonical.putIfAbsent(canonicalSongKey(t), () => i);
    }

    final sharedTracks = <Track>[];
    final candidates = <_BlendCandidate>[];
    final seenCanonical = <String>{};
    final seenVideoIds = <String>{};
    var mutualArtistPicks = 0;

    final maxMyArtist = myArtistFreq.values.isEmpty ? 1.0 : myArtistFreq.values.reduce(max);
    final maxPartnerArtist = partnerArtistFreq.values.isEmpty ? 1.0 : partnerArtistFreq.values.reduce(max);

    double durationOf(SharedTrack t) => ((t.durationMs ?? 210000) / 1000.0).clamp(60.0, 600.0);

    // Process my tracks (identifying shared songs first)
    for (var i = 0; i < mine.tracks.length; i++) {
      final st = mine.tracks[i];
      final cKey = canonicalSongKey(st);
      if (!seenCanonical.add(cKey) || !seenVideoIds.add(st.videoId)) continue;

      final partnerMatchIdx = partnerByVideoId[st.videoId] ?? partnerByCanonical[cKey];
      final artists = parseArtists(st.artist);
      final artistKeys = {for (final a in artists) a.$1};
      final primaryArtist = artists.isEmpty ? 'unknown:${st.videoId}' : artists.first.$1;
      final isShared = partnerMatchIdx != null;
      final isMutualArtist = artistKeys.any(sharedArtistSet.contains);

      final posAffinity = 1.0 - (0.3 * (i / max(1, mine.tracks.length)));
      final artistAffinity = artists.isEmpty ? 0.3 : ((myArtistFreq[primaryArtist] ?? 0) / maxMyArtist);

      double baseScore;
      String reason;
      if (isShared) {
        sharedTracks.add(st.toTrack());
        baseScore = 100.0 + posAffinity * 15.0;
        reason = 'Kalian berdua suka';
      } else if (isMutualArtist) {
        mutualArtistPicks++;
        final partnerAffinity = artists.isEmpty ? 0.0 : ((partnerArtistFreq[primaryArtist] ?? 0) / maxPartnerArtist);
        baseScore = 76.0 + (artistAffinity + partnerAffinity) * 8.0 + posAffinity * 6.0;
        reason = 'Artis favorit bersama • ${mine.userName}';
      } else {
        baseScore = 48.0 + artistAffinity * 14.0 + posAffinity * 10.0;
        reason = 'Pilihan ${mine.userName}';
      }

      if (mode == BlendMode.discovery && !isShared) {
        baseScore += isMutualArtist ? 0.0 : 28.0; // Boost unique discovery artists
      } else if (mode == BlendMode.harmony && (isShared || isMutualArtist)) {
        baseScore += 18.0;
      }

      candidates.add(
        _BlendCandidate(
          track: st.toTrack(),
          canonicalKey: cKey,
          primaryArtistKey: primaryArtist,
          artistKeys: artistKeys,
          owner: isShared ? BlendOwner.both : BlendOwner.mine,
          isMutualArtist: isMutualArtist,
          reason: reason,
          baseScore: baseScore,
          durationSec: durationOf(st),
          tieBreaker: rng.nextDouble(),
        ),
      );
    }

    // Process partner's remaining unique tracks
    for (var i = 0; i < partner.tracks.length; i++) {
      final st = partner.tracks[i];
      final cKey = canonicalSongKey(st);
      if (!seenCanonical.add(cKey) || !seenVideoIds.add(st.videoId)) continue;

      final artists = parseArtists(st.artist);
      final artistKeys = {for (final a in artists) a.$1};
      final primaryArtist = artists.isEmpty ? 'unknown:${st.videoId}' : artists.first.$1;
      final isMutualArtist = artistKeys.any(sharedArtistSet.contains);

      final posAffinity = 1.0 - (0.3 * (i / max(1, partner.tracks.length)));
      final artistAffinity = artists.isEmpty ? 0.3 : ((partnerArtistFreq[primaryArtist] ?? 0) / maxPartnerArtist);

      double baseScore;
      String reason;
      if (isMutualArtist) {
        mutualArtistPicks++;
        final myAffinity = artists.isEmpty ? 0.0 : ((myArtistFreq[primaryArtist] ?? 0) / maxMyArtist);
        baseScore = 76.0 + (artistAffinity + myAffinity) * 8.0 + posAffinity * 6.0;
        reason = 'Artis favorit bersama • ${partner.userName}';
      } else {
        baseScore = 48.0 + artistAffinity * 14.0 + posAffinity * 10.0;
        reason = 'Pilihan ${partner.userName}';
      }

      if (mode == BlendMode.discovery) {
        baseScore += isMutualArtist ? 0.0 : 28.0;
      } else if (mode == BlendMode.harmony && isMutualArtist) {
        baseScore += 18.0;
      }

      candidates.add(
        _BlendCandidate(
          track: st.toTrack(),
          canonicalKey: cKey,
          primaryArtistKey: primaryArtist,
          artistKeys: artistKeys,
          owner: BlendOwner.partner,
          isMutualArtist: isMutualArtist,
          reason: reason,
          baseScore: baseScore,
          durationSec: durationOf(st),
          tieBreaker: rng.nextDouble(),
        ),
      );
    }

    // --- 3. Multi-signal Taste Match % ---
    final unionSongs = max(1, candidates.length);
    final songOverlap = sharedTracks.length / unionSongs;
    final mutualPickRatio = mutualArtistPicks / unionSongs;

    // Duration pacing similarity (0..1)
    double avgDur(List<SharedTrack> list) =>
        list.isEmpty ? 210.0 : list.fold<double>(0, (s, t) => s + durationOf(t)) / list.length;
    final durDiff = (avgDur(mine.tracks) - avgDur(partner.tracks)).abs();
    final durationAffinity = (1.0 - (durDiff / 180.0)).clamp(0.0, 1.0);

    final composite =
        (artistCosine * 0.52) + (songOverlap * 0.32) + (mutualPickRatio * 0.08) + (durationAffinity * 0.08);
    final int matchPercent;
    if (mine.tracks.isEmpty || partner.tracks.isEmpty) {
      matchPercent = 0;
    } else if (songOverlap >= 0.95 && artistCosine >= 0.95) {
      matchPercent = 100;
    } else {
      // Smooth non-linear curve so meaningful overlap feels rewarding and accurate
      final curved = pow(composite.clamp(0.0, 1.0), 0.72).toDouble();
      matchPercent = (16 + curved * 83).round().clamp(15, 99);
    }

    final matchLabel = switch (matchPercent) {
      >= 88 => 'Soulmate Musik',
      >= 72 => 'Satu Frekuensi',
      >= 55 => 'Harmoni Kuat',
      >= 38 => 'Kombinasi Seru',
      _ => 'Eksplorasi Dunia Baru',
    };

    // --- 4. Greedy Constraint-Satisfaction DJ Sequencer ---
    final sequenced = _sequenceSmartly(candidates, mode: mode, jitter: jitter);

    return BlendResult(
      mine: mine,
      partner: partner,
      mode: mode,
      seed: seed,
      matchPercent: matchPercent,
      matchLabel: matchLabel,
      sharedArtists: sharedArtistNames,
      mutualArtistPickCount: mutualArtistPicks,
      sharedTracks: sharedTracks,
      entries: limit == null || sequenced.length <= limit ? sequenced : sequenced.sublist(0, limit),
      myTracks: myList,
      partnerTracks: partnerList,
      limit: limit,
      jitter: jitter,
    );
  }

  /// Sequences candidates with:
  /// - Artist cooldown (avoids same artist within recent 4-track window)
  /// - Fair running contribution balance (~50/50 mine vs partner)
  /// - Anchor bridge spacing (spreads shared songs evenly in smart mode instead of dumping all at top)
  /// - Smooth duration wave transitions (avoids jarring pacing jumps)
  static List<BlendTrackEntry> _sequenceSmartly(
    List<_BlendCandidate> all, {
    required BlendMode mode,
    double jitter = 4.5,
  }) {
    if (all.isEmpty) return const [];

    final remaining = List<_BlendCandidate>.from(all);
    final chosen = <_BlendCandidate>[];
    final total = remaining.length;

    // Count shared tracks to compute ideal bridge spacing in Smart mode
    final sharedCount = remaining.where((c) => c.owner == BlendOwner.both).length;
    final bridgeInterval = sharedCount <= 1 ? total : max(4, (total / sharedCount).floor());

    var myCount = 0;
    var partnerCount = 0;
    var consecutiveSameOwner = 0;
    BlendOwner? lastExclusiveOwner;
    var lastBridgePos = -bridgeInterval; // Allow track #0 to be a bridge anchor!

    while (remaining.isNotEmpty) {
      final pos = chosen.length;
      final progress = total <= 1 ? 0.5 : pos / (total - 1);
      // Gentle pacing wave: warm opener (~205s), rich middle (~230s), crisp closer (~210s)
      final targetDur = 205.0 + sin(progress * pi) * 30.0;
      final prevDur = chosen.isEmpty ? targetDur : chosen.last.durationSec;

      // Recent artist cooldown window (last 4 tracks)
      final recentWindow = chosen.length <= 4 ? chosen : chosen.sublist(chosen.length - 4);
      final wantsBridgeNow = mode == BlendMode.smart && (pos == 0 || (pos - lastBridgePos) >= bridgeInterval);

      var bestIdx = 0;
      var bestScore = double.negativeInfinity;

      for (var i = 0; i < remaining.length; i++) {
        final cand = remaining[i];
        var score = cand.baseScore;

        // 1. Artist cooldown penalty (strongest penalty for immediate repeat)
        for (var r = 0; r < recentWindow.length; r++) {
          final distFromNow = recentWindow.length - r; // 1 = immediately previous track
          final recent = recentWindow[r];
          final sharesArtist =
              cand.primaryArtistKey == recent.primaryArtistKey || cand.artistKeys.any(recent.artistKeys.contains);
          if (sharesArtist) {
            score -= switch (distFromNow) {
              1 => 65.0,
              2 => 34.0,
              3 => 18.0,
              _ => 9.0,
            };
          }
        }

        // 2. Owner fairness & alternation rhythm
        if (cand.owner == BlendOwner.mine) {
          final deficit = partnerCount - myCount; // positive means we need more of mine
          score += deficit * 14.0;
          if (lastExclusiveOwner == BlendOwner.mine) {
            score -= consecutiveSameOwner >= 2 ? 42.0 : 16.0;
          }
        } else if (cand.owner == BlendOwner.partner) {
          final deficit = myCount - partnerCount;
          score += deficit * 14.0;
          if (lastExclusiveOwner == BlendOwner.partner) {
            score -= consecutiveSameOwner >= 2 ? 42.0 : 16.0;
          }
        } else {
          // Shared bridge song
          if (mode == BlendMode.smart) {
            if (wantsBridgeNow) {
              score += 36.0; // Anchor bridge right here!
            } else if (pos - lastBridgePos <= 2) {
              score -= 32.0; // Spread shared songs out instead of clumping
            }
          } else if (mode == BlendMode.discovery) {
            score -= 18.0; // Save shared songs for breathing room later
          }
        }

        // 3. Smooth duration / pacing flow
        final jump = (cand.durationSec - prevDur).abs();
        final waveDiff = (cand.durationSec - targetDur).abs();
        score -= (jump / 45.0).clamp(0.0, 6.0);
        score -= (waveDiff / 60.0).clamp(0.0, 4.0);

        // 4. Deterministic slight jitter for remix/reshuffle variety
        score += cand.tieBreaker * jitter;

        if (score > bestScore) {
          bestScore = score;
          bestIdx = i;
        }
      }

      final pick = remaining.removeAt(bestIdx);
      chosen.add(pick);

      if (pick.owner == BlendOwner.both) {
        lastBridgePos = pos;
        consecutiveSameOwner = 0;
      } else {
        if (pick.owner == BlendOwner.mine) {
          myCount++;
        } else {
          partnerCount++;
        }
        if (lastExclusiveOwner == pick.owner) {
          consecutiveSameOwner++;
        } else {
          lastExclusiveOwner = pick.owner;
          consecutiveSameOwner = 1;
        }
      }
    }

    return [
      for (final c in chosen)
        BlendTrackEntry(track: c.track, owner: c.owner, reason: c.reason, isMutualArtist: c.isMutualArtist),
    ];
  }
}

/// Manages a standalone end-to-end encrypted Blend Playlist code exchange over Riflay's MQTT relay.
class BlendSession extends ChangeNotifier {
  BlendPhase _phase = BlendPhase.idle;
  BlendRole _role = BlendRole.none;
  String? _rawCode;
  String? _error;
  BlendResult? _result;
  BlendPair? _pair;

  InternetLink? _link;
  InternetRoomKeys? _keys;
  final _replayGuard = InternetReplayGuard();
  StreamSubscription<(String, Uint8List)>? _sub;
  Timer? _presenceTimer;
  Timer? _timeoutTimer;
  int _generation = 0;

  BlendPhase get phase => _phase;
  BlendRole get role => _role;
  String? get rawCode => _rawCode;
  String? get formattedCode => _rawCode == null ? null : formatInternetCode(_rawCode!);
  String? get qrPayload => _rawCode == null ? null : blendQrPayload(_rawCode!);
  String? get error => _error;
  BlendResult? get result => _result;

  /// After a swap with a friend on this version: what lets the saved Blend update itself. Null with an older one.
  BlendPair? get pair => _pair;

  static InternetRoomKeys _keysFor(String rawCode) =>
      InternetRoomKeys.fromStretchedSecret(utf8.encode(rawCode), label: 'riflay-blend-v1', base: 'riflay/b1');

  /// Extracts unique shareable YouTube tracks (up to [maxBlendShareTracks]) from [tracks].
  static List<SharedTrack> extractShareable(Iterable<Track> tracks) {
    final result = <SharedTrack>[];
    final seen = <String>{};
    for (final t in tracks) {
      final shared = SharedTrack.of(t);
      if (shared != null && seen.add(shared.videoId)) {
        result.add(shared);
        if (result.length >= maxBlendShareTracks) break;
      }
    }
    return result;
  }

  /// Switches the live Blend mode (Smart / Harmony / Discovery) without re-exchanging playlists.
  void setMode(BlendMode mode) {
    final current = _result;
    if (current == null || current.mode == mode) return;
    _result = current.remix(mode: mode);
    notifyListeners();
  }

  /// Re-sequences the Blend with a new seed while preserving all smart DJ rules.
  void remixFlow() {
    final current = _result;
    if (current == null) return;
    _result = current.remix(seed: current.seed + 17);
    notifyListeners();
  }

  /// Host: generates a Blend code and waits for a friend to join and exchange playlists.
  Future<void> hostBlend({required String userName, required String playlistName, required List<Track> tracks}) async {
    final shareable = extractShareable(tracks);
    if (shareable.isEmpty) {
      _setError(tr.blendErrNoOnline);
      return;
    }

    await reset();
    final gen = ++_generation;
    _role = BlendRole.host;
    _phase = BlendPhase.connecting;
    _error = null;
    notifyListeners();

    final mine = BlendPlaylistPayload(
      userName: userName.trim().isEmpty ? tr.blendFriend : userName.trim(),
      playlistName: playlistName.trim().isEmpty ? 'Playlist' : playlistName.trim(),
      tracks: shareable,
    );

    final random = Random.secure();
    final order = List<int>.generate(internetBrokers.length, (i) => i)..shuffle(random);
    InternetLink? opened;
    String? chosenCode;
    var chosenBroker = 0;
    InternetRoomKeys? chosenKeys;

    for (final brokerIndex in order) {
      if (gen != _generation) return;
      final code = newInternetCode(brokerIndex, random);
      final keys = _keysFor(code);
      try {
        opened = await InternetLink.open(internetBrokers[brokerIndex], will: keys.presenceTopic);
        chosenCode = code;
        chosenBroker = brokerIndex;
        chosenKeys = keys;
        break;
      } catch (e) {
        debugPrint('BlendSession host (${internetBrokers[brokerIndex].host}): $e');
      }
    }

    if (gen != _generation) {
      await opened?.close();
      return;
    }

    if (opened == null || chosenCode == null || chosenKeys == null) {
      _setError('Tidak dapat terhubung ke server relay. Periksa koneksi internet kamu.');
      return;
    }

    _link = opened;
    _rawCode = chosenCode;
    _keys = chosenKeys;
    _phase = BlendPhase.waitingForPartner;
    notifyListeners();

    final joinTopic = chosenKeys.topic('join');
    opened.subscribe(joinTopic);

    void announce() {
      if (gen != _generation || _link == null || !_link!.isUp) return;
      _link!.publish(
        chosenKeys!.presenceTopic,
        InternetCrypto.encrypt(chosenKeys.key, chosenKeys.presenceTopic, 'open'),
        retain: true,
      );
    }

    announce();
    _presenceTimer = Timer.periodic(internetPresenceEvery, (_) => announce());

    _sub = opened.messages.stream.listen((event) {
      if (gen != _generation || _phase == BlendPhase.ready) return;
      if (event.$1 != joinTopic || event.$2.isEmpty) return;
      final decrypted = InternetCrypto.decrypt(chosenKeys!.key, event.$1, event.$2, replayGuard: _replayGuard);
      if (decrypted == null) return;
      try {
        final decoded = jsonDecode(decrypted.message);
        if (decoded is! Map<String, dynamic> || decoded['t'] != 'offer') return;
        final peerId = decoded['peerId'];
        if (peerId is! String || peerId.isEmpty) return;
        final partner = BlendPlaylistPayload.fromJson(decoded['payload']);
        if (partner == null) return;

        // One-shot burn: immediately clear retained presence so the Blend code cannot be reused
        _presenceTimer?.cancel();
        _presenceTimer = null;
        opened!.publish(chosenKeys.presenceTopic, Uint8List(0), retain: true);

        // Send our playlist back to the guest
        final replyTopic = chosenKeys.topic('reply/$peerId');
        final secret = _newPairSecret();
        final replyJson = jsonEncode({'t': 'reply', 'payload': mine.toJson(), 'pair': secret});
        _pair = BlendPair(secret: secret, broker: chosenBroker, host: true);
        opened.publish(replyTopic, InternetCrypto.encrypt(chosenKeys.key, replyTopic, replyJson, id: peerId));

        _result = BlendEngine.compute(mine: mine, partner: partner);
        _phase = BlendPhase.ready;
        notifyListeners();
        // Close transport after giving the reply a brief moment to flush
        unawaited(
          Future<void>.delayed(const Duration(seconds: 2)).then((_) {
            if (gen == _generation) unawaited(_teardownLink());
          }),
        );
      } catch (e) {
        debugPrint('BlendSession host parse error: $e');
      }
    });

    unawaited(
      opened.down.then((_) {
        if (gen == _generation && _phase == BlendPhase.waitingForPartner) {
          _setError(tr.blendErrDisconnected);
        }
      }),
    );
  }

  /// Guest: enters a friend's Blend code, sends own playlist, and receives theirs.
  Future<void> joinBlend({
    required String codeInput,
    required String userName,
    required String playlistName,
    required List<Track> tracks,
  }) async {
    // A pasted invite link or message works as well as the code itself.
    final normalized = blendCodeFromQr(codeInput);
    if (normalized == null) {
      _setError(tr.blendErrInvalidCode);
      return;
    }
    final broker = brokerForCode(normalized);
    if (broker == null) {
      _setError(tr.blendErrUnknownCode);
      return;
    }
    final shareable = extractShareable(tracks);
    if (shareable.isEmpty) {
      _setError(tr.blendErrPickedNoOnline);
      return;
    }

    await reset();
    final gen = ++_generation;
    _role = BlendRole.guest;
    _rawCode = normalized;
    _phase = BlendPhase.connecting;
    _error = null;
    notifyListeners();

    final mine = BlendPlaylistPayload(
      userName: userName.trim().isEmpty ? tr.blendFriend : userName.trim(),
      playlistName: playlistName.trim().isEmpty ? 'Playlist' : playlistName.trim(),
      tracks: shareable,
    );

    final keys = _keysFor(normalized);
    final peerId = randomInternetId();
    final InternetLink opened;
    try {
      opened = await InternetLink.open(broker, timeout: const Duration(seconds: 12));
    } catch (e) {
      debugPrint('BlendSession guest (${broker.host}): $e');
      if (gen == _generation) {
        _setError('Tidak dapat terhubung ke server relay. Periksa koneksi internet kamu.');
      }
      return;
    }

    if (gen != _generation) {
      await opened.close();
      return;
    }

    _link = opened;
    _keys = keys;
    final replyTopic = keys.topic('reply/$peerId');
    final joinTopic = keys.topic('join');
    var offerSent = false;

    void sendOffer() {
      if (offerSent || gen != _generation || !opened.isUp) return;
      offerSent = true;
      _phase = BlendPhase.exchanging;
      notifyListeners();
      final offerJson = jsonEncode({'t': 'offer', 'peerId': peerId, 'payload': mine.toJson()});
      opened.publish(joinTopic, InternetCrypto.encrypt(keys.key, joinTopic, offerJson, id: peerId));
    }

    _sub = opened.messages.stream.listen((event) {
      if (gen != _generation || _phase == BlendPhase.ready) return;
      if (event.$1 == keys.presenceTopic) {
        if (!offerSent && InternetCrypto.decrypt(keys.key, event.$1, event.$2)?.message == 'open') {
          sendOffer();
        }
        return;
      }
      if (event.$1 == replyTopic && event.$2.isNotEmpty) {
        final decrypted = InternetCrypto.decrypt(keys.key, event.$1, event.$2, replayGuard: _replayGuard);
        if (decrypted == null || decrypted.id != peerId) return;
        try {
          final decoded = jsonDecode(decrypted.message);
          if (decoded is! Map<String, dynamic> || decoded['t'] != 'reply') return;
          final partner = BlendPlaylistPayload.fromJson(decoded['payload']);
          if (partner == null) return;
          final secret = decoded['pair'];
          final brokerIndex = internetBrokers.indexOf(broker);
          if (secret is String && secret.length >= 40 && brokerIndex >= 0) {
            _pair = BlendPair(secret: secret, broker: brokerIndex, host: false);
          }
          _timeoutTimer?.cancel();
          _result = BlendEngine.compute(mine: mine, partner: partner);
          _phase = BlendPhase.ready;
          notifyListeners();
          unawaited(_teardownLink());
        } catch (e) {
          debugPrint('BlendSession guest parse error: $e');
        }
      }
    });

    opened.subscribe(replyTopic);
    opened.subscribe(keys.presenceTopic);

    _timeoutTimer = Timer(const Duration(seconds: 16), () {
      if (gen != _generation || _phase == BlendPhase.ready) return;
      if (!offerSent) {
        _setError(tr.blendErrNotFound);
      } else {
        _setError('Waktu pertukaran playlist habis. Coba ulangi lagi.');
      }
      unawaited(_teardownLink());
    });

    unawaited(
      opened.down.then((_) {
        if (gen == _generation && _phase != BlendPhase.ready && _phase != BlendPhase.error) {
          _setError('Koneksi terputus saat menghubungkan Blend.');
        }
      }),
    );
  }

  void _setError(String message) {
    _error = message;
    _phase = BlendPhase.error;
    notifyListeners();
  }

  Future<void> _teardownLink() async {
    _presenceTimer?.cancel();
    _presenceTimer = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final keys = _keys;
    final link = _link;
    if (_role == BlendRole.host && keys != null && link != null && link.isUp) {
      link.publish(keys.presenceTopic, Uint8List(0), retain: true);
    }
    await _sub?.cancel();
    _sub = null;
    _link = null;
    _keys = null;
    await link?.close();
  }

  /// Resets the session back to idle and closes any active connection.
  Future<void> reset() async {
    _generation++;
    await _teardownLink();
    _phase = BlendPhase.idle;
    _role = BlendRole.none;
    _rawCode = null;
    _error = null;
    _result = null;
    _pair = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_teardownLink());
    super.dispose();
  }
}
