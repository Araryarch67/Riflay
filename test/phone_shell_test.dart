import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/main.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/player_panels.dart';
import 'package:riflay/ui/player/player_common.dart' show ArtistLinks;
import 'package:riflay/services/lyrics.dart';
import 'package:riflay/ui/pages/lyrics_page.dart';
import 'package:riflay/ui/widgets/controls.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/pages/collection_page.dart';
import 'package:riflay/ui/pages/youtube_music_page.dart' show RemoteCollectionPage;
import 'package:riflay/ui/pages/home_page.dart';
import 'package:riflay/ui/pages/search_page.dart';
import 'package:riflay/ui/pages/library_page.dart';
import 'package:riflay/ui/pages/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlPlayer extends PlayerController {
  final track = Track(
    id: 'control-test',
    uri: Uri.parse('file:///control-test.mp3'),
    title: 'Control test',
    artist: 'Artist',
  );
  @override
  Track get currentTrack => track;
}

Future<PlayerController> _app(WidgetTester tester, Size size, {PlayerController? controller}) async {
  SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[])});
  final c = controller ?? PlayerController();
  await tester.runAsync(c.load);
  tester.view.physicalSize = size;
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
  return c;
}

/// The two panels on their own, in the scope the shell gives them.
Future<PlayerController> _panels(
  WidgetTester tester,
  Widget panel, {
  PlayerController? controller,
  bool initialize = true,
}) async {
  if (initialize) SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[])});
  final c = controller ?? PlayerController();
  if (initialize) await tester.runAsync(c.load);
  await tester.pumpWidget(
    PlayerScope(
      controller: c,
      child: MaterialApp(
        home: ShellScope(
          compact: false,
          width: 1000,
          open: (_, {location}) {},
          openCollection: (_) {},
          openQueue: () {},
          openNowPlaying: () {},
          openLyrics: () {},
          openDownloads: () {},
          importFromYoutube: ({url}) {},
          addFiles: () {},
          addFolder: null,
          child: Scaffold(body: panel),
        ),
      ),
    ),
  );
  return c;
}

/// Finish the selected page transition before tapping through its reveal mask.
Future<void> _finishMotion(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(LayoutPrefs.pageDuration() + const Duration(milliseconds: 100));
  await tester.pump();
}

Future<void> _chooseArtistFromMenu(WidgetTester tester, String title) async {
  final action = find.text(title);
  if (action.evaluate().isEmpty) {
    await tester.tap(find.text('More options'));
    await tester.pump();
    await _finishMotion(tester);
  }
  await tester.tap(action);
}

