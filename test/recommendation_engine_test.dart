import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/audio_analysis_core.dart';
import 'package:riflay/services/play_history.dart';
import 'package:riflay/services/recommendation_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track _track(String id, String title, String artist, {Duration duration = const Duration(minutes: 3, seconds: 20)}) =>
    Track(id: id, uri: Uri.parse('https://example.com/$id'), title: title, artist: artist, duration: duration);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RecommendationEngine.instance.resetSessionForTest();
  });

  test('Markov transition graph boosts artists frequently played after the seed', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Tarot', '.Feast');
    final followA = _track('a', 'Evaluasi', 'Hindia');
    final other = _track('b', 'Random Song', 'Someone Else');

    final base = DateTime(2026, 11, 1, 20, 0);
    // Simulate 4 past sessions where Hindia immediately followed .Feast (3 minutes later)
    for (var i = 0; i < 4; i++) {
      final t0 = base.add(Duration(days: i));
      hist.record(seed, const Duration(minutes: 3), at: t0);
      hist.record(followA, const Duration(minutes: 3), at: t0.add(const Duration(minutes: 3)));
    }

    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [other, followA],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      now: DateTime(2026, 12, 2, 20, 0),
    );
    expect(ranked.first.id, followA.id);
  });

  test('Fast skips penalize track & artist while full listens boost engaged artists', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Song 0', 'Artist Seed');
    final skipped = _track('skip', 'Annoying Track', 'Skipped Artist');
    final loved = _track('love', 'Great Track', 'Loved Artist');

    RecommendationEngine.instance.recordOutcome(
      skipped,
      const Duration(seconds: 6),
      const Duration(minutes: 3),
    );
    RecommendationEngine.instance.recordOutcome(
      loved,
      const Duration(minutes: 3),
      const Duration(minutes: 3, seconds: 10),
    );

    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [skipped, loved],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      now: DateTime(2026, 12, 2, 15, 0),
    );
    expect(ranked.first.id, loved.id);
  });

  test('Acoustic energy continuity matches similar LUFS & dynamic range', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Acoustic Ballad', 'Artist A');
    final chill = _track('chill', 'Soft Guitar', 'Artist B');
    final loud = _track('loud', 'Heavy Metal', 'Artist C');

    final reports = <String, AudioReport>{
      'seed': const AudioReport(lufs: -17.5, peakDb: -2.0, dr: 12, rate: 44100),
      'chill': const AudioReport(lufs: -16.8, peakDb: -2.5, dr: 11, rate: 44100),
      'loud': const AudioReport(lufs: -6.2, peakDb: -0.1, dr: 4, rate: 44100),
    };

    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [loud, chill],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      audioReportOf: (t) => reports[t.id],
    );
    expect(ranked.first.id, chill.id);
  });

  test('MMR diversity prevents consecutive clustering of the same artist', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Intro', 'Seed Artist');
    final a1 = _track('a1', 'Hit 1', 'Same Artist');
    final a2 = _track('a2', 'Hit 2', 'Same Artist');
    final b1 = _track('b1', 'Fresh Song', 'Different Artist');

    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [a1, a2, b1],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
    );
    // a1 is picked first, then b1 is promoted before a2 due to artist spacing cooldown.
    expect(ranked[0].artist, 'Same Artist');
    expect(ranked[1].artist, 'Different Artist');
  });
}
