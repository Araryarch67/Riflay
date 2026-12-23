import 'dart:math' as math;

import 'romanizer.dart';

final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
const _marks = {'ā': 'a', 'ī': 'i', 'ū': 'u', 'ē': 'e', 'ō': 'o', 'â': 'a', 'î': 'i', 'û': 'u', 'ê': 'e', 'ô': 'o'};

/// Cuts [line], how a whole lyric line is said, into the part of each of its [words]: a kanji is only read right in its
/// line, so the line is romanized whole and lined up here. Kana, Hangul and other letters are known by their own
/// sound; what lies between them is the kanji's. An empty string where a word has no part of its own.
List<String> romanizedWords(List<String> words, String line) {
  if (words.isEmpty) return const [];
  final spaced = line.trim().split(RegExp(r'\s+'));
  if (spaced.length == words.length && !words.any(_han.hasMatch)) return spaced;

  // The line's letters, where each one is in it, and whether it starts a word there.
  final heard = <String>[], places = <int>[], starts = <bool>[];
  for (var i = 0; i < line.length; i++) {
    if (!_letter.hasMatch(line[i])) continue;
    starts.add(heard.isEmpty || line[i - 1].trim().isEmpty);
    heard.add(_marks[line[i].toLowerCase()] ?? line[i].toLowerCase());
    places.add(i);
  }
  // What is expected: a letter, or null for a kanji's unknown few. [wordAt]: the word each one belongs to.
  final expected = <String?>[], wordAt = <int>[];
  for (final (n, word) in words.indexed) {
    void letters(String run) {
      for (final c in (Romanizer.local(run) ?? run).toLowerCase().split('')) {
        if (!_letter.hasMatch(c)) continue;
        expected.add(_marks[c] ?? c);
        wordAt.add(n);
      }
    }

    var run = '';
    for (final c in word.runes.map(String.fromCharCode)) {
      if (_han.hasMatch(c)) {
        letters(run);
        run = '';
        expected.add(null);
        wordAt.add(n);
      } else {
        run += c == 'を' ? 'wo' : c; // as Google writes the particle
      }
    }
    letters(run);
  }

  // The cheapest way to spread the letters heard over the ones expected (an edit distance; a kanji takes 1 to 7).
  final rows = expected.length, columns = heard.length;
  final cost = [for (var i = 0; i <= rows; i++) List.filled(columns + 1, double.infinity)];
  final from = [for (var i = 0; i <= rows; i++) List.filled(columns + 1, 0)]; // letters taken by step i
  final extra = [for (var i = 0; i <= rows; i++) List.filled(columns + 1, false)]; // a letter nobody expected
  cost[0][0] = 0;
  for (var i = 0; i <= rows; i++) {
    final first = i < rows && (i == 0 || wordAt[i] != wordAt[i - 1]);
    for (var j = 0; j <= columns; j++) {
      if (cost[i][j] == double.infinity) continue;
      if (j < columns && i > 0 && cost[i][j] + 1 < cost[i][j + 1]) {
        cost[i][j + 1] = cost[i][j] + 1;
        extra[i][j + 1] = true;
      }
      if (i == rows) continue;
      // Words tend to start where the romanization has a space.
      final base = cost[i][j] + (first && j < columns && !starts[j] ? 0.4 : 0);
      void step(int taken, double price) {
        if (j + taken > columns || base + price >= cost[i + 1][j + taken]) return;
        cost[i + 1][j + taken] = base + price;
        from[i + 1][j + taken] = taken;
        extra[i + 1][j + taken] = false;
      }

      if (expected[i] case final letter?) {
        step(0, 1);
        if (j < columns) step(1, heard[j] == letter ? 0 : 1);
      } else {
        for (var taken = 0; taken <= 7; taken++) {
          step(taken, taken == 0 ? 1.5 : (taken - 3).abs() * 0.12);
        }
      }
    }
  }

  final first = List.filled(words.length, columns), last = List.filled(words.length, -1);
  for (var i = rows, j = columns; i > 0;) {
    final word = wordAt[i - 1];
    final taken = extra[i][j] ? 1 : from[i][j];
    if (taken > 0) {
      first[word] = math.min(first[word], j - taken);
      last[word] = math.max(last[word], j - 1);
    }
    j -= taken;
    if (j < 0) break;
    if (taken == 0 || !extra[i][j + taken]) i--;
  }
  return [
    for (var n = 0; n < words.length; n++)
      last[n] < first[n] ? '' : line.substring(places[first[n]], places[last[n]] + 1).trim(),
  ];
}
