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

  test("YouTube Music's order stays the base: taste moves a song a few places, a dislike drops it", () {
    final seed = _track('seed', 'Seed', 'Seed Artist');
    final online = [for (var i = 0; i < 10; i++) _track('o$i', 'Song $i', 'Artist $i')];
    RecommendationEngine.instance.recordLike(online[9]);
    RecommendationEngine.instance.recordDislike(online[0]);
    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: online,
      libraryCandidates: const [],
      playlists: const [],
      history: PlayHistory(),
    );
    final at = {for (final (i, t) in ranked.indexed) t.id: i};
    expect(at['o9'], inInclusiveRange(4, 8)); // up, by no more than about four places
    expect(at['o0'], ranked.length - 1);
    expect([for (final t in ranked) t.id].where((id) => id != 'o9' && id != 'o0'), [
      for (var i = 1; i < 9; i++) 'o$i',
    ]);
  });

  test('autoplay outcomes count once per arm, only for recently served songs', () {
    final engine = RecommendationEngine.instance;
    final at = DateTime(2026, 12, 5, 20);
    final ranked = _track('r', 'Ranked', 'A');
    final plain = _track('p', 'Plain', 'B');
    final stale = _track('s', 'Stale', 'C');
    engine.noteServed([stale], control: false, now: at.subtract(const Duration(hours: 4)));
    engine.noteServed([ranked], control: false, now: at);
    engine.noteServed([plain], control: true, now: at);

    engine.recordOutcome(ranked, const Duration(minutes: 3), const Duration(minutes: 3), now: at);
    engine.recordOutcome(ranked, const Duration(seconds: 3), const Duration(minutes: 3), now: at);
    engine.recordOutcome(plain, const Duration(seconds: 3), const Duration(minutes: 3), now: at);
    engine.recordOutcome(stale, const Duration(seconds: 3), const Duration(minutes: 3), now: at);

    expect(engine.armStats(control: false), (plays: 1, skips: 0, engaged: 1));
    expect(engine.armStats(control: true), (plays: 1, skips: 1, engaged: 0));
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

  test('Explicit Like boosts and Dislike strongly suppresses tracks and artists', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Seed', 'Seed Artist');
    final disliked = _track('bad', 'Bad Song', 'Disliked Artist');
    final liked = _track('good', 'Good Song', 'Liked Artist');
    final neutral = _track('mid', 'Neutral Song', 'Neutral Artist');

    RecommendationEngine.instance.recordDislike(disliked, disliked: true);
    RecommendationEngine.instance.recordLike(liked, liked: true);

    final ranked = RecommendationEngine.instance.rankDetailed(
      seed: seed,
      onlineCandidates: [disliked, neutral, liked],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
    );
    expect(ranked.first.track.id, liked.id);
    expect(ranked.first.reason, 'Liked by you');
    expect(ranked.last.track.id, disliked.id);
  });

  test('2-hop Markov listening flow connects indirect artist transitions (A -> B -> C)', () {
    final hist = PlayHistory();
    final a = _track('a', 'Song A', 'Artist A');
    final b = _track('b', 'Song B', 'Artist B');
    final c = _track('c', 'Song C', 'Artist C');
    final z = _track('z', 'Song Z', 'Unrelated Z');

    final base = DateTime(2026, 11, 10, 18, 0);
    // Sessions: A -> B, and separate sessions: B -> C (never directly A -> C)
    for (var i = 0; i < 3; i++) {
      final t1 = base.add(Duration(days: i * 2));
      hist.record(a, const Duration(minutes: 3), at: t1);
      hist.record(b, const Duration(minutes: 3), at: t1.add(const Duration(minutes: 4)));
      final t2 = base.add(Duration(days: i * 2 + 1));
      hist.record(b, const Duration(minutes: 3), at: t2);
      hist.record(c, const Duration(minutes: 3), at: t2.add(const Duration(minutes: 4)));
    }

    final ranked = RecommendationEngine.instance.rankDetailed(
      seed: a,
      onlineCandidates: [z, c],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      now: DateTime(2026, 12, 2, 18, 0),
    );
    expect(ranked.first.track.id, c.id);
  });

  test('Multi-artist collaboration credits inherit artist affinity', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Intro', 'Seed');
    final favSolo = _track('fav', 'Fav Solo', 'Favorite Singer');
    final collab = _track('collab', 'Duet Song', 'Other Producer feat. Favorite Singer');
    final unrelated = _track('other', 'Plain Song', 'Random Person');

    RecommendationEngine.instance.recordLike(favSolo, liked: true);

    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [unrelated, collab],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
    );
    expect(ranked.first.id, collab.id);
  });

  test('DiscoveryMode explore boosts unplayed tracks while familiar favors played ones', () {
    final hist = PlayHistory();
    final seed = _track('seed', 'Seed', 'Seed Artist');
    final familiar = _track('fam', 'Played Many Times', 'Familiar Artist');
    final fresh = _track('new', 'Brand New Track', 'New Artist');

    final oldBase = DateTime(2026, 11, 25, 14, 0);
    for (var i = 0; i < 5; i++) {
      hist.record(familiar, const Duration(minutes: 3), at: oldBase.add(Duration(hours: i * 5)));
    }
    // Simulate a new app session after those historical plays from last week.
    RecommendationEngine.instance.resetSessionForTest();

    final exploreRanked = RecommendationEngine.instance.rankDetailed(
      seed: seed,
      onlineCandidates: [familiar, fresh],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      now: DateTime(2026, 12, 2, 14, 0),
      mode: DiscoveryMode.explore,
    );
    expect(exploreRanked.first.track.id, fresh.id);

    final familiarRanked = RecommendationEngine.instance.rankDetailed(
      seed: seed,
      onlineCandidates: [fresh, familiar],
      libraryCandidates: const [],
      playlists: const [],
      history: hist,
      now: DateTime(2026, 12, 2, 14, 0),
      mode: DiscoveryMode.familiar,
    );
    expect(familiarRanked.first.track.id, familiar.id);
  });

  test('the same song from two sources is listed once, and the library copy wins', () {
    final seed = _track('seed', 'Tarot', '.Feast');
    final local = _track('local', 'Evaluasi', 'Hindia');
    final stream = _track('yt', 'Evaluasi (Official Video)', 'Hindia');
    final ranked = RecommendationEngine.instance.rank(
      seed: seed,
      onlineCandidates: [stream],
      libraryCandidates: [local],
      playlists: const [],
      history: PlayHistory(),
      now: DateTime(2026, 12, 2, 20, 0),
    );
    expect(ranked.map((t) => t.id), ['local']);
  });
}
