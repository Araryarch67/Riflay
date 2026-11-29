import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/lyric_share.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/ui/pages/wrap_page.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  group('planLyricVideo', () {
    final lines = [
      LyricLine(ms(1000), 'intro'),
      LyricLine(
        ms(10000),
        'hello there world',
        words: [
          LyricWord(ms(10000), ms(10500), 'hello '),
          LyricWord(ms(10600), ms(11000), 'there '),
          LyricWord(ms(11200), ms(12000), 'world'),
        ],
      ),
      LyricLine(ms(13000), 'second line'),
      LyricLine(ms(16000), 'third'),
    ];

    test('opens a little before the first line and ends when the last one does', () {
      final plan = planLyricVideo(lines, [2, 1])!;
      expect(plan.start, ms(9600));
      expect(plan.length, ms(16000 - 9600)); // line 2 ends where line 3 starts
      expect(
        [for (final s in plan.steps) (s.at, s.lit)],
        [
          (Duration.zero, (line: -1, words: 0)),
          (ms(400), (line: 0, words: 1)), // the line and its first word start together: the word wins
          (ms(1000), (line: 0, words: 2)),
          (ms(1600), (line: 0, words: 3)),
          (ms(3400), (line: 1, words: 0)),
        ],
      );
      expect(plan.durations, [ms(400), ms(600), ms(600), ms(1800), ms(3000)]);
      expect(plan.durations.fold(Duration.zero, (a, b) => a + b), plan.length);
    });

    test('a line\'s own end wins, and a song\'s last line runs a few seconds', () {
      final ended = [LyricLine(ms(2000), 'a', end: ms(4000)), LyricLine(ms(9000), 'b')];
      expect(planLyricVideo(ended, [0])!.length, ms(4000 - 1600));
      final last = planLyricVideo(ended, [1])!;
      expect(last.length, ms(5400));
    });

    test('starts at zero for a first line at the very beginning, and is cut at the longest allowed', () {
      final early = [LyricLine(ms(100), 'a'), LyricLine(ms(60000), 'b')];
      final plan = planLyricVideo(early, [0], max: const Duration(seconds: 30))!;
      expect(plan.start, Duration.zero);
      expect(plan.length, const Duration(seconds: 30));
      expect(plan.steps.last.at < plan.length, isTrue);
    });

    test('nothing picked, or nothing timed in range, makes no video', () {
      expect(planLyricVideo(lines, []), isNull);
      expect(planLyricVideo(lines, [9]), isNull);
    });

    test('word times before their line never run backwards', () {
      final odd = [
        LyricLine(ms(5000), 'x y', words: [LyricWord(ms(4800), ms(5200), 'x '), LyricWord(ms(5300), ms(5600), 'y')]),
        LyricLine(ms(7000), 'z'),
      ];
      final plan = planLyricVideo(odd, [0])!;
      for (var i = 1; i < plan.steps.length; i++) {
        expect(plan.steps[i].at > plan.steps[i - 1].at, isTrue);
      }
      expect(plan.durations.every((d) => d > Duration.zero), isTrue);
    });
  });

  group('LyricVideo', () {
    test('the concat list repeats the last frame so its duration counts', () {
      expect(
        LyricVideo.concatList([('f0.png', ms(400)), ('f1.png', ms(1250))]),
        "ffconcat version 1.0\nfile 'f0.png'\nduration 0.400\nfile 'f1.png'\nduration 1.250\nfile 'f1.png'\n",
      );
    });

    test('ffmpeg cuts the audio at the clip and makes an H.264 / AAC file', () {
      final args = LyricVideo.arguments(
        list: 'frames.txt',
        audio: 'song.flac',
        start: ms(9600),
        length: ms(6400),
        out: 'out.mp4',
      );
      final audio = args.indexOf('song.flac');
      expect(args.sublist(audio - 5, audio), ['-ss', '9.600', '-t', '6.400', '-i']);
      expect(args, containsAllInOrder(['-c:v', 'libx264', '-c:a', 'aac', 'out.mp4']));
      expect(
        LyricVideo.arguments(list: 'l', audio: 'a', start: Duration.zero, length: ms(1000), out: 'o'),
        isNot(contains('-ss')),
      );
    });
  });

  group('lyric card look', () {
    test('long quotes and short cards get smaller lines; big type gets bigger ones', () {
      final short = lyricFontSize(20, LyricCardSize.story, LyricCardStyle.wrap);
      expect(lyricFontSize(200, LyricCardSize.story, LyricCardStyle.wrap), lessThan(short));
      expect(lyricFontSize(20, LyricCardSize.square, LyricCardStyle.wrap), lessThan(short));
      expect(lyricFontSize(20, LyricCardSize.story, LyricCardStyle.poster), greaterThan(short));
    });

    test('every size keeps its aspect ratio', () {
      expect(LyricCardSize.story.aspect, closeTo(9 / 16, 1e-9));
      expect(LyricCardSize.square.aspect, 1);
      expect(LyricCardSize.portrait.aspect, closeTo(4 / 5, 1e-9));
      expect(LyricCardSize.landscape.aspect, closeTo(16 / 9, 1e-9));
    });

    test('solid colours stay readable', () {
      expect(LyricCard.on(Colors.white), isNot(Colors.white));
      expect(LyricCard.on(Colors.black), Colors.white);
      final v = HSLColor.fromColor(LyricCard.vivid(const Color(0xFF050505)));
      expect(v.lightness, greaterThan(0.3));
    });

    final track = Track(id: 'file:///m/a.mp3', uri: Uri.parse('file:///m/a.mp3'), title: 'A Song', artist: 'Ann');
    const quote = [
      'The first line of the song we picked',
      'and the second one, a little longer than that',
      'three',
      'four',
    ];

    for (final size in LyricCardSize.values) {
      testWidgets('every style lays out on a ${size.name} card without overflowing', (tester) async {
        await tester.binding.setSurfaceSize(Size(size.width, size.height));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        for (final style in LyricCardStyle.values) {
          for (final align in LyricCardAlign.values) {
            await tester.pumpWidget(
              MaterialApp(
                home: LyricCard(
                  track: track,
                  lines: quote,
                  accent: const Color(0xFF3355AA),
                  look: LyricCardLook(size: size, style: style, align: align),
                ),
              ),
            );
            expect(tester.takeException(), isNull, reason: '$style $align');
          }
        }
        // The cover's loading leaves a timer behind.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('a video frame lights the sung words and fades the rest', (tester) async {
      const ink = Color(0xFF161616);
      await tester.pumpWidget(
        MaterialApp(
          home: LyricCard(
            track: track,
            lines: const ['hello world', 'next'],
            words: [
              [LyricWord(ms(0), ms(1), 'hello '), LyricWord(ms(1), ms(2), 'world')],
              const [],
            ],
            accent: Colors.blue,
            look: const LyricCardLook(style: LyricCardStyle.minimal),
            lit: (line: 0, words: 1),
          ),
        ),
      );
      Color? colorOf(String word) {
        for (final t in tester.widgetList<RichText>(find.byType(RichText))) {
          Color? found;
          t.text.visitChildren((s) {
            if (s is TextSpan && s.text == word) found = s.style?.color;
            return found == null;
          });
          if (found != null) return found;
        }
        return null;
      }

      expect(colorOf('hello '), ink);
      expect(colorOf('world')!.a, lessThan(0.5));
      expect(colorOf('next')!.a, lessThan(0.5));
    });
  });
}
