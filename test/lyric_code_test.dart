import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/lyric_code.dart';
import 'package:riflay/services/lyrics.dart';

/// [line]'s words, half a second each.
List<LyricWord> _sung(String line) => [
  for (final (i, w) in line.split(' ').where((w) => w.isNotEmpty).indexed)
    LyricWord(Duration(milliseconds: i * 500), Duration(milliseconds: i * 500 + 400), '$w '),
];

void _wellFormed(List<CodeToken> code, String reason) {
  var open = 0;
  for (final c in code.where((t) => t.kind != CodeKind.comment).join().split('')) {
    if (c == '(') open++;
    if (c == ')') open--;
    expect(open, greaterThanOrEqualTo(0), reason: reason);
  }
  expect(open, 0, reason: reason);
  var last = Duration.zero;
  for (final t in code) {
    expect(t.start, greaterThanOrEqualTo(last), reason: '$reason: ${t.text}');
    expect(t.end, greaterThanOrEqualTo(t.start), reason: '$reason: ${t.text}');
    last = t.end;
  }
}

void main() {
  // The terminal's own version (tui/src/code.rs) is held to the same examples.
  final examples = (jsonDecode(File('test/fixtures/lyric_code.json').readAsStringSync()) as Map).cast<String, String>();
  for (final MapEntry(key: line, value: code) in examples.entries) {
    test('"$line"', () {
      final tokens = lyricCode(_sung(line));
      expect(tokens.join(), code);
      _wellFormed(tokens, line);
    });
  }

  test('no word is lost or moved, and brackets close, whatever the marks between', () {
    const bits = [
      'the',
      'where',
      'in',
      'will',
      'i',
      'love',
      "don't",
      'if',
      'and',
      'not',
      'is',
      'you?',
      '(ooh',
      'yeah)',
      'la',
      'la',
      'la',
      ',',
      'stop.',
      '7',
    ];
    const special = {'if', 'and', 'not', 'is'};
    for (var seed = 1; seed < 4000; seed++) {
      var n = seed * 48271;
      final line = [for (var i = 0; i < 1 + seed % 9; i++) bits[(n = (n * 48271) % 2147483647) % bits.length]]
          .join(' ');
      final tokens = lyricCode(_sung(line));
      _wellFormed(tokens, line);
      if (tokens.isNotEmpty && tokens.first.text == '// ') {
        expect(tokens.join().trim(), '// $line');
        continue;
      }
      // Nobody writes a call like that: two things and a function at most.
      expect(RegExp(r'\([^()"]*,[^()"]*,[^()"]*,').hasMatch(tokens.join()), isFalse, reason: tokens.join());
      final words = [
        for (final w in line.split(' ').map((w) => w.replaceAll(RegExp(r"[?().,']"), '')))
          if (w.isNotEmpty && !special.contains(w)) w,
      ];
      final kept = [
        for (final (i, t) in tokens.indexed)
          if (t.counts.isNotEmpty)
            for (var k = 1; k < t.counts.length; k++) tokens[i - 4].text
          else if (t.text != 'repeat' && t.text != 'if' && RegExp(r'[a-z0-9]').hasMatch(t.text))
            t.text.toLowerCase().replaceAll("'", '').trim(),
      ];
      // A sign's word repeated is written out too.
      kept.removeWhere(special.contains);
      expect(kept, words, reason: '$line -> ${tokens.join()}');
    }
  });

  test('signs go with the word beside them, and a repeat counts as it is sung', () {
    final love = lyricCode(_sung('I love you'));
    expect([for (final t in love) t.start.inMilliseconds], [0, 500, 500, 1000, 1000, 1400]);
    final la = lyricCode(_sung('la la la')).firstWhere((t) => t.counts.isNotEmpty);
    expect(
      [
        for (final ms in [0, 499, 500, 1000, 9000]) la.textAt(Duration(milliseconds: ms)),
      ],
      ['1', '1', '2', '3', '3'],
    );
  });

  test('another script stays in it, timed by its own pieces, with how each word is said', () {
    const words = [
      LyricWord(Duration.zero, Duration(seconds: 1), '君'),
      LyricWord(Duration(seconds: 1), Duration(seconds: 2), 'の'),
      LyricWord(Duration(seconds: 3), Duration(seconds: 4), '名は'),
    ];
    final code = lyricCode(words, said: 'kimi no na wa');
    expect(code.join(), '君の.名は()');
    expect([for (final t in code) t.said], ['kimi no', '', 'na wa', '']);
    expect((code.first.end, code[2].start), (const Duration(seconds: 2), const Duration(seconds: 3)));
    _wellFormed(code, 'Japanese');
    expect(lyricCode(words).any((t) => t.said.isNotEmpty), isFalse);
  });

  test('a comment keeps its words apart, also when they come without spaces', () {
    const line = 'Walaupun diludahi zaman seribu kali';
    final words = [
      for (final (i, w) in line.split(' ').indexed) LyricWord(Duration(seconds: i), Duration(seconds: i + 1), w),
    ];
    expect(lyricCode(words).join(), '// $line');
  });

  test('humming is told from words', () {
    for (final l in ['', '♪', 'Hmmm...', 'Ooh, ooh', 'ohohoh', 'ウウウ〜', 'ンー']) {
      expect(isHummed(l), isTrue, reason: l);
    }
    for (final l in ['Oh my love', 'mama', 'La la la', 'あなた', 'la vida', 'Nada']) {
      expect(isHummed(l), isFalse, reason: l);
    }
  });

  test('a line timed by the syllable comes back in whole words, signs with their word', () {
    List<LyricWord> timed(List<String> pieces) => [
      for (final (i, p) in pieces.indexed) LyricWord(Duration(seconds: i), Duration(seconds: i + 1), p),
    ];
    final words = wholeWords(timed(['大', '好', 'き', 'な', '人 ', '「', '大', '切', 'な', '人', '」']));
    expect([for (final w in words) w.text], ['大好きな', '人 ', '「大切な', '人」']);
    expect((words[0].start, words[0].end), (Duration.zero, const Duration(seconds: 4)));
    expect((words[2].start, words[2].end), (const Duration(seconds: 6), const Duration(seconds: 9)));
    final english = timed(['one ', 'two']);
    expect(wholeWords(english), same(english));
    expect(
      [
        for (final w in wholeWords(timed(['！？']))) w.text,
      ],
      ['！？'],
    );
  });
}
