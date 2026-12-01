import 'dart:math' as math;

import 'protocol.dart';

/// Phases of a Listen Together "Tebak Lagu" (Guess the Song) session.
enum GuessGamePhase { idle, playingClip, guessing, reveal, finished }

/// One player's guess shown live in the round feed.
class GuessEntry {
  const GuessEntry({required this.name, required this.text, required this.correct});

  final String name;
  final String text;
  final bool correct;

  Map<String, dynamic> toJson() => {'name': name, 'text': text, 'correct': correct};

  static GuessEntry? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final name = json['name'], text = json['text'], correct = json['correct'];
    if (name is! String || text is! String || correct is! bool) return null;
    return GuessEntry(name: name, text: text, correct: correct);
  }
}

/// Authoritative snapshot of the Music Quiz broadcast by the Host to every participant.
class GuessGameState {
  const GuessGameState({
    this.phase = GuessGamePhase.idle,
    this.round = 0,
    this.totalRounds = 5,
    this.guessSeconds = 15,
    this.stage = 0,
    this.stageEndsAtMs,
    this.clipVideoId,
    this.clipStartedAtMs,
    this.clipOffsetMs = 0,
    this.revealTrack,
    this.roundWinner,
    this.roundPoints = 0,
    this.scores = const {},
    this.recentGuesses = const [],
    this.catalog = const [],
  });

  /// Clip durations per stage in seconds: 1s -> 10s -> 30s -> Full (0 = full track).
  static const stageDurationsSec = <int>[1, 10, 30, 0];

  /// Base points per stage: earlier guesses earn far more points.
  static const stageBasePoints = <int>[1000, 700, 400, 200];

  /// Max speed bonus per stage.
  static const stageSpeedBonus = <int>[200, 150, 100, 50];

  final GuessGamePhase phase;
  final int round;
  final int totalRounds;
  final int guessSeconds;
  final int stage;
  final int? stageEndsAtMs;
  final String? clipVideoId;
  final int? clipStartedAtMs;
  final int clipOffsetMs;
  final SharedTrack? revealTrack;
  final String? roundWinner;
  final int roundPoints;
  final Map<String, int> scores;
  final List<GuessEntry> recentGuesses;

  /// Alphabetically sorted catalog of `(title, artist)` pairs from everyone's libraries in the room,
  /// used strictly for autocomplete suggestions so players can easily type songs from friends' libraries.
  final List<({String title, String artist})> catalog;

  bool get active => phase != GuessGamePhase.idle;

  /// True while the secret song's cover, title and artist must stay hidden from all player UI surfaces.
  bool get hidingTrack => phase == GuessGamePhase.playingClip || phase == GuessGamePhase.guessing;
  int get clipDurationSec => stageDurationsSec[stage.clamp(0, stageDurationsSec.length - 1)];