void main() {
  testWidgets('phone startup builds only its visible home, without hidden tab pages or a desktop copy', (tester) async {
    await _app(tester, const Size(400, 800));
    debugPrint(
      'PHONE_STARTUP elements=${tester.allElements.length} navigators=${find.byType(Navigator, skipOffstage: false).evaluate().length}',
    );
    expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);
    expect(find.byType(SearchPage, skipOffstage: false), findsNothing);
    expect(find.byType(LibraryPage, skipOffstage: false), findsNothing);
    expect(find.byType(SettingsPage, skipOffstage: false), findsNothing);
    expect(find.byType(Navigator, skipOffstage: false), findsNWidgets(2));
  });

  testWidgets('a phone tab loads on first visit and keeps its state on return', (tester) async {
    await _app(tester, const Size(400, 800));
    expect(find.byType(SearchPage, skipOffstage: false), findsNothing);
    await tester.tap(find.byTooltip('Search').last);
    await _finishMotion(tester);
    final search = tester.state(find.byType(SearchPage));
    await tester.tap(find.byTooltip('Home').last);
    await _finishMotion(tester);
    expect(find.byType(SearchPage), findsNothing);
    expect(find.byType(SearchPage, skipOffstage: false), findsOneWidget);
    await tester.tap(find.byTooltip('Search').last);
    await _finishMotion(tester);
    expect(identical(tester.state(find.byType(SearchPage)), search), true);
    expect(find.byType(LibraryPage, skipOffstage: false), findsNothing);
  });

  testWidgets('Search waits for a tap before showing the phone keyboard, including revisits', (tester) async {
    await _app(tester, const Size(400, 800));
    await tester.tap(find.byTooltip('Search').last);
    await _finishMotion(tester);
    final field = find.widgetWithText(TextField, 'What do you want to play?').first;
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(field);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byTooltip('Home').last);
    await _finishMotion(tester);
    await tester.tap(find.byTooltip('Search').last);
    await _finishMotion(tester);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  for (final menu in [false, true]) {
    testWidgets('phone artist ${menu ? 'menu' : 'name'} opens above the full-screen player', (tester) async {
      await _app(tester, const Size(400, 800), controller: _ArtistPlayer());
      ShellScope.of(tester.element(find.byType(MiniPlayer))).openNowPlaying();
      await tester.pump();
      await _finishMotion(tester);
      if (menu) {
        await tester.tap(find.byTooltip('More').last);
        await tester.pump();
        await _finishMotion(tester);
        await tester.tap(find.byTooltip('More options for Control test').last);
        await tester.pump();
        await _finishMotion(tester);
        await _chooseArtistFromMenu(tester, 'Go to artist');
      } else {
        await tester.tap(find.descendant(of: find.byType(NowPlayingPage), matching: find.text('Artist')).first);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(NowPlayingPage), findsNothing);
      expect(find.byType(CollectionPage), findsOneWidget);
      expect(find.text('Artist'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  for (final menu in [false, true]) {
    testWidgets('a song by two artists opens the second one\'s page from its ${menu ? 'menu' : 'name'}', (
      tester,
    ) async {
      await _app(tester, const Size(400, 800), controller: _DuetPlayer());
      ShellScope.of(tester.element(find.byType(MiniPlayer))).openNowPlaying();
      await tester.pump();
      await _finishMotion(tester);
      if (menu) {
        await tester.tap(find.byTooltip('More').last);
        await tester.pump();
        await _finishMotion(tester);
        await tester.tap(find.byTooltip('More options for Duet test').last);
        await tester.pump();
        await _finishMotion(tester);
        await _chooseArtistFromMenu(tester, 'Go to Vestia Zeta');
      } else {
        final line = find.descendant(of: find.byType(NowPlayingPage), matching: find.byType(ArtistLinks)).first;
        // The second name, right of the middle of the line.
        final box = tester.getRect(line);
        await tester.tapAt(Offset(box.left + box.width * 0.75, box.center.dy));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(NowPlayingPage), findsNothing);
      expect(find.byType(CollectionPage), findsOneWidget);
      expect(tester.widget<CollectionPage>(find.byType(CollectionPage)).collection.title, 'Vestia Zeta');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop: the side panel\'s song menu opens the artist', (tester) async {
    await _app(tester, const Size(1400, 900), controller: _ArtistPlayer());
    await tester.pump(const Duration(milliseconds: 500));
    final menus = find.byTooltip('More options for Control test');
    expect(menus, findsWidgets, reason: 'the side panel shows the song playing, with its menu');
    await tester.tap(menus.last);
    await tester.pump();
    await _finishMotion(tester);
    await _chooseArtistFromMenu(tester, 'Go to artist');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(CollectionPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final desktop in [false, true]) {
    testWidgets(
      'a streamed song by two artists opens the second one from its menu (${desktop ? 'desktop' : 'phone'})',
      (tester) async {
        await _app(tester, desktop ? const Size(1400, 900) : const Size(400, 800), controller: _RemoteDuetPlayer());
        await tester.pump(const Duration(milliseconds: 500));
        if (!desktop) {
          ShellScope.of(tester.element(find.byType(MiniPlayer))).openNowPlaying();
          await tester.pump();
          await _finishMotion(tester);
          await tester.tap(find.byTooltip('More').last);
          await tester.pump();
          await _finishMotion(tester);
        }
        await tester.tap(find.byTooltip('More options for Remote duet').last);
        await tester.pump();
        await _finishMotion(tester);
        await _chooseArtistFromMenu(tester, 'Go to Vestia Zeta');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        expect(find.byType(RemoteCollectionPage), findsOneWidget);
        expect(find.text('Vestia Zeta'), findsWidgets);
        await tester.pump(const Duration(seconds: 2));
      },
    );
  }

  testWidgets('a downloaded YouTube song opens its artist\'s YouTube Music page, not the downloads of them', (
    tester,
  ) async {
    await _app(tester, const Size(1400, 900), controller: _DownloadedPlayer());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('More options for Downloaded test').last);
    await tester.pump();
    await _finishMotion(tester);
    await _chooseArtistFromMenu(tester, 'Go to artist');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(RemoteCollectionPage), findsOneWidget, reason: 'the artist\'s page on YouTube Music');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phone: Home, Search, Library, Downloads and Settings are the tabs', (tester) async {
    await _app(tester, const Size(400, 800));
    // Icon tabs, named by their tooltips; Home is the round button in the middle.
    for (final label in ['Home', 'Search', 'Library', 'Downloads', 'Settings']) {
      expect(find.byTooltip(label), findsWidgets, reason: 'tab $label');
    }
    // No page has a gear of its own: the tab is the only Settings.
    await tester.tap(find.byTooltip('Library').last);
    await _finishMotion(tester);
    expect(find.byTooltip('Settings'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings').last);
    await _finishMotion(tester);
    expect(find.text('Sound'), findsWidgets);
    expect(find.text('Look & feel'), findsWidgets);
  });

  testWidgets('lyrics and now playing keep shuffle and repeat at the same horizontal positions', (tester) async {
    SharedPreferences.setMockInitialValues({'library.v1': jsonEncode(<Object>[])});
    final player = _ControlPlayer();
    final dir = Directory.systemTemp.createTempSync('riflay-control-test');
    UserLyrics.dirOverride = dir;
    addTearDown(() {
      UserLyrics.dirOverride = null;
      dir.deleteSync(recursive: true);
    });
    await tester.runAsync(() => UserLyrics.save(player.track, '[00:00.00]Lyrics'));
    // This test compares controls, so finish local lyric I/O before rendering
    // and before Windows deletes the fixture directory in teardown.
    await tester.runAsync(() => LyricsService.forTrack(player.track));
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _panels(tester, const NowPlayingPage(), controller: player);
    await tester.pump();
    final before = [
      for (final element in find.byType(ModeButton).evaluate()) tester.getRect(find.byWidget(element.widget)),
    ];
    expect(before, hasLength(2));
    // Reusing the controller must not reset preferences under pending readers.
    await _panels(tester, const LyricsPage(fullScreen: true), controller: player, initialize: false);
    await tester.pump();
    final after = [
      for (final element in find.byType(ModeButton).evaluate()) tester.getRect(find.byWidget(element.widget)),
    ];
    expect(after, hasLength(2));
    for (var i = 0; i < 2; i++) {
      expect(after[i].left, before[i].left);
      expect(after[i].width, before[i].width);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('back pops Settings pages, returns Home, and requires two presses to exit', (tester) async {
    await _app(tester, const Size(400, 800));
    var exits = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byTooltip('Settings').last);
    await _finishMotion(tester);
    await tester.tap(find.text('Look & feel'));
    await tester.pump();
    await _finishMotion(tester);
    await tester.binding.handlePopRoute();
    await _finishMotion(tester);
    expect(find.text('Sound'), findsWidgets);
    expect(exits, 0);
    await tester.binding.handlePopRoute();
    await _finishMotion(tester);
    expect(exits, 0);
    // The shell reads the real clock: a back within 500 ms of a pop is taken for the same swipe.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.binding.handlePopRoute();
    await tester.pump();
    // The toast opens in the island once the Scaffold has started showing it.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exits, 0);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(exits, 1);
    await tester.pump(const Duration(seconds: 6)); // The toast's timer, and Discord's connect timeout.
  });

  for (final style in TabBarStyle.values) {
    testWidgets('phone: the ${style.label} tab bar fits the screen and survives large text', (tester) async {
      LayoutPrefs.instance.tabBar = style;
      addTearDown(() => LayoutPrefs.instance.tabBar = TabBarStyle.material);
      await _app(tester, const Size(360, 640));
      final label = tester.getRect(find.byTooltip('Settings').last);
      if (style.docked) {
        expect(label.right, lessThanOrEqualTo(360));
        expect(label.bottom, lessThanOrEqualTo(640));
      } else {
        expect(label.right, lessThanOrEqualTo(352), reason: 'inside the bar\'s 8 px margin');
        expect(label.bottom, lessThanOrEqualTo(632), reason: 'above the bottom margin');
      }
      final searchX = tester.getCenter(find.byTooltip('Search').last).dx;
      if (style == TabBarStyle.glass) {
        // A round button of its own, right of the tabs.
        expect(searchX, greaterThan(label.right));
      } else {
        expect(searchX, greaterThan(tester.getCenter(find.byTooltip('Library').last).dx));
        expect(searchX, lessThan(tester.getCenter(find.byTooltip('Downloads').last).dx));
      }
      expect(tester.takeException(), isNull);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('play state and other controller changes leave the side panel and the bar alone', (tester) async {
    final c = await _panels(
      tester,
      Row(
        children: [
          Expanded(child: NowPlayingSidePanel(onClose: () {})),
          const SizedBox(width: 600, child: DesktopPlayerBar(sidePanelOpen: true, onToggleSidePanel: null)),
        ],
      ),
    );
    final panel = NowPlayingSidePanel.builds, bar = DesktopPlayerBar.builds;
    expect(panel, greaterThan(0));
    for (var i = 0; i < 5; i++) {
      // A play / pause, a buffering step, a library batch: all notify the controller.
      // ignore: invalid_use_of_protected_member
      c.notifyListeners();
      await tester.pump();
    }
    expect(NowPlayingSidePanel.builds, panel);
    expect(DesktopPlayerBar.builds, bar);
  });

  testWidgets('the player\'s ⋯ sheet keeps every function that left the phone player\'s face', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext player;
      await _panels(
        tester,
        Builder(
          builder: (context) {
            player = context;
            return const SizedBox();
          },
        ),
      );
      await tester.pumpWidget(
        PlayerScope(
          controller: PlayerScope.read(player),
          child: MaterialApp(
            home: ShellScope(
              compact: true,
              width: 400,
              open: (_, {location}) {},
              openCollection: (_) {},
              openQueue: () {},
              openNowPlaying: () {},
              openLyrics: () {},
              openDownloads: () {},
              importFromYoutube: ({url}) {},
              addFiles: () {},
              addFolder: null,
              child: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        // The real sheet re-provides the shell's scope the same way.
                        builder: (_) =>
                            ShellScope.of(context)
                                .wrap(PlayerMoreSheet(player: context, track: Track.fromUri(Uri.file('/m/a.mp3')))),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      for (final label in [
        'Add to playlist',
        'Sleep timer',
        'Play on a device',
        'Listen together',
        'Equalizer',
        'Signal path',
        'Detail stats',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      // The header's ⋯ menu keeps the song actions the sheet does not list and
      // drops the ones it does: one action, one entry, no duplicates.
      await tester.tap(find.byTooltip('More options for a'));
      await tester.pumpAndSettle();
      for (final label in ['Add to playlist', 'Signal path', 'Detail stats']) {
        expect(find.text(label), findsOneWidget, reason: '$label belongs to the sheet alone');
      }
      expect(find.text('Play next'), findsOneWidget, reason: 'the menu still offers what the sheet does not');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

/// A song by two artists, each with a page in the library.
class _DuetPlayer extends PlayerController {
  final track = Track(
    id: 'duet-test',
    uri: Uri.parse('file:///duet-test.mp3'),
    title: 'Duet test',
    artist: 'Kobo Kanaeru, Vestia Zeta',
  );
  @override
  Track get currentTrack => track;
  @override
  Collection? artistNamed(String name) => const ['Kobo Kanaeru', 'Vestia Zeta'].contains(name)
      ? Collection(kind: CollectionKind.artist, title: name, subtitle: 'Artist', tracks: [track])
      : null;
}

/// A streamed song by two artists, with no artist page known yet.
class _RemoteDuetPlayer extends PlayerController {
  final track = Track.youtube(videoId: 'duet', title: 'Remote duet', artist: 'Kobo Kanaeru, Vestia Zeta');
  @override
  Track get currentTrack => track;
}

/// A song downloaded from YouTube Music: a file here, whose artist the library also lists (from downloads).
class _DownloadedPlayer extends PlayerController {
  final track = Track(
    id: 'downloaded-test',
    uri: Uri.file('/music/Kobo Kanaeru - Downloaded test.opus'),
    title: 'Downloaded test',
    artist: 'Kobo Kanaeru',
    sourceUrl: 'https://music.youtube.com/watch?v=dl',
    artistId: 'UCkobo',
  );
  @override
  Track get currentTrack => track;
  @override
  Collection? artistNamed(String name) =>
      Collection(kind: CollectionKind.artist, title: name, subtitle: '1 song', tracks: [track]);
}

class _ArtistPlayer extends _ControlPlayer {
  @override
  Collection? artistNamed(String name) =>
      Collection(kind: CollectionKind.artist, title: 'Artist', subtitle: 'Artist', tracks: [track]);
}
