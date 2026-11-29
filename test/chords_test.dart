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
}
