import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:riflay/ui/widgets/app_dialog.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/appearance.dart';
import 'package:riflay/services/beta_features.dart';
import 'package:riflay/services/color_tools.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/player_presets.dart';
import 'package:riflay/services/video_mode.dart';
import 'package:riflay/services/ytmusic_web.dart';
import 'package:riflay/services/youtube_music_account.dart';
import 'package:riflay/ui/pages/lyrics_page.dart';
import 'package:riflay/ui/pages/player_presets_page.dart';
import 'package:riflay/ui/player/mini_player.dart';
import 'package:riflay/ui/player/more_sheet.dart';
import 'package:riflay/ui/player/now_playing_page.dart';
import 'package:riflay/ui/player/side_panel.dart';
import 'package:riflay/ui/player/player_styles_page.dart';
import 'package:riflay/ui/player/player_parts.dart';
import 'package:riflay/ui/player/player_glass.dart';
import 'package:riflay/ui/player/video_full_view.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/widgets/audio_visualizer.dart';
import 'package:riflay/ui/widgets/controls.dart';
import 'package:riflay/ui/widgets/faded_cover.dart';
import 'package:riflay/ui/widgets/signal_path.dart';
import 'package:riflay/ui/widgets/wavy_seek_track.dart' show PillSeekTrack;
import 'package:riflay/ui/widgets/stats_for_nerds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flutter_test_config.dart' show resetToClassic;

final _track = Track(id: 'style-test', uri: Uri.parse('file:///style-test.mp3'), title: 'Style test', artist: 'Artist');

class _Player extends PlayerController {
  _Player([Track? track]) : track = track ?? _track;
  final Track track;
  bool playing = false;
  int toggles = 0;
  LoopMode loop = LoopMode.off;
  bool shuffled = false;

  @override
  Track get currentTrack => track;
  @override
  List<Track> get queue => [track];
  @override
  bool get canPlay => true;
  @override
  bool get showsPlaying => playing;
  @override
  Duration? get duration => const Duration(minutes: 3);
  @override
  LoopMode get loopMode => loop;
  @override
  bool get shuffle => shuffled;
  @override
  Future<void> togglePlay() async {
    toggles++;
    playing = !playing;
    notifyListeners();
  }

  @override
  Future<void> cycleLoopMode() async {
    loop = LoopMode.values[(loop.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  @override
  Future<void> toggleShuffle() async {
    shuffled = !shuffled;
    notifyListeners();
  }
}

class _LikeAccount extends YoutubeMusicAccount {
  bool connected = false, liked = false;

  @override
  bool get canEdit => connected;
  @override
  bool isLiked(Track track) => liked;
  @override
  Future<void> setLiked(Track track, bool value) async {
    liked = value;
    notifyListeners();
  }

  void connect(bool value) {
    connected = value;
    notifyListeners();
  }
}

class _LikePlayer extends _Player {
  final account = _LikeAccount();
  @override
  YoutubeMusicAccount get ytMusic => account;
}

Finder _tip(String start) => find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith(start));

Widget _tree(_Player c, Size size, Widget page, {VoidCallback? onQueue}) => PlayerScope(
  controller: c,
  child: MaterialApp(
    home: ShellScope(
      compact: true,
      width: size.width,
      open: (_, {location}) {},
      openCollection: (_) {},
      openQueue: onQueue ?? () {},
      openNowPlaying: () {},
      openLyrics: () {},
      openDownloads: () {},
      importFromYoutube: ({url}) {},
      addFiles: () {},
      addFolder: null,
      child: page,
    ),
  ),
);

Future<_Player> _show(WidgetTester tester, Widget page, Size size, {Track? track, VoidCallback? onQueue}) async {
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[]), 'discord.enabled': false});
  final c = _Player(track);
  await tester.runAsync(c.load);
  // Kawaii's Music video background starts the video machinery (timers, a decoder): not what these tests are about.
  await tester.runAsync(() => Appearance.instance.setNowPlaying(NowPlayingBackground.color));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_tree(c, size, page, onQueue: onQueue));
  await tester.pump(const Duration(milliseconds: 100));
  return c;
}

Future<void> _close(WidgetTester tester, _Player c) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(() async => c.dispose());
}

