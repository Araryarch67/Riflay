import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/listen_together/guess_game.dart';
import 'package:riflay/services/listen_together/protocol.dart';

void main() {
  test('matchesSongTitle strips tags/punctuation and allows small typos', () {
    expect(matchesSongTitle('Oh Asmara', 'Oh! Asmara (Official Video)'), isTrue);
    expect(matchesSongTitle('oh asmra', 'Oh! Asmara'), isTrue);
    expect(matchesSongTitle('one step at a time', 'One Step at a Time (feat. IRyS)'), isTrue);
    expect(matchesSongTitle('Bohemian Rhapsody', 'Bohemian Rhapsody - Remastered 2011'), isTrue);
    expect(matchesSongTitle('Completely Wrong', 'Oh! Asmara'), isFalse);
  });

  test('GuessGameState awards more points for earlier stages and faster guesses', () {
    final s0Fast = GuessGameState.pointsFor(stage: 0, remainingFraction: 1.0);
    final s0Slow = GuessGameState.pointsFor(stage: 0, remainingFraction: 0.0);
    final s1Fast = GuessGameState.pointsFor(stage: 1, remainingFraction: 1.0);
    final s2Fast = GuessGameState.pointsFor(stage: 2, remainingFraction: 1.0);
    final s3Fast = GuessGameState.pointsFor(stage: 3, remainingFraction: 1.0);

    expect(s0Fast, greaterThan(s0Slow));
    expect(s0Slow, greaterThan(s1Fast));
    expect(s1Fast, greaterThan(s2Fast));
    expect(s2Fast, greaterThan(s3Fast));
  });

  test('GuessGameState and protocol messages round-trip through JSON', () {
    const state = GuessGameState(
      phase: GuessGamePhase.guessing,
      round: 2,
      totalRounds: 5,
      guessSeconds: 20,
      stage: 1,
      stageEndsAtMs: 123456789,
      clipVideoId: 'dQw4w9WgXcQ',
      scores: {'Ararya': 1150, 'Budi': 700},
      recentGuesses: [GuessEntry(name: 'Budi', text: 'Rickroll', correct: false)],
    );
    final decoded = ListenMessage.decode(GameStateMsg(state.toJson()).encode());
    expect(decoded, isA<GameStateMsg>());
    final parsed = GuessGameState.fromJson((decoded! as GameStateMsg).state);
    expect(parsed.phase, GuessGamePhase.guessing);
    expect(parsed.round, 2);
    expect(parsed.totalRounds, 5);
    expect(parsed.guessSeconds, 20);
    expect(parsed.clipDurationSec, 10);
    expect(parsed.leaderboard.first.key, 'Ararya');
    expect(parsed.recentGuesses.single.text, 'Rickroll');

    final guessMsg = ListenMessage.decode(const GameGuessSend('Oh Asmara').encode());
    expect(guessMsg, isA<GameGuessSend>());
    expect((guessMsg! as GameGuessSend).text, 'Oh Asmara');

    final poolMsg = ListenMessage.decode(
      const GamePoolShare([SharedTrack(videoId: 'abc12345678', title: 'Song', artist: 'Artist')]).encode(),
    );
    expect(poolMsg, isA<GamePoolShare>());
    expect((poolMsg! as GamePoolShare).tracks.single.videoId, 'abc12345678');
  });
}
