import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/chords_core.dart';
import 'package:riflay/services/lyrics.dart';

/// [seconds] of a triad on [midi] notes (with two overtones each), as mono samples.
Float32List triad(List<int> midi, double seconds, int rate) {
  final out = Float32List((seconds * rate).round());
  for (var i = 0; i < out.length; i++) {
    var v = 0.0;
    for (final m in midi) {
      final f = 440 * math.pow(2, (m - 69) / 12);
      for (var h = 1; h <= 3; h++) {
        v += math.sin(2 * math.pi * f * h * i / rate) / h;
      }
    }
    out[i] = v / 10;
  }
  return out;
}

void main() {
  const rate = 11025;

  test('guesses a C, Am, F, G progression at the right times', () {
    final parts = [
      triad([48, 52, 55, 60], 3, rate), // C
      triad([45, 52, 57, 60], 3, rate), // Am
      triad([41, 53, 57, 60], 3, rate), // F
      triad([43, 55, 59, 62], 3, rate), // G
    ];
    final song = Float32List.fromList([for (final p in parts) ...p]);
    final chords = detectChords(song, rate);
    expect(chords.map((c) => c.$2), ['C', 'Am', 'F', 'G']);
    for (var i = 1; i < 4; i++) {
      expect(chords[i].$1, closeTo(i * 3.0, 0.4));
    }
  });

  test('silence is no chord', () {
    final song = Float32List.fromList([
      ...triad([48, 52, 55], 3, rate),
      ...Float32List(3 * rate),
    ]);
    expect(detectChords(song, rate).map((c) => c.$2), ['C', 'N']);
  });

  test('places timed chords over the words being sung', () {
    const lines = [
      LyricLine(Duration(seconds: 0), 'hello there my friend'),
      LyricLine(Duration(seconds: 4), 'goodbye'),
    ];
    final placed = placeTimedChords(lines, const [(0, 'C'), (2.1, 'G'), (5, 'G')]);
    expect(placed[0], [(0, 'C'), (12, 'G')]); // halfway through: "my"
    expect(placed[1], [(0, 'G')]);
  });

  test('reads ChordPro and matches it to the lyric lines, a chorus written once', () {
    final sheet = parseChordPro('''
{title: Song}
[C]Hello [G]there
# a comment
[Am]Sing it [F]loud
''');
    expect(sheet.map((l) => l.$1), ['Hello there', 'Sing it loud']);
    expect(sheet[0].$2, [(0, 'C'), (6, 'G')]);
    expect(sheet[1].$2, [(0, 'Am'), (8, 'F')]);
    const lines = [
      LyricLine(Duration.zero, 'Hello, there!'),
      LyricLine(Duration(seconds: 2), 'sing it loud'),
      LyricLine(Duration(seconds: 4), 'not on the sheet'),
      LyricLine(Duration(seconds: 6), 'Sing it loud'),
    ];
    final placed = placeSheetChords(lines, sheet);
    expect(placed[0], [(0, 'C'), (6, 'G')]);
    expect(placed[2], isEmpty);
    expect(placed[3], [(0, 'Am'), (8, 'F')]);
  });

  test('guesses a C, G, Am, F progression with a bass note and some noise', () {
    final noise = math.Random(1);
    final parts = [
      triad([36, 48, 52, 55], 2.5, rate), // C
      triad([43, 47, 50, 55], 2.5, rate), // G
      triad([45, 48, 52, 57], 2.5, rate), // Am
      triad([41, 45, 48, 53], 2.5, rate), // F
    ];
    final song = Float32List.fromList([
      for (final p in parts)
        for (final s in p) s + (noise.nextDouble() - 0.5) * 0.05,
    ]);
    expect(detectChords(song, rate).map((c) => c.$2), ['C', 'G', 'Am', 'F']);
  });

  test('Easy: chords become plain major or minor triads', () {
    const cases = {
      'Cmaj7': 'C',
      'Am7': 'Am',
      'G7sus4': 'G',
      'D/F#': 'D',
      'Bdim': 'Bm',
      'Caug': 'C',
      'F#m7b5': 'F#m',
      'Ebadd9': 'Eb',
      'Bbm': 'Bbm',
      'Gsus2': 'G',
      'N': 'N',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      expect(simplifyChord(key), value, reason: key);
    }
  });

  test('suggests the capo that turns a hard key into open shapes', () {
    // Eb Bb Cm Fm with capo 3 plays as C G Am Dm.
    expect(suggestCapo(['Eb', 'Bb', 'Cm', 'Fm']), 3);
    expect(suggestCapo(['C', 'G', 'Am', 'F']), 0);
    expect(suggestCapo(['Ebmaj7', 'Bb/D', 'Cm7', 'Fm7']), 3);
  });

  test('chords written out as ChordPro read back over the same lines', () {
    const lines = [
      LyricLine(Duration(seconds: 0), 'hello there my friend'),
      LyricLine(Duration(seconds: 4), ''),
      LyricLine(Duration(seconds: 6), 'hello there my friend'),
    ];
    const chords = [
      [(0, 'C'), (12, 'G')],
      <PlacedChord>[],
      [(6, 'Am7')],
    ];
    final text = toChordPro(lines, chords);
    expect(text, startsWith('[C]hello there [G]my friend'));
    expect(placeSheetChords(lines, parseChordPro(text)), chords);
  });

  test('a chord comes in when the word under it is sung', () {
    const line = LyricLine(Duration(seconds: 10), 'hello there my friend', end: Duration(seconds: 14));
    final times = chordTimes(line, null, const [(0, 'C'), (12, 'G')]);
    expect(times[0], const Duration(seconds: 10));
    expect(times[1].inMilliseconds, closeTo(12286, 1)); // 12 of 21 characters through four seconds
  });
}