  /// Sorted leaderboard entries (highest score first, then alphabetical).
  List<MapEntry<String, int>> get leaderboard {
    final list = scores.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        return cmp != 0 ? cmp : a.key.toLowerCase().compareTo(b.key.toLowerCase());
      });
    return list;
  }

  Map<String, dynamic> toJson() => {
    'phase': phase.name,
    'round': round,
    'totalRounds': totalRounds,
    'guessSeconds': guessSeconds,
    'stage': stage,
    if (stageEndsAtMs != null) 'stageEndsAtMs': stageEndsAtMs,
    if (clipVideoId != null) 'clipVideoId': clipVideoId,
    if (clipStartedAtMs != null) 'clipStartedAtMs': clipStartedAtMs,
    if (clipOffsetMs > 0) 'clipOffsetMs': clipOffsetMs,
    if (revealTrack != null) 'revealTrack': revealTrack!.toJson(),
    if (roundWinner != null) 'roundWinner': roundWinner,
    'roundPoints': roundPoints,
    'scores': scores,
    'recentGuesses': [for (final g in recentGuesses) g.toJson()],
    if (catalog.isNotEmpty)
      'catalog': [
        for (final c in catalog) [c.title, c.artist],
      ],
  };

  static GuessGameState fromJson(Map<String, dynamic> json) {
    final phaseName = json['phase'] as String? ?? 'idle';
    final phase = GuessGamePhase.values.asNameMap()[phaseName] ?? GuessGamePhase.idle;
    final rawScores = json['scores'];
    final scores = <String, int>{};
    if (rawScores is Map) {
      for (final e in rawScores.entries) {
        if (e.key is String && e.value is num) scores[e.key as String] = (e.value as num).toInt();
      }
    }
    final rawGuesses = json['recentGuesses'];
    final guesses = <GuessEntry>[
      if (rawGuesses is List)
        for (final g in rawGuesses) ?GuessEntry.fromJson(g),
    ];
    final rawCatalog = json['catalog'];
    final catalog = <({String title, String artist})>[
      if (rawCatalog is List)
        for (final item in rawCatalog)
          if (item is List && item.length >= 2 && item[0] is String && item[1] is String)
            (title: item[0] as String, artist: item[1] as String),
    ];
    return GuessGameState(
      phase: phase,
      round: (json['round'] as num?)?.toInt() ?? 0,
      totalRounds: (json['totalRounds'] as num?)?.toInt() ?? 5,
      guessSeconds: (json['guessSeconds'] as num?)?.toInt() ?? 15,
      stage: (json['stage'] as num?)?.toInt() ?? 0,
      stageEndsAtMs: (json['stageEndsAtMs'] as num?)?.toInt(),
      clipVideoId: json['clipVideoId'] as String?,
      clipStartedAtMs: (json['clipStartedAtMs'] as num?)?.toInt(),
      clipOffsetMs: ((json['clipOffsetMs'] as num?)?.toInt() ?? 0).clamp(0, 600000),
      revealTrack: SharedTrack.fromJson(json['revealTrack']),
      roundWinner: json['roundWinner'] as String?,
      roundPoints: (json['roundPoints'] as num?)?.toInt() ?? 0,
      scores: scores,
      recentGuesses: guesses,
      catalog: catalog,
    );
  }

  /// Calculates points awarded for a correct guess at [stage] with [remainingFraction] (0..1) of the timer left.
  static int pointsFor({required int stage, required double remainingFraction}) {
    final idx = stage.clamp(0, stageBasePoints.length - 1);
    final bonus = (stageSpeedBonus[idx] * remainingFraction.clamp(0.0, 1.0)).round();
    return stageBasePoints[idx] + bonus;
  }

  /// Picks a smart non-silent starting offset (ms) to skip quiet song/MV intros during 1-second clips.
  static int defaultIntroSkipMs(SharedTrack track) {
    final dur = track.durationMs;
    if (dur == null || dur <= 0) return 8000;
    if (dur < 20000) return 0;
    if (dur < 60000) return (dur * 0.18).round().clamp(3000, 10000);
    return 12000;
  }
}

final _bracketsRe = RegExp(r'\s*[\(\[\{][^\)\]\}]*[\)\]\}]\s*');
final _nonWordRe = RegExp(r'[^\p{L}\p{N}\s]+', unicode: true);
final _spacesRe = RegExp(r'\s+');

/// Normalizes a song title or player guess for forgiving comparison (strips `(feat. ...)`, `[Official Video]`,
/// punctuation, and extra whitespace).
String normalizeGuessTitle(String raw) {
  var s = raw.toLowerCase();
  s = s.replaceAll(_bracketsRe, ' ');
  // Strip trailing " - remastered / radio edit / official audio" suffixes.
  final dash = s.indexOf(' - ');
  if (dash >= 3) s = s.substring(0, dash);
  s = s.replaceAll(_nonWordRe, ' ');
  return s.replaceAll(_spacesRe, ' ').trim();
}

/// Returns true if [guess] matches [actualTitle] (exact normalized match, clean substring for long titles,
/// or small Levenshtein typo tolerance).
bool matchesSongTitle(String guess, String actualTitle) {
  final g = normalizeGuessTitle(guess);
  final t = normalizeGuessTitle(actualTitle);
  if (g.isEmpty || t.isEmpty) return false;
  if (g == t) return true;
  // Also compare full raw stripped of punctuation (in case the title itself uses parentheses meaningfully).
  final gRaw = guess.toLowerCase().replaceAll(_nonWordRe, ' ').replaceAll(_spacesRe, ' ').trim();
  final tRaw = actualTitle.toLowerCase().replaceAll(_nonWordRe, ' ').replaceAll(_spacesRe, ' ').trim();
  if (gRaw == tRaw) return true;
  // Allow slight typo tolerance based on title length.
  final maxDist = t.length >= 10
      ? 2
      : t.length >= 5
      ? 1
      : 0;
  if (maxDist > 0 && _levenshtein(g, t) <= maxDist) return true;
  // Allow matching the main title when guess covers at least 75% of the characters.
  if (g.length >= 4 && t.contains(g) && g.length / t.length >= 0.75) return true;
  return false;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  var curr = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      curr[j] = math.min(math.min(curr[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
    }
    final tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[b.length];
}
