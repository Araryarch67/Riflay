import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/color_tools.dart';
import 'package:riflay/services/cover_palette.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/services/play_history.dart';
import 'package:riflay/services/wrap.dart';
import 'package:riflay/services/wrap_theme.dart';
import 'package:riflay/ui/pages/wrap/wrap_look.dart';
import 'package:riflay/ui/pages/wrap_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track song(String name, {String artist = 'Artist', String? album}) => Track(
  id: 'file:///music/$name.mp3',
  uri: Uri.parse('file:///music/$name.mp3'),
  title: name,
  artist: artist,
  album: album,
);

WrapData _march() {
  final h = PlayHistory();
  for (var day = 1; day <= 12; day++) {
    h.record(
      song('s$day', artist: 'A${day % 3}', album: 'B${day % 2}'),
      const Duration(seconds: 200),
      at: DateTime(2026, 3, day, 12),
    );
    h.record(song('s1'), const Duration(seconds: 200), at: DateTime(2026, 3, day, 13));
  }
  return MonthlyWrap.compute(h, const WrapMonth(2026, 3))!;
}

void main() {
  group('the list of themes', () {
    test('is saved by name, and those names never change', () {
      // A renamed value would lose what people picked: add new names, never rename these.
      expect(WrapTheme.values.map((t) => t.name), [
        'cover',
        'coverColors',
        'neon',
        'vaporwave',
        'editorial',
        'cassette',
        'vinyl',
        'poster',
        'mono',
        'pastel',
        'galaxy',
        'riso',
        'terminal',
      ]);
      for (final t in WrapTheme.values) {
        expect(WrapTheme.parse(t.name), t);
      }
    });

    test('anything unknown reads as the original look', () {
      expect(WrapTheme.parse(null), WrapTheme.cover);
      expect(WrapTheme.parse(''), WrapTheme.cover);
      expect(WrapTheme.parse('a theme from a newer app'), WrapTheme.cover);
    });

    test('the choice is kept', () async {
      SharedPreferences.setMockInitialValues({});
      await WrapTheme.choose(WrapTheme.riso);
      expect(WrapTheme.chosen.value, WrapTheme.riso);
      expect((await SharedPreferences.getInstance()).getString('wrap.theme'), 'riso');
      await WrapTheme.choose(WrapTheme.cover);
    });

    testWidgets('every theme has its own name in English, Indonesian and Japanese', (tester) async {
      SharedPreferences.setMockInitialValues({});
      for (final language in [AppLanguage.english, AppLanguage.indonesian, AppLanguage.japanese]) {
        await tester.runAsync(() => Language.instance.set(language));
        final names = WrapTheme.values.map((t) => t.label).toList();
        expect(names.every((n) => n.trim().isNotEmpty), isTrue, reason: language.name);
        expect(names.toSet(), hasLength(names.length), reason: language.name);
      }
      await tester.runAsync(() => Language.instance.set(AppLanguage.english));
      expect(WrapTheme.poster.label, '80s poster');
    });
  });

  group('every look', () {
    // Covers of every sort: black, white, grey, and loud colours of each side of the wheel.
    const accents = [
      Color(0xFF000000),
      Color(0xFFFFFFFF),
      Color(0xFF808080),
      Color(0xFFFFE600),
      Color(0xFF00FF66),
      Color(0xFF0033FF),
      Color(0xFFFF0040),
      Color(0xFF8A5A2B),
    ];

    test('keeps its text at 4.5:1 or better on everything it can sit on', () {
      for (final theme in WrapTheme.values) {
        for (final a in accents) {
          for (final cover in [
            null,
            CoverColors(a, const Color(0xFF00E5FF)),
            CoverColors(const Color(0xFFF5F0E0), a),
          ]) {
            for (var i = 0; i < 12; i++) {
              final look = WrapLook.of(theme, accent: a, cover: cover, index: i);
              for (final (what, color) in [('ink', look.ink), ('muted', look.muted), ('accent', look.accent)]) {
                for (final s in look.surfaces) {
                  expect(
                    contrastRatio(color, s),
                    greaterThanOrEqualTo(4.5),
                    reason: '${theme.name} $what ${hexOf(color)} on ${hexOf(s)} (cover ${hexOf(a)}, card $i)',
                  );
                }
              }
            }
          }
        }
      }
    });

    test('differs from the others in more than colour', () {
      final looks = [for (final t in WrapTheme.values) WrapLook.of(t, accent: const Color(0xFF3366CC))];
      String character(WrapLook l) =>
          '${l.display}|${l.body}|${l.weight}|${l.italic}|${l.upper}|${l.start}|${l.tiles}|${l.frame}|${l.motion}|'
          '${l.art != null}|${l.coverWash}';
      expect(looks.map(character).toSet(), hasLength(looks.length));
    });
  });

  group('the story', () {
    Future<void> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final orig = FlutterError.onError;
      FlutterError.onError = (d) {
        final s = d.toString();
        if (!s.contains('google_fonts') && !s.contains('GoogleFonts') && !s.contains('MissingPlugin')) orig?.call(d);
      };
      addTearDown(() => FlutterError.onError = orig);
      await tester.pumpWidget(
        MaterialApp(
          home: WrapStory(data: _march(), trackFor: (s) => s.toTrack()),
        ),
      );
      await tester.pumpAndSettle();
    }

    tearDown(() => WrapTheme.chosen.value = WrapTheme.cover);

    testWidgets('lays every card out in every theme', (tester) async {
      await open(tester);
      for (final theme in WrapTheme.values) {
        WrapTheme.chosen.value = theme;
        await tester.pumpAndSettle();
        expect(find.byType(WrapLookScope), findsWidgets);
        for (var i = 0; i < 14; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pumpAndSettle();
        }
        for (var i = 0; i < 14; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
          await tester.pumpAndSettle();
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('the picker previews every theme and keeps the one picked', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Theme'));
      await tester.pumpAndSettle();
      expect(find.text('Wrap theme'), findsOneWidget);
      for (final t in WrapTheme.values) {
        await tester.scrollUntilVisible(find.text(t.label), 100, scrollable: find.byType(Scrollable).last);
        expect(find.text(t.label), findsOneWidget);
      }
      await tester.tap(find.text('Galaxy'));
      await tester.pumpAndSettle();
      expect(find.text('Wrap theme'), findsNothing);
      expect(WrapTheme.chosen.value, WrapTheme.galaxy);
      expect((await SharedPreferences.getInstance()).getString('wrap.theme'), 'galaxy');
      // The card on screen (and so the saved or shared image) is drawn in it.
      final scope = tester.widget<WrapLookScope>(find.byType(WrapLookScope).first);
      expect(scope.look.theme, WrapTheme.galaxy);
      await tester.pumpWidget(const SizedBox());
      // The cover's colours are looked up when the picker opens: let that run out too.
      await tester.pump(const Duration(minutes: 2));
    });
  });
}