void main() {
  final p = LayoutPrefs.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await resetToClassic();
    await Appearance.instance.setNowPlaying(NowPlayingBackground.color);
  });
  tearDown(() async {
    await resetToClassic();
    await Appearance.instance.setNowPlaying(NowPlayingBackground.color);
  });

  testWidgets('plain transport keeps a contrasting Pause glyph in light mode', (tester) async {
    final appearance = Appearance.instance;
    addTearDown(() => tester.runAsync(appearance.reset));
    await tester.runAsync(() => appearance.setTheme(ThemeChoice.catppuccinLatte));
    final player = await _show(tester, const Scaffold(body: PlayerControlsRow(plain: true)), const Size(390, 800));
    await tester.tap(find.byType(PlayButton));
    await tester.pumpAndSettle();
    final button = tester.widget<PlayButton>(find.byType(PlayButton));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(contrastRatio(button.iconColor!, button.color!), greaterThanOrEqualTo(4.5));
    await _close(tester, player);
  });

  testWidgets('white player glass keeps dark control icons in a dark theme', (tester) async {
    final appearance = Appearance.instance;
    addTearDown(() => tester.runAsync(appearance.reset));
    await tester.runAsync(() async {
      await appearance.setTheme(ThemeChoice.nord);
      await PlayerPreset.liquidKawaii.apply(p);
      await p.setPlayerGlassTint(GlassTint.light);
    });
    final player = await _show(
      tester,
      Scaffold(
        body: PartButton(icon: Icons.skip_next_rounded, tooltip: 'Next', onPressed: () {}),
      ),
      const Size(390, 800),
    );
    final button = tester.widget<IconButton>(find.byType(IconButton));
    expect(contrastRatio(button.style!.foregroundColor!.resolve({})!, Colors.white), greaterThanOrEqualTo(4.5));
    await _close(tester, player);
  });

  test('every player setting starts at the default, persists and resets', () async {
    await p.reset();
    expect(p.playerCover, PlayerCover.arcWave);
    expect(p.isCustomised, isFalse);
    await p.setPlayerCover(PlayerCover.background);
    await p.setPlayerHeader(PlayerHeader.playingFrom);
    await p.setTitleActions(TitleActions.plain);
    await p.setShowTimeLeft(true);
    await p.setTransport(PlayerTransport.pill);
    await p.setShowVolumeRow(false);
    await p.setBottomRow(PlayerBottomRow.minimal);
    await p.setLyricsLayout(LyricsLayout.topHeader);
    await p.setMiniPlayer(MiniPlayerStyle.capsule);
    await p.setAlbumHeader(AlbumHeaderStyle.hero);
    await p.setProgressShape(ProgressBarShape.pill);
    expect(p.isCustomised, isTrue);
    p.restore(const {});
    expect(p.playerCover, PlayerCover.arcWave);
    await p.load();
    expect(p.playerCover, PlayerCover.background);
    expect(p.playerHeader, PlayerHeader.playingFrom);
    expect(p.titleActions, TitleActions.plain);
    expect(p.showTimeLeft, isTrue);
    expect(p.transport, PlayerTransport.pill);
    expect(p.showVolumeRow, isFalse);
    expect(p.bottomRow, PlayerBottomRow.minimal);
    expect(p.lyricsLayout, LyricsLayout.topHeader);
    expect(p.miniPlayer, MiniPlayerStyle.capsule);
    expect(p.albumHeader, AlbumHeaderStyle.hero);
    expect(p.progressShape, ProgressBarShape.pill);
    p.restore({'playerCover': 'from-the-future', 'bottomRow': 'chips'});
    expect(p.playerCover, PlayerCover.arcWave);
    expect(p.bottomRow, PlayerBottomRow.chips);
    await p.reset();
    expect(p.isCustomised, isFalse);
    expect(p.showVolumeRow, isFalse);
    expect(p.lyricsLayout, LyricsLayout.bottomCard);
    expect(PlayerPreset.arcWave.changesTo(p), 0);
  });

  test('a preset writes each setting, and "matches" follows the settings, not a stored name', () async {
    expect(playerPresetName(), 'Classic');
    expect(PlayerPreset.stacked.changesTo(p), greaterThan(0));
    await PlayerPreset.stacked.apply(p);
    expect(p.playerCover, PlayerCover.background);
    expect(p.playerHeader, PlayerHeader.centered);
    expect(p.titleActions, TitleActions.boxed);
    expect(p.progressShape, ProgressBarShape.pill);
    expect(p.progressBar, ProgressBarStyle.thick);
    expect(p.transport, PlayerTransport.pill);
    expect(p.bottomRow, PlayerBottomRow.chips);
    expect(p.lyricsLayout, LyricsLayout.bottomCard);
    expect(p.miniPlayer, MiniPlayerStyle.classic);
    expect(p.albumHeader, AlbumHeaderStyle.classic);
    expect(p.showVolumeRow, isTrue);
    expect(p.volumeSlider, VolumeSliderShape.pill);
    expect(playerPresetName(), 'Stacked');
    await p.load();
    expect(playerPresetName(), 'Stacked', reason: 'saved as individual settings');

    await p.setTransport(PlayerTransport.plain);
    expect(playerPresetName(), isNull, reason: 'one part changed by hand: a custom mix');

    await PlayerPreset.kawaii.apply(p);
    expect(p.playerCover, PlayerCover.background);
    expect(p.playerHeader, PlayerHeader.playingFrom);
    expect(p.titleActions, TitleActions.plain);
    expect(p.progressShape, ProgressBarShape.wavy);
    expect(p.showVolumeRow, isFalse);
    expect(p.playingRow, PlayingRowStyle.card);
    expect(p.progressBar, ProgressBarStyle.thin);
    expect(p.showTimeLeft, isTrue);
    expect(p.transport, PlayerTransport.plain);
    expect(p.bottomRow, PlayerBottomRow.minimal);
    expect(p.lyricsLayout, LyricsLayout.topHeader);
    expect(p.miniPlayer, MiniPlayerStyle.capsule);
    expect(p.albumHeader, AlbumHeaderStyle.hero);
    expect(Appearance.instance.nowPlaying, NowPlayingBackground.video);
    expect(playerPresetName(), 'Kawaii');
    expect(PlayerPreset.kawaii.changesTo(p), 0);

    await PlayerPreset.classic.apply(p);
    expect(p.classicPlayerFace, isTrue);
    expect(PlayerPreset.classic.changesTo(p), 0);
    expect(p.visualizer, isTrue);
    expect(p.visualizerStyle, VisualizerStyle.pulse);
  });

  test('old saved cover shapes migrate to Square, Flower or Background', () {
    p.restore({'playerCover': 'fullBleed'});
    expect(p.playerCover, PlayerCover.background);
    p.restore({'playerCover': 'card'});
    expect(p.playerCover, PlayerCover.flower, reason: 'a card was the flower unless the shape setting said square');
    p.restore({'playerCover': 'card', 'visualizerCoverShape': 'square'});
    expect(p.playerCover, PlayerCover.square);
    p.restore({'visualizerCoverShape': 'square'});
    expect(p.playerCover, PlayerCover.square);
    p.restore(const {});
    expect(p.playerCover, PlayerCover.arcWave);
    expect(p.visualizerCoverShape, VisualizerCoverShape.flower);
  });

  testWidgets('Kawaii: no volume row, the speaker opens a volume popup in the Slider look, icons only', (tester) async {
    await tester.runAsync(() => PlayerPreset.kawaii.apply(p));
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    expect(find.byType(FadedCover), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget, reason: 'only the progress bar: no volume row');
    expect(_tip('Volume'), findsOneWidget);
    expect(_tip('Lyrics'), findsOneWidget);
    expect(find.text('Speaker'), findsNothing, reason: 'no caption while the sound plays here');
    expect(find.text('Listen together'), findsNothing, reason: 'no text on the buttons');
    await tester.tap(_tip('Volume'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNWidgets(2), reason: 'the popup has the volume slider');
    final popup = tester.element(find.byType(Slider).last);
    expect(SliderTheme.of(popup).trackShape, isA<PillSeekTrack>(), reason: 'Kawaii\'s Slider look is the pill');
    expect(find.byIcon(Icons.volume_mute_rounded), findsOneWidget, reason: 'mute, at the slider\'s low end');
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    await _close(tester, c);
  });

  testWidgets('Share is one tap away on every preset: a visible button, or in the More sheet', (tester) async {
    for (final preset in PlayerPreset.all) {
      await tester.runAsync(() => preset.apply(p));
      final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
      if (find.byTooltip('Share').evaluate().isEmpty) {
        await tester.tap(_tip('More'));
        await tester.pumpAndSettle();
        expect(find.text('Share'), findsOneWidget, reason: '${preset.name}: Share in the More sheet');
        Navigator.of(tester.element(find.text('Share'))).pop();
        await tester.pumpAndSettle();
      }
      await _close(tester, c);
    }
  });

  testWidgets('Detail stats open from the cover on every preset, the cover-as-page ones too', (tester) async {
    for (final preset in PlayerPreset.all) {
      await tester.runAsync(() => preset.apply(p));
      final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
      expect(find.byType(NowPlayingCover), findsOneWidget, reason: preset.name);
      unawaited(showDetailStats(tester.element(find.byType(NowPlayingCover))));
      await tester.pumpAndSettle();
      expect(find.text('Detail stats'), findsOneWidget, reason: '${preset.name}: the sheet is up');
      expect(tester.takeException(), isNull, reason: preset.name);
      Navigator.of(tester.element(find.text('Detail stats'))).pop();
      await tester.pumpAndSettle();
      await _close(tester, c);
    }
  });

  testWidgets('the Song / Video switch shows for a song with a video, fades, and comes back on a touch above', (
    tester,
  ) async {
    final song = Track.youtube(videoId: 'switch-test', title: 'Style test', artist: 'Artist');
    VideoMode.instance.debugSetFound('switch-test', const MusicVideo(videoId: 'switch-test'));
    addTearDown(() => VideoMode.instance.debugSetFound('switch-test', null));
    // Song picked: the switch still shows, and no video player starts (no media_kit in widget tests).
    VideoMode.instance.setOn(false);
    addTearDown(() => VideoMode.instance.setOn(true));
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915), track: song);
    double shown() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: find.byTooltip('Video'), matching: find.byType(AnimatedOpacity)).first,
        )
        .opacity;
    expect(find.byTooltip('Video'), findsOneWidget, reason: 'at the top, no ⋯ needed');
    expect(shown(), 1);
    await tester.pump(const Duration(seconds: 4));
    expect(shown(), 0, reason: 'out of the way of the cover');
    await tester.tapAt(const Offset(206, 300));
    await tester.pump();
    expect(shown(), 1, reason: 'a touch on the cover brings it back');
    await tester.pump(const Duration(seconds: 4));
    await tester.tapAt(const Offset(206, 860));
    await tester.pump();
    expect(shown(), 0, reason: 'the buttons below leave it hidden');
    await _close(tester, c);
    await tester.runAsync(() => p.setShowVideoSwitch(false));
    final off = await _show(tester, const NowPlayingPage(), const Size(412, 915), track: song);
    expect(find.byTooltip('Video'), findsNothing, reason: 'Off in Settings');
    await _close(tester, off);
    // VideoMode lets go of its views a moment after they close.
    await tester.pump(const Duration(minutes: 1));
  });

  for (final cover in [PlayerCover.square, PlayerCover.background]) {
    testWidgets('sidebar Song / Video overlays the ${cover.name} cover and hides when the pointer leaves', (
      tester,
    ) async {
      final song = Track.youtube(videoId: 'sidebar-switch', title: 'Sidebar song', artist: 'Artist');
      final mode = VideoMode.instance;
      mode.setOn(false);
      mode.debugSetFound('sidebar-switch', const MusicVideo(videoId: 'sidebar-switch'));
      addTearDown(() => mode.debugSetFound('sidebar-switch', null));
      await tester.runAsync(() => p.setPlayerCover(cover));
      final c = await _show(
        tester,
        Scaffold(body: NowPlayingSidePanel(onClose: () {})),
        const Size(400, 750),
        track: song,
      );

      final switchLabel = find.byTooltip('Video');
      final picture = cover == PlayerCover.square ? find.byType(NowPlayingCover) : find.byType(FadedCover);
      final pictureRect = tester.getRect(picture.first);
      expect(switchLabel.hitTestable(), findsNothing);
      expect(pictureRect.contains(tester.getCenter(switchLabel)), isTrue);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(200, 730));
      await mouse.moveTo(pictureRect.center);
      await tester.pumpAndSettle();
      expect(switchLabel.hitTestable(), findsOneWidget);

      await mouse.moveTo(tester.getCenter(switchLabel));
      await tester.pumpAndSettle();
      expect(switchLabel.hitTestable(), findsOneWidget);

      await mouse.moveTo(const Offset(200, 730));
      await tester.pumpAndSettle();
      expect(switchLabel.hitTestable(), findsNothing);
      expect(tester.getRect(picture.first), pictureRect);
      await mouse.removePointer();

      await tester.tapAt(pictureRect.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(switchLabel.hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 180));
      expect(switchLabel.hitTestable(), findsNothing);

      await tester.runAsync(() => p.setShowVideoSwitch(false));
      await tester.pump();
      expect(switchLabel, findsNothing);
      await _close(tester, c);
      await tester.pump(const Duration(minutes: 1));
    });
  }
  testWidgets('Crescent shows the quality badge right under the title, on phones and on desktop', (tester) async {
    await tester.runAsync(() => PlayerPreset.arcWave.apply(p));
    for (final size in const [Size(412, 915), Size(1280, 800)]) {
      final c = await _show(tester, const NowPlayingPage(), size);
      final badge = tester.getRect(find.byType(QualityBadge));
      final title = tester.getRect(find.text('Style test').first);
      expect(badge.top, closeTo(title.bottom, 8), reason: '$size: under the title');
      expect(badge.left, closeTo(title.left, 8), reason: '$size: lined up with it');
      await _close(tester, c);
    }
    await p.setShowQualityBadge(false);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    expect(find.byType(QualityBadge), findsNothing);
    await _close(tester, c);
  });

  testWidgets('Crescent shows only More, Previous, Play/Pause, Next and moves extra controls into two-stage More', (
    tester,
  ) async {
    await tester.runAsync(() => PlayerPreset.arcWave.apply(p));
    for (final size in const [Size(412, 915), Size(1280, 800)]) {
      var queueOpens = 0;
      final c = await _show(tester, const NowPlayingPage(), size, onQueue: () => queueOpens++);
      final quickMore = find.byKey(const ValueKey('crescent-quick-more'));
      final prev = find.byIcon(Icons.fast_rewind_rounded);
      final play = find.byIcon(Icons.play_arrow_rounded);
      final next = find.byIcon(Icons.fast_forward_rounded);
      expect(quickMore, findsOneWidget, reason: '$size');
      expect(prev, findsOneWidget, reason: '$size');
      expect(play, findsOneWidget, reason: '$size');
      expect(next, findsOneWidget, reason: '$size');
      expect(find.byTooltip('Volume'), findsNothing, reason: '$size: hidden in quick More');
      expect(find.byTooltip('Queue'), findsNothing, reason: '$size: hidden in quick More');
      expect(find.byIcon(Icons.repeat_rounded), findsNothing, reason: '$size: hidden in quick More');
      expect(tester.getRect(quickMore).bottom, lessThan(tester.getRect(prev).top));
      expect(tester.getRect(prev).bottom, lessThan(tester.getRect(play).top));
      expect(tester.getRect(play).bottom, lessThan(tester.getRect(next).top));

      // First tap on More opens the quick controls menu stacked vertically above the More pill.
      await tester.tap(quickMore);
      await tester.pumpAndSettle();
      final quickMenu = find.byKey(const ValueKey('crescent-quick-menu'));
      expect(quickMenu, findsOneWidget);
      expect(tester.getRect(quickMenu).bottom, lessThanOrEqualTo(tester.getRect(quickMore).top));
      expect(tester.getCenter(find.byTooltip('Volume')).dx, closeTo(tester.getCenter(quickMore).dx, 4));
      expect(tester.getCenter(find.byTooltip('Queue')).dy, lessThan(tester.getCenter(find.byTooltip('Volume')).dy));
      expect(find.byTooltip('Volume'), findsOneWidget);
      expect(find.byTooltip('Queue'), findsOneWidget);
      expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
      expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);
      expect(find.byKey(const ValueKey('crescent-full-more')), findsOneWidget);

      // Repeat and Shuffle update live inside the quick menu.
      final loopBefore = c.loop;
      await tester.tap(find.byIcon(Icons.repeat_rounded));
      await tester.pump();
      expect(c.loop, isNot(loopBefore));
      await tester.tap(find.byIcon(Icons.shuffle_rounded));
      await tester.pump();
      expect(c.shuffled, isTrue);

      // Volume opens the shared volume sheet.
      await tester.tap(find.byTooltip('Volume'));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerVolumeRow), findsOneWidget, reason: '$size: the shared volume popup');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // Reopen quick menu and tap Queue.
      await tester.tap(quickMore);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Queue'));
      await tester.pumpAndSettle();
      expect(queueOpens, 1);

      // Reopen quick menu and tap the second More to open the full PlayerMoreSheet.
      await tester.tap(quickMore);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('crescent-full-more')));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerMoreSheet), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await _close(tester, c);
    }
  });

  testWidgets('Crescent has no close arrow, its handle closes, and its cover has a fullscreen button', (tester) async {
    await tester.runAsync(() => PlayerPreset.arcWave.apply(p));
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget, reason: 'the handle');
    final fullscreen = find.byKey(const ValueKey('crescent-fullscreen'));
    expect(fullscreen, findsOneWidget);
    await tester.tap(fullscreen);
    await tester.pumpAndSettle();
    expect(find.byType(VideoFullView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(VideoFullView), findsNothing);
    // Let VideoMode's 2s view-removal cleanup timer drain before teardown.
    await tester.pump(const Duration(seconds: 3));
    await _close(tester, c);
  });

  testWidgets('Kawaii puts the quality badge in the time row, between the two times', (tester) async {
    await tester.runAsync(() => PlayerPreset.kawaii.apply(p));
    expect(p.qualityBadgePlace, QualityBadgePlace.timeRow);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    final badge = tester.getCenter(find.byType(QualityBadge));
    final seek = tester.getRect(find.byType(SeekBar));
    expect(badge.dx, closeTo(seek.center.dx, 16));
    expect(badge.dy, greaterThan(tester.getCenter(find.byType(Slider)).dy), reason: 'under the bar, on the time row');
    await _close(tester, c);
    await PlayerPreset.classic.apply(p);
    expect(p.qualityBadgePlace, QualityBadgePlace.timeRow, reason: 'Classic uses the time row by default');
  });

  testWidgets('the quality badge is on every preset until its own switch hides it', (tester) async {
    for (final preset in PlayerPreset.all) {
      await tester.runAsync(() => preset.apply(p));
      var c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
      expect(find.byType(QualityBadge), findsOneWidget, reason: preset.name);
      await _close(tester, c);
    }
    await p.setShowQualityBadge(false);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    expect(find.byType(QualityBadge), findsNothing);
    await _close(tester, c);
  });

  testWidgets('Kawaii lyrics: one header row, with the lyrics options in its More menu', (tester) async {
    await tester.runAsync(() => PlayerPreset.kawaii.apply(p));
    final c = await _show(tester, const LyricsPage(fullScreen: true), const Size(412, 915));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(LyricsTopHeader), findsOneWidget);
    expect(find.byType(LyricsExtrasButtons), findsNothing, reason: 'no second row');
    expect(_tip('More'), findsOneWidget);
    expect(_tip('Close'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, c);
  });

  testWidgets('the Share pair hides Like while signed out and follows login, like and logout', (tester) async {
    final c = _LikePlayer();
    final track = Track.youtube(videoId: 'liked-test', title: 'Test', artist: 'Artist');
    await tester.pumpWidget(_tree(c, const Size(412, 915), Scaffold(body: SharePair(track: track))));
    expect(find.byTooltip('Share'), findsOneWidget);
    expect(find.byTooltip('Add to Liked music'), findsNothing);

    c.account.connect(true);
    await tester.pump();
    expect(find.byTooltip('Add to Liked music'), findsOneWidget);
    await tester.tap(find.byTooltip('Add to Liked music'));
    await tester.pumpAndSettle();
    expect(c.account.liked, isTrue);
    expect(find.byTooltip('Remove from Liked music'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove from Liked music'));
    await tester.pumpAndSettle();
    expect(c.account.liked, isFalse);

    c.account.connect(false);
    await tester.pump();
    expect(find.byTooltip('Add to Liked music'), findsNothing);
    expect(find.byTooltip('Share'), findsOneWidget);
    await _close(tester, c);
  });

  testWidgets('Stacked: a joined Share pair, the bottom buttons each on its own, and a round More', (tester) async {
    await tester.runAsync(() => PlayerPreset.stacked.apply(p));
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    // Only the Share pair is joined; Queue, Sleep timer, Shuffle, Lyrics and Repeat are separate round buttons.
    expect(find.byType(JoinedButtons), findsOneWidget);
    expect(tester.widgetList<JoinedButtons>(find.byType(JoinedButtons)).where((j) => j.outlined), isEmpty);
    // One capsule in five pieces: round only at its two ends (Queue on the left, Repeat on the right).
    for (final tip in ['Queue', 'Sleep timer', 'Lyrics']) {
      expect(_tip(tip), findsWidgets, reason: tip);
    }
    BorderRadius corners(String tip) =>
        ((tester.widget<Material>(find.ancestor(of: _tip(tip), matching: find.byType(Material)).first).shape!
                    as RoundedRectangleBorder)
                .borderRadius
            as BorderRadius);
    expect(corners('Queue').topLeft.x, 24);
    expect(corners('Queue').topRight.x, lessThan(24));
    expect(corners('Lyrics').topLeft.x, lessThan(24));
    expect(_tip('More'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester, c);
  });

  testWidgets('the presets page asks first, then applies', (tester) async {
    await _show(tester, const PlayerPresetsPage(), const Size(412, 915));
    await _appPresets(tester);
    expect(find.text('Your settings match Classic'), findsOneWidget);
    await tester.tap(find.text('Stacked'));
    await tester.pumpAndSettle();
    expect(find.textContaining('This changes'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(p.classicPlayerFace, isTrue);
    await tester.tap(find.text('Stacked'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(p.transport, PlayerTransport.pill);
    expect(find.text('Your settings match Stacked'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the presets page saves the look under a name, and renames and deletes it', (tester) async {
    CustomPresets.instance.presets = const [];
    await _show(tester, const PlayerPresetsPage(), const Size(412, 915));
    await _appPresets(tester);
    await tester.tap(find.text('Save this look as a preset'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Stacked');
    await tester.pump();
    expect(find.text('Riflay already has a preset with this name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Mine');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(CustomPresets.instance.presets.single.name, 'Mine');
    expect(find.text('Your presets'), findsOneWidget);
    expect(find.text('Your settings match Classic'), findsOneWidget, reason: 'Riflay\'s own name comes first');

    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename preset').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ours');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Ours'), findsOneWidget);

    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(CustomPresets.instance.presets, isEmpty);
    expect(find.text('Your presets'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the presets page can select the normal and Liquid variants separately', (tester) async {
    final c = await _show(tester, const PlayerPresetsPage(), const Size(412, 915));
    await _appPresets(tester);
    await tester.runAsync(() => PlayerPreset.liquidKawaii.apply(p));
    await tester.pumpAndSettle();
    expect(find.text('Your settings match Liquid Kawaii'), findsOneWidget);

    for (final preset in [
      PlayerPreset.kawaii,
      PlayerPreset.liquidKawaii,
      PlayerPreset.stacked,
      PlayerPreset.liquidStacked,
    ]) {
      await tester.scrollUntilVisible(find.text(preset.name), 180, scrollable: find.byType(Scrollable).first);
      // Built is not yet on screen: bring the card fully into view.
      await tester.ensureVisible(find.text(preset.name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(preset.name));
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget, reason: 'the other preset must be selectable');
      await tester.tap(find.text('Apply'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(p.tabBar, preset.tabBar);
      expect(p.playerGlassControls, preset.glassControls);
      tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('Your settings match ${preset.name}'), findsOneWidget);
    }
    await _close(tester, c);
  });

  for (final preset in [PlayerPreset.liquidStacked, PlayerPreset.liquidKawaii]) {
    testWidgets('${preset.name} gives transparent player controls liquid surfaces and keeps playback usable', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await preset.apply(p);
        await p.setShowPlayerClose(true);
      });
      final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
      expect(find.byType(PlayerGlassLayer), findsOneWidget);
      expect(find.byType(LiquidGlass), findsWidgets);
      expect(find.ancestor(of: _tip('Close').first, matching: find.byType(LiquidGlass)), findsWidgets);
      // The seek bar, Play and volume stay solid; Liquid Stacked's previous and next are glass, Kawaii's solid.
      expect(find.ancestor(of: find.byType(SeekBar).first, matching: find.byType(LiquidGlass)), findsNothing);
      expect(find.ancestor(of: _tip('Play').first, matching: find.byType(LiquidGlass)), findsNothing);
      for (final tip in ['Previous', 'Next']) {
        expect(
          find.ancestor(of: _tip(tip).first, matching: find.byType(LiquidGlass)),
          preset == PlayerPreset.liquidStacked ? findsWidgets : findsNothing,
          reason: tip,
        );
      }
      expect(find.descendant(of: find.byType(PlayerVolumeRow), matching: find.byType(LiquidGlass)), findsNothing);
      if (preset == PlayerPreset.liquidKawaii) {
        // Volume and Listen together sit on one glass capsule; the icons themselves are plain on it.
        expect(
          find.ancestor(of: _tip('Volume').first, matching: find.byType(LiquidGlass)),
          findsOneWidget,
          reason: 'the capsule\'s glass, and no glass of its own inside it',
        );
        // More beside the title stays a plain icon (as Like does; this test's song can't be liked).
        expect(find.ancestor(of: _tip('More').first, matching: find.byType(LiquidGlass)), findsNothing);
      }
      await tester.tap(_tip('Play').first);
      await tester.pump();
      expect(c.toggles, 1);
      expect(tester.takeException(), isNull);
      await _close(tester, c);
    });
  }

  testWidgets('Liquid Kawaii turns on Liquid Glass controls alone', (tester) async {
    await tester.runAsync(() async {
      await p.setGlassSeekBar(true);
      await p.setGlassTransport(true);
      await p.setGlassVolume(true);
      await PlayerPreset.liquidKawaii.apply(p);
    });
    expect(p.playerGlassControls, isTrue);
    expect([p.glassSeekBar, p.glassTransport, p.glassVolume], [false, false, false]);
    expect(PlayerPreset.liquidKawaii.changesTo(p), 0);
  });

  for (final preset in [PlayerPreset.liquidStacked, PlayerPreset.liquidKawaii]) {
    testWidgets('${preset.name} frosts the seek bar, transport and volume when their switches are on', (tester) async {
      await tester.runAsync(() => preset.apply(p));
      await tester.runAsync(() async {
        await p.setGlassSeekBar(true);
        await p.setGlassTransport(true);
        await p.setGlassVolume(true);
      });
      final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
      expect(find.ancestor(of: find.byType(SeekBar).first, matching: find.byType(LiquidGlass)), findsWidgets);
      for (final tip in ['Previous', 'Next']) {
        expect(
          find.ancestor(of: _tip(tip).first, matching: find.byType(LiquidGlass)),
          findsWidgets,
          reason: tip,
        );
      }
      if (preset == PlayerPreset.liquidKawaii) {
        expect(find.ancestor(of: _tip('Play').first, matching: find.byType(LiquidGlass)), findsWidgets);
      }
      // Kawaii has no volume row: its volume is the speaker pill in the bottom row.
      expect(
        preset == PlayerPreset.liquidKawaii
            ? find.ancestor(of: _tip('Volume').first, matching: find.byType(LiquidGlass))
            : find.descendant(of: find.byType(PlayerVolumeRow), matching: find.byType(LiquidGlass)),
        findsWidgets,
      );
      await tester.runAsync(() async {
        await p.setGlassSeekBar(false);
        await p.setGlassTransport(false);
        await p.setGlassVolume(false);
      });
      await _close(tester, c);
    });
  }

  testWidgets('Liquid Kawaii: shuffle, repeat and Close are glass circles, not squircles', (tester) async {
    await tester.runAsync(() async {
      await PlayerPreset.liquidKawaii.apply(p);
      await p.setShowPlayerClose(true);
    });
    final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
    for (final tip in ['Enable shuffle', 'Enable repeat', 'Close']) {
      final glass = find.ancestor(of: _tip(tip).first, matching: find.byType(LiquidGlass)).first;
      expect(tester.widget<LiquidGlass>(glass).shape, isA<LiquidOval>(), reason: tip);
      final size = tester.getSize(glass);
      expect(size.width, size.height, reason: '$tip: an oval on a square is a circle');
    }
    await _close(tester, c);
  });

  testWidgets('Liquid Stacked: glass previous and next on their own, a solid Play pill', (tester) async {
    await tester.runAsync(() => p.setGlassTransport(false));
    await tester.runAsync(() => PlayerPreset.liquidStacked.apply(p));
    expect(p.glassTransport, isTrue);
    final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
    for (final tip in ['Previous', 'Next']) {
      expect(
        find.ancestor(of: _tip(tip).first, matching: find.byType(LiquidGlass)),
        findsWidgets,
        reason: tip,
      );
    }
    expect(find.ancestor(of: _tip('Play').first, matching: find.byType(LiquidGlass)), findsNothing);
    await tester.runAsync(() => p.setGlassTransport(false));
    await _close(tester, c);
  });

  // Cover: Background has no frame to ring, so the strip is its only visualizer; Stacked keeps a framed cover.
  for (final (name, setup) in <(String, Future<void> Function())>[
    ('Cover: Background', () => p.setPlayerCover(PlayerCover.background)),
    ('Stacked', () => PlayerPreset.stacked.apply(p)),
  ]) {
    testWidgets('$name (not Classic) draws the linear visualizer styles in a strip above the title', (tester) async {
      addTearDown(() => BetaFeatures.instance.set(BetaFeature.audioVisualizer, false));
      await tester.runAsync(setup);
      await tester.runAsync(() => p.setVisualizer(true));
      await tester.runAsync(() => p.setVisualizerStyle(VisualizerStyle.bars));
      expect(p.classicPlayerFace, isFalse);
      final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
      expect(
        find.byWidgetPredicate((w) => w is AudioVisualizer && w.linearOnly),
        findsOneWidget,
        reason: 'Bars has nowhere else to draw',
      );
      expect(tester.takeException(), isNull);
      await _close(tester, c);
    });
  }

  testWidgets('a phone held sideways: no Cover: Background behind the page, and a one-line Playing from', (
    tester,
  ) async {
    await tester.runAsync(() => PlayerPreset.liquidStacked.apply(p));
    // A 20:9 phone turned sideways, in logical pixels.
    final c = await _show(tester, const NowPlayingPage(), const Size(817, 375));
    expect(find.byType(FadedCover), findsNothing, reason: 'the cover (or its video) sits beside the controls instead');
    final label = find.text('PLAYING FROM');
    expect(label, findsOneWidget);
    expect(tester.getSize(label).height, lessThan(24), reason: 'one line, not a word a line');
    expect(tester.takeException(), isNull);
    await _close(tester, c);
  });

  testWidgets('normal Stacked and Kawaii keep their original player surfaces', (tester) async {
    for (final preset in [PlayerPreset.stacked, PlayerPreset.kawaii]) {
      await tester.runAsync(() => preset.apply(p));
      final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
      expect(find.byType(LiquidGlass), findsNothing);
      await _close(tester, c);
    }
  });

  testWidgets('Lightweight keeps Liquid player controls usable without rendering glass', (tester) async {
    await tester.runAsync(() => PlayerPreset.liquidStacked.apply(p));
    p.performance = PerformanceMode.lightweight;
    final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
    expect(find.byType(LiquidGlass), findsNothing);
    await tester.tap(_tip('Play').first);
    await tester.pump();
    expect(c.toggles, 1);
    expect(tester.takeException(), isNull);
    await _close(tester, c);
  });

  testWidgets('Stacked parts: header, share, pill Play, bottom chips with Lyrics, volume; Play toggles', (
    tester,
  ) async {
    await PlayerPreset.stacked.apply(p);
    final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
    expect(find.text('Now Playing'), findsOneWidget);
    // The test font is as wide as it is tall, so the title may scroll (two copies) beside the two buttons.
    expect(find.text('Style test'), findsWidgets);
    expect(_tip('Share'), findsOneWidget);
    expect(_tip('Add to Liked music'), findsNothing, reason: 'a file cannot be liked on YouTube Music');
    expect(find.text('Play'), findsOneWidget);
    for (final t in ['Queue', 'Sleep timer', 'Enable shuffle', 'Lyrics', 'Enable repeat', 'More', 'Previous', 'Next']) {
      expect(_tip(t), findsOneWidget, reason: t);
    }
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget, reason: 'Stacked has its volume row, as a pill');
    expect(find.byType(Slider), findsNWidgets(2), reason: 'the progress bar and the volume slider');
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(c.toggles, 1);
    expect(find.text('Pause'), findsOneWidget);
    await _close(tester, c);
  });

  testWidgets('time left counts down on the right of the progress bar', (tester) async {
    await p.setShowTimeLeft(true);
    final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
    expect(find.text('-3:00'), findsOneWidget);
    await _close(tester, c);
  });

  for (final row in PlayerBottomRow.values) {
    testWidgets('bottom row ${row.label} always has Lyrics', (tester) async {
      await p.setBottomRow(row);
      final c = await _show(tester, const NowPlayingPage(), const Size(360, 640));
      expect(_tip('Lyrics'), findsOneWidget);
      expect(_tip('Queue'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester, c);
    });
  }

  for (final size in const [Size(360, 640), Size(412, 915)]) {
    for (final preset in PlayerPreset.all) {
      testWidgets('${preset.name} fits ${size.width.toInt()}x${size.height.toInt()}: player, lyrics, mini player', (
        tester,
      ) async {
        final dir = Directory.systemTemp.createTempSync('riflay-style-test');
        UserLyrics.dirOverride = dir;
        addTearDown(() {
          UserLyrics.dirOverride = null;
          try {
            dir.deleteSync(recursive: true);
          } on FileSystemException {
            // Windows may still hold the file for a moment; it is a temp folder.
          }
        });
        await tester.runAsync(() async {
          await preset.apply(p);
          await p.setShowPlayerClose(true);
        });
        final track = _track;
        await tester.runAsync(() => UserLyrics.save(track, '[00:00.00]Some words\n[00:10.00]More words'));

        var c = await _show(tester, const NowPlayingPage(), size);
        expect(_tip('Lyrics'), findsOneWidget, reason: 'Now Playing');
        expect(_tip('Close'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Now Playing');
        await _close(tester, c);

        c = await _show(tester, const LyricsPage(fullScreen: true), size);
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull, reason: 'Lyrics page');
        if (preset.lyrics != LyricsLayout.classic) expect(_tip('More'), findsOneWidget);
        if (preset.lyrics == LyricsLayout.bottomCard) {
          expect(_tip('Now Playing'), findsOneWidget, reason: 'expand button');
          expect(find.byType(SeekBar), findsOneWidget);
        }
        await _close(tester, c);

        c = await _show(
          tester,
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiniPlayer(onOpen: () {}),
            ),
          ),
          size,
        );
        expect(tester.takeException(), isNull, reason: 'Mini player');
        expect(_tip('Next'), findsOneWidget);
        expect(_tip('Previous'), preset.mini == MiniPlayerStyle.capsule ? findsOneWidget : findsNothing);
        await _close(tester, c);
      });
    }
  }

  for (final size in const [Size(360, 640), Size(412, 915)]) {
    testWidgets(
      'every mix of cover, top, title buttons, controls and bottom row fits ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        final c = await _show(tester, const SizedBox(), size);
        var n = 0;
        // Crescent and Modern Vinyl are full-bleed layouts of their own (no classic top or bottom rows to mix).
        for (final cover in PlayerCover.values.where((c) => c != PlayerCover.arcWave && c != PlayerCover.vinyl)) {
          for (final header in PlayerHeader.values) {
            for (final actions in TitleActions.values) {
              for (final transport in PlayerTransport.values) {
                for (final bottom in PlayerBottomRow.values) {
                  p
                    ..playerCover = cover
                    ..playerHeader = header
                    ..titleActions = actions
                    ..transport = transport
                    ..bottomRow = bottom
                    ..showVolumeRow = n.isEven
                    ..qualityBadgePlace = n % 3 == 0 ? QualityBadgePlace.timeRow : QualityBadgePlace.underArtist;
                  await tester.pumpWidget(
                    _tree(c, size, KeyedSubtree(key: ValueKey(n++), child: const NowPlayingPage())),
                  );
                  await tester.pump();
                  final mix = '$cover $header $actions $transport $bottom';
                  expect(tester.takeException(), isNull, reason: mix);
                  expect(_tip('Lyrics'), findsOneWidget, reason: mix);
                  expect(_tip('More'), findsOneWidget, reason: '$mix: exactly one More');
                  expect(find.byType(QualityBadge), findsOneWidget, reason: '$mix: the quality badge stays');
                  if (actions == TitleActions.boxed) expect(_tip('Share'), findsOneWidget, reason: '$mix: Share');
                }
              }
            }
          }
        }
        await _close(tester, c);
      },
    );
  }

  testWidgets('holding Now Playing opens Styles: a swipe tries a preset on, Back undoes it and Set keeps it', (
    tester,
  ) async {
    await PlayerPreset.classic.apply(p);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    final before = jsonEncode(p.toJson());
    await tester.longPressAt(const Offset(206, 300));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerStylesPage), findsOneWidget);
    expect(find.text('Styles'), findsOneWidget);
    expect(find.text(PlayerPreset.mobilePlayerPresets.first.name), findsWidgets);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(PlayerPreset.mobilePlayerPresets[1].matches(p), isTrue, reason: 'the card in the middle is tried on');
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(PlayerStylesPage), findsNothing);
    expect(jsonEncode(p.toJson()), before, reason: 'leaving without Set puts the look back');

    await tester.longPressAt(const Offset(206, 300));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set').hitTestable());
    await tester.pumpAndSettle();
    expect(PlayerPreset.mobilePlayerPresets[1].matches(p), isTrue, reason: 'Set keeps the preset');
    await _close(tester, c);
  });

  testWidgets('Styles puts a look on only once the row comes to rest, never in the middle of a swipe', (tester) async {
    await PlayerPreset.classic.apply(p);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    final before = jsonEncode(p.toJson());
    await tester.longPressAt(const Offset(206, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(jsonEncode(p.toJson()), before, reason: 'nothing is tried on while the page is still opening');
    await tester.pumpAndSettle();
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(PlayerPreset.mobilePlayerPresets[1].matches(p), isFalse, reason: 'still moving');
    await tester.pumpAndSettle();
    expect(PlayerPreset.mobilePlayerPresets[1].matches(p), isTrue, reason: 'at rest: its look is on');
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(jsonEncode(p.toJson()), before);
    await _close(tester, c);
  });

  testWidgets('Set without a swipe keeps the look from before, even while the other cards are being pictured', (
    tester,
  ) async {
    await PlayerPreset.classic.apply(p);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    final before = jsonEncode(p.toJson());
    await tester.longPressAt(const Offset(206, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Set').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(PlayerStylesPage), findsNothing);
    expect(jsonEncode(p.toJson()), before);
    // The picturing it cut short waits out its last short delay.
    await tester.pump(const Duration(seconds: 1));
    expect(jsonEncode(p.toJson()), before);
    await _close(tester, c);
  });

  testWidgets('Styles saves the look on screen as one of your own presets, which joins the row', (tester) async {
    await PlayerPreset.classic.apply(p);
    final c = await _show(tester, const NowPlayingPage(), const Size(412, 915));
    await tester.longPressAt(const Offset(206, 300));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save this look as a preset').hitTestable());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mine');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(CustomPresets.instance.presets.map((x) => x.name), contains('Mine'));
    expect(find.text('Mine'), findsWidgets, reason: 'the saved one is the card in the middle');
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(PlayerPreset.mobilePlayerPresets[1].matches(p), isTrue, reason: 'what was saved stays on');
    await CustomPresets.instance.remove(CustomPresets.instance.presets.firstWhere((x) => x.name == 'Mine'));
    await _close(tester, c);
  });
}

/// The presets page opens on the Media Player styles; Riflay's whole-app presets are its second tab.
Future<void> _appPresets(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.auto_awesome_mosaic_rounded));
  await tester.pumpAndSettle();
}
