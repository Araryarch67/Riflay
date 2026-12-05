import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/main.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/player_panels.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'flutter_test_config.dart' show resetToClassic;

class _SongPlayer extends PlayerController {
  final track = Track(id: 'morph', uri: Uri.parse('file:///morph.mp3'), title: 'Morph', artist: 'Artist');
  @override
  Track get currentTrack => track;
}

Future<void> _app(WidgetTester tester, TabBarStyle style, {Motion motion = Motion.full}) async {
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'discord.enabled': false});
  await resetToClassic();
  final c = _SongPlayer();
  await tester.runAsync(c.load);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orig = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    if (!s.contains('google_fonts') && !s.contains('GoogleFonts') && !s.contains('MissingPlugin')) orig?.call(d);
  };
  addTearDown(() => FlutterError.onError = orig);
  await tester.pumpWidget(RiflayApp(controller: c));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.runAsync(() async {
    await LayoutPrefs.instance.setTabBar(style);
    await LayoutPrefs.instance.setMotion(motion);
  });
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

final _morph = find.byKey(const ValueKey('player-morph-frame'));

Finder _mini(TabBarStyle style) => style == TabBarStyle.glass ? find.byType(GlassMiniPlayer) : find.byType(MiniPlayer);

void main() {
  for (final style in TabBarStyle.values) {
    testWidgets('${style.name}: tapping the mini player grows it into Now Playing', (tester) async {
      await _app(tester, style);
      final origin = tester.getRect(_mini(style));
      await tester.tap(_mini(style));
      // The tap reaches the shell a few frames on; the first frame of the morph is where it starts.
      for (var i = 0; i < 400 && _morph.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      final start = tester.getRect(_morph);
      // The first frame lands a step into the curve, so close to the mini player rather than on it.
      expect((start.center - origin.center).distance, lessThan(40), reason: 'it starts at its own mini player');
      expect(start.width, closeTo(origin.width, origin.width * 0.15));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_morph, findsOneWidget);
      final early = tester.getRect(_morph);
      expect(early.top, lessThan(origin.top));
      expect(early.top, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getRect(_morph).top, lessThan(early.top), reason: 'it keeps growing upward');
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NowPlayingPage), findsOneWidget);
      expect(tester.getRect(_morph), tester.getRect(find.byType(NowPlayingPage)), reason: 'it fills the route');
      await _settle(tester);
    });

    testWidgets('${style.name}: Back shrinks Now Playing into the mini player', (tester) async {
      await _app(tester, style);
      final origin = tester.getRect(_mini(style));
      await tester.tap(_mini(style));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final shrinking = tester.getRect(_morph);
      expect(shrinking.top, greaterThan(0));
      expect(shrinking.top, lessThan(origin.top));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(NowPlayingPage), findsNothing);
      expect(_morph, findsNothing);
      expect(_mini(style), findsOneWidget);
      await _settle(tester);
    });

    testWidgets('${style.name}: Reduced motion fades Now Playing in instead of morphing', (tester) async {
      await _app(tester, style, motion: Motion.reduced);
      await tester.tap(_mini(style));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(_morph, findsNothing);
      expect(find.byType(NowPlayingPage), findsOneWidget);
      expect(
        find.ancestor(of: find.byType(NowPlayingPage), matching: find.byType(FadeTransition)),
        findsWidgets,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NowPlayingPage), findsNothing);
      await _settle(tester);
    });
  }
}
