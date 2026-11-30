import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/main.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/player_presets.dart';
import 'package:riflay/services/sources/music_sources.dart';
import 'package:riflay/ui/debug_switches.dart';
import 'package:riflay/ui/pages/search_page.dart' show SearchBox;
import 'package:riflay/ui/pages/search/soundcloud_results.dart' show SearchSource;
import 'package:riflay/ui/player/mini_player.dart';
import 'package:riflay/ui/shell/phone_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends PlayerController {
  _Player({this.playing = true});

  final bool playing;
  final track = Track(
    id: 'glass-test',
    uri: Uri.parse('file:///glass-test.mp3'),
    title: 'Glass test',
    artist: 'Artist',
  );

  @override
  Track? get currentTrack => playing ? track : null;
  @override
  bool get hasNext => true;
}

/// The bar as the shell hosts it: under a long list whose scrolling reaches it through the link.
class _Harness extends StatefulWidget {
  const _Harness({required this.link, required this.onOpen, this.tab = PhoneTab.home});

  final GlassBarLink link;
  final VoidCallback onOpen;
  final PhoneTab tab;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late PhoneTab tab = widget.tab;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    body: NotificationListener<ScrollNotification>(
      onNotification: widget.link.onScroll,
      child: ListView.builder(
        key: const ValueKey('list'),
        itemCount: 200,
        itemBuilder: (context, i) => SizedBox(height: 48, child: Text('Row $i')),
      ),
    ),
    bottomNavigationBar: PhoneBottomBar(
      onOpenPlayer: widget.onOpen,
      tab: tab,
      onSelect: (t) => setState(() => tab = t),
      link: widget.link,
    ),
  );
}

void main() {
  final prefs = LayoutPrefs.instance;
  final collapsedButton = find.byKey(PhoneBottomBar.tabsButtonKey);
  final list = find.byKey(const ValueKey('list'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({'discord.enabled': false, 'library.v1': jsonEncode(<Object>[])});
    await prefs.reset();
    prefs.tabBar = TabBarStyle.glass;
  });
  tearDown(() async {
    DebugSwitches.noTabBarCollapse = false;
    await prefs.reset();
  });

  Future<({GlassBarLink link, List<int> opened})> show(
    WidgetTester tester,
    Size size, {
    bool playing = true,
    PhoneTab tab = PhoneTab.home,
  }) async {
    final c = _Player(playing: playing);
    await tester.runAsync(c.load);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final link = GlassBarLink();
    addTearDown(link.dispose);
    final opened = <int>[];
    await tester.pumpWidget(
      PlayerScope(
        controller: c,
        child: MaterialApp(
          home: _Harness(link: link, onOpen: () => opened.add(1), tab: tab),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return (link: link, opened: opened);
  }

  Rect rectOf(WidgetTester tester, Finder f) => tester.getRect(f);

  Finder selectedTab(String label) =>
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label && w.properties.selected == true);

  for (final size in const [Size(360, 640), Size(412, 915)]) {
    final w = size.width.toInt();

    for (final collapsed in [false, true]) {
      testWidgets('$w px: one Search tap focuses the input while expanding (collapsed: $collapsed)', (tester) async {
        final bar = await show(tester, size);
        if (collapsed) {
          await tester.drag(list, const Offset(0, -300));
          await tester.pumpAndSettle();
        }

        await tester.tap(find.byTooltip('Search'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(bar.link.search.focus.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        final editable = find.descendant(
          of: find.byKey(PhoneBottomBar.searchFieldKey),
          matching: find.byType(EditableText),
        );
        final inputState = tester.state<EditableTextState>(editable);
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
        addTearDown(tester.view.resetViewInsets);
        for (var frame = 0; frame < 30; frame++) {
          await tester.pump(const Duration(milliseconds: 20));
          expect(bar.link.search.focus.hasFocus, isTrue, reason: 'keyboard stays open throughout expansion');
          expect(tester.state<EditableTextState>(editable), same(inputState), reason: 'the input must stay mounted');
          expect(tester.testTextInput.isVisible, isTrue);
        }
        tester.testTextInput.enterText('led zeppelin');
        await tester.pump();
        expect(bar.link.search.controller.text, 'led zeppelin');
        expect(find.byTooltip('Clear'), findsOneWidget, reason: 'Clear sits beside the source menu');
        expect(tester.takeException(), isNull);

        await tester.pumpAndSettle();
        expect(collapsedButton, findsNothing);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(bar.link.search.focus.hasFocus, isFalse);
        expect(bar.link.search.controller.text, isEmpty);
        expect(selectedTab('Home'), findsOneWidget);
      });
    }

    testWidgets('$w px: scrolling down shrinks the bar to one row, up and the top bring it back', (tester) async {
      final bar = await show(tester, size);
      // At rest: the mini player on its own row over the tabs, Search beside them.
      expect(collapsedButton, findsNothing);
      expect(find.byTooltip('Next'), findsOneWidget);
      final mini = rectOf(tester, find.byType(GlassMiniPlayer));
      final search = rectOf(tester, find.byTooltip('Search'));
      final settings = rectOf(tester, find.byTooltip('Settings'));
      expect(mini.bottom, lessThanOrEqualTo(settings.top), reason: 'the mini player is above the tabs');
      expect(search.left, greaterThanOrEqualTo(settings.right), reason: 'Search is right of the tabs');
      expect(search.right, lessThanOrEqualTo(size.width - 12));
      expect(tester.takeException(), isNull);

      await tester.drag(list, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 170));
      expect(tester.takeException(), isNull, reason: 'halfway');
      await tester.pumpAndSettle();
      expect(bar.link.collapsed.value, isTrue);
      expect(collapsedButton, findsOneWidget);
      expect(find.byTooltip('Next'), findsNothing, reason: 'the compact mini player has play / pause only');
      expect(find.byTooltip('Play'), findsOneWidget);
      final row = rectOf(tester, find.byType(GlassMiniPlayer));
      final button = rectOf(tester, collapsedButton);
      final searchNow = rectOf(tester, find.byTooltip('Search'));
      expect(row.center.dy, moreOrLessEquals(searchNow.center.dy), reason: 'one row');
      expect(button.right, lessThanOrEqualTo(row.left));
      expect(row.right, lessThanOrEqualTo(searchNow.left));
      expect(tester.takeException(), isNull);

      await tester.drag(list, const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(bar.link.collapsed.value, isFalse, reason: 'scrolling up');
      expect(collapsedButton, findsNothing);
      expect(find.byTooltip('Next'), findsOneWidget);

      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(collapsedButton, findsOneWidget);
      tester.state<ScrollableState>(find.byType(Scrollable)).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(collapsedButton, findsNothing, reason: 'back at the top');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$w px: the round tab button brings the tabs back; the compact mini player opens the player', (
      tester,
    ) async {
      final bar = await show(tester, size);
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(GlassMiniPlayer));
      await tester.pump();
      expect(bar.opened, [1]);
      await tester.tap(collapsedButton);
      await tester.pumpAndSettle();
      expect(bar.link.collapsed.value, isFalse);
      expect(collapsedButton, findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('$w px: with nothing playing a scroll keeps the bar full (no two lone buttons)', (tester) async {
      await show(tester, size, playing: false);
      expect(find.byType(GlassMiniPlayer), findsNothing);
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(collapsedButton, findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$w px: on Search the field is in the bar, and typing puts it alone on the keyboard', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show(tester, size, tab: PhoneTab.search);
      await tester.pumpAndSettle();
      final field = find.byKey(PhoneBottomBar.searchFieldKey);
      expect(field, findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
      expect(collapsedButton, findsOneWidget, reason: 'Home is the round button while the field is unfocused');
      expect(find.byType(GlassMiniPlayer), findsOneWidget, reason: 'full width, on its own row');
      expect(find.byTooltip('Next'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(field);
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(collapsedButton, findsNothing);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(GlassMiniPlayer), findsNothing);
      expect(tester.getRect(field).bottom, lessThan(size.height * 0.6), reason: 'above the keyboard');
      await tester.enterText(field, 'led zeppelin');
      await tester.pump();
      expect(find.byTooltip('Clear'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(field, findsNothing, reason: 'back on the tab before Search');
      expect(find.byTooltip('Settings'), findsOneWidget);
    });
  }

  testWidgets('glass selection follows the finger before the next tab opens', (tester) async {
    await show(tester, const Size(412, 915));
    final home = tester.getCenter(find.byTooltip('Home'));
    final library = tester.getCenter(find.byTooltip('Library'));
    final settings = tester.getCenter(find.byTooltip('Settings'));
    final indicator = find.byKey(const ValueKey('glass-tab-drag-indicator'));
    final drag = await tester.startGesture(home);
    await drag.moveTo(library);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(selectedTab('Home'), findsOneWidget);
    final x = tester.getCenter(indicator).dx;
    expect(tester.getSize(indicator).height, greaterThan(40));
    expect(
      find.ancestor(
        of: indicator,
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter != null),
      ),
      findsWidgets,
    );
    await drag.moveTo(settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getCenter(indicator).dx, greaterThan(x));
    expect(selectedTab('Home'), findsOneWidget);

    await drag.up();
    await tester.pumpAndSettle();
    expect(selectedTab('Settings'), findsOneWidget);
    expect(indicator, findsNothing);
  });
  for (final (tab, label) in const [(PhoneTab.home, 'Home'), (PhoneTab.library, 'Library')]) {
    testWidgets("the open tab's icon and small name sit inside its pill: $label", (tester) async {
      await show(tester, const Size(360, 640), tab: tab);
      final icon = tester.getRect(find.descendant(of: find.byTooltip(label), matching: find.byType(Icon)).first);
      final pills = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is ShapeDecoration &&
            (w.decoration as ShapeDecoration).shape is RoundedRectangleBorder,
      );
      final pill = tester
          .widgetList(pills)
          .map((w) => tester.getRect(find.byWidget(w)))
          .firstWhere((r) => r.contains(icon.center));
      expect(pill.contains(icon.topLeft) && pill.contains(icon.bottomRight), isTrue);
      final name = tester.getRect(find.descendant(of: find.byTooltip(label), matching: find.text(label)));
      expect(
        pill.deflate(4).contains(name.topLeft) && pill.deflate(4).contains(name.bottomRight),
        isTrue,
        reason: 'name in the pill, clear of its edge',
      );
    });
  }

  testWidgets('hidden navigation labels keep the tab targets and tooltips', (tester) async {
    await tester.runAsync(() => prefs.setHidePhoneNavLabels(true));
    final bar = await show(tester, const Size(412, 915));
    expect(find.text('Home'), findsNothing);
    expect(find.byTooltip('Home'), findsOneWidget);
    expect(bar.link.collapsed.value, isFalse);
  });
  testWidgets('Keep navigation expanded leaves all glass tabs visible while scrolling', (tester) async {
    await tester.runAsync(() => prefs.setKeepPhoneNavOpen(true));
    final bar = await show(tester, const Size(412, 915));
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(bar.link.collapsed.value, isFalse);
    expect(collapsedButton, findsNothing);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('on Search the round button is Home, whichever tab came before; Close returns to that tab', (
    tester,
  ) async {
    await show(tester, const Size(412, 915), tab: PhoneTab.library);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final round = tester.widget<Tooltip>(find.descendant(of: collapsedButton, matching: find.byType(Tooltip)));
    expect(round.message, 'Home');
    await tester.tap(find.byKey(PhoneBottomBar.searchFieldKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(PhoneBottomBar.searchFieldKey), findsNothing);
    expect(selectedTab('Library'), findsOneWidget, reason: 'back on Library');

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(collapsedButton);
    await tester.pumpAndSettle();
    expect(find.byKey(PhoneBottomBar.searchFieldKey), findsNothing);
    expect(selectedTab('Home'), findsOneWidget, reason: 'the round button went Home');
  });

  testWidgets('without full motion the bar switches at once', (tester) async {
    prefs.motion = Motion.reduced;
    await show(tester, const Size(412, 915));
    await tester.drag(list, const Offset(0, -300));
    await tester.pump();
    await tester.pump();
    expect(collapsedButton, findsOneWidget);
    expect(find.byTooltip('Next'), findsNothing);
  });

  testWidgets('RIFLAY_NO_TAB_BAR_COLLAPSE keeps the bar full', (tester) async {
    DebugSwitches.noTabBarCollapse = true;
    await show(tester, const Size(412, 915));
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(collapsedButton, findsNothing);
  });

  testWidgets('glass search puts Clear before the source menu and keeps the query when switching', (tester) async {
    SearchSource.reset();
    MusicSources.instance.reset();
    addTearDown(SearchSource.reset);
    addTearDown(MusicSources.instance.reset);
    await tester.runAsync(() => MusicSources.instance.setMonochrome(true));
    final (:link, opened: _) = await show(tester, const Size(320, 720), playing: false, tab: PhoneTab.search);
    final field = find.byKey(PhoneBottomBar.searchFieldKey);
    final source = find.byKey(const ValueKey('search-source-menu'));
    await tester.enterText(field, 'aa');
    await tester.pumpAndSettle();
    final clear = find.byTooltip('Clear');
    expect(tester.getCenter(field).dx, lessThan(tester.getCenter(clear).dx));
    expect(tester.getCenter(clear).dx, lessThan(tester.getCenter(source).dx));
    await tester.tap(source);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-source-monochrome')));
    await tester.pumpAndSettle();
    expect(SearchSource.current.value, SearchSource.monochrome);
    expect(link.search.controller.text, 'aa');
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(link.search.controller.text, isEmpty);
    expect(source, findsOneWidget);
  });

  testWidgets('the app: the search page leaves its box to the Liquid glass bar', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = PlayerController();
    await tester.runAsync(c.load);
    final orig = FlutterError.onError;
    FlutterError.onError = (d) {
      final s = d.toString();
      if (!s.contains('google_fonts') && !s.contains('GoogleFonts') && !s.contains('MissingPlugin')) orig?.call(d);
    };
    addTearDown(() => FlutterError.onError = orig);
    await tester.pumpWidget(RiflayApp(controller: c));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Search'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(PhoneBottomBar.searchFieldKey), findsOneWidget);
    expect(find.byType(SearchBox), findsNothing);
    final field = tester.widget<TextField>(find.byKey(PhoneBottomBar.searchFieldKey));
    expect(field.focusNode!.hasFocus, isTrue, reason: 'focus survives the shell switching pages');

    await tester.runAsync(() => prefs.setTabBar(TabBarStyle.floating));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(PhoneBottomBar.searchFieldKey), findsNothing);
    expect(find.byType(SearchBox), findsOneWidget, reason: 'other tab bars leave the box on the page');
  });

  test('Kawaii and Liquid Kawaii switch between distinct tab bars and preset names', () async {
    prefs.tabBar = TabBarStyle.glass;
    await PlayerPreset.kawaii.apply(prefs);
    expect(prefs.tabBar, TabBarStyle.capsule);
    expect(playerPresetName(), 'Kawaii');
    await PlayerPreset.liquidKawaii.apply(prefs);
    expect(prefs.tabBar, TabBarStyle.glass);
    expect(playerPresetName(), 'Liquid Kawaii');
    expect(PlayerPreset.kawaii.changesTo(prefs), 2, reason: 'switching back changes the bar and glass player surfaces');
    expect(PlayerPreset.kawaii.matches(prefs), isFalse);
    await PlayerPreset.kawaii.apply(prefs);
    expect(prefs.tabBar, TabBarStyle.capsule);
    expect(playerPresetName(), 'Kawaii');
    expect(PlayerPreset.liquidKawaii.changesTo(prefs), 2);
  });

  test('Stacked uses Capsule, Liquid Stacked adds glass navigation and player surfaces', () async {
    await PlayerPreset.liquidKawaii.apply(prefs);
    await PlayerPreset.stacked.apply(prefs);
    expect(prefs.tabBar, TabBarStyle.capsule);
    expect(playerPresetName(), 'Stacked');
    // The tab bar, glass controls, and glass previous and next.
    expect(PlayerPreset.liquidStacked.changesTo(prefs), 3);
    await PlayerPreset.liquidStacked.apply(prefs);
    expect(prefs.tabBar, TabBarStyle.glass);
    expect(playerPresetName(), 'Liquid Stacked');
    // Stacked leaves the glass part switches as they are.
    expect(PlayerPreset.stacked.changesTo(prefs), 2);
    expect(prefs.glassTransport, isTrue);
    expect(prefs.playerGlassControls, isTrue);
    expect(prefs.transport, PlayerTransport.pill);
    expect(prefs.titleActions, TitleActions.boxed);
    await PlayerPreset.stacked.apply(prefs);
    expect(playerPresetName(), 'Stacked');
    expect(prefs.playerGlassControls, isFalse);
  });

  for (final style in TabBarStyle.values.where((s) => s != TabBarStyle.glass)) {
    testWidgets('${style.name}: drag indicator follows the finger and commits on release', (tester) async {
      prefs.tabBar = style;
      await show(tester, const Size(412, 915), playing: false);
      final home = tester.getCenter(find.byTooltip('Home'));
      final library = tester.getCenter(find.byTooltip('Library'));
      final settings = tester.getCenter(find.byTooltip('Settings'));
      final indicator = find.byKey(const ValueKey('tab-drag-indicator'));
      final drag = await tester.startGesture(home);
      await drag.moveTo(library);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(selectedTab('Home'), findsOneWidget, reason: 'page stays stable while scrubbing');
      expect(indicator, findsOneWidget);
      final x = tester.getCenter(indicator).dx;

      await drag.moveTo(settings);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getCenter(indicator).dx, greaterThan(x));
      expect(selectedTab('Home'), findsOneWidget);

      await drag.up();
      await tester.pumpAndSettle();
      expect(selectedTab('Settings'), findsOneWidget);
      expect(indicator, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final style in [TabBarStyle.glass, TabBarStyle.capsule]) {
    testWidgets('${style.name}: a tab is picked by a tap, or by sliding a finger along the bar', (tester) async {
      prefs.tabBar = style;
      await show(tester, const Size(412, 915), playing: false);
      final home = find.byTooltip('Home');
      expect(selectedTab('Home'), findsOneWidget);
      // Slide from Home towards the far end: the tab under the finger is picked as it goes.
      final start = tester.getCenter(home);
      final gesture = await tester.startGesture(start);
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(22, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selectedTab('Home'), findsNothing, reason: 'the slide moved off Home');
      // And a plain tap still works.
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      expect(selectedTab('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('RIFLAY_NO_TAB_SWIPE leaves only the taps', (tester) async {
    DebugSwitches.noTabSwipe = true;
    addTearDown(() => DebugSwitches.noTabSwipe = false);
    prefs.tabBar = TabBarStyle.capsule;
    await show(tester, const Size(412, 915), playing: false);
    await tester.dragFrom(tester.getCenter(find.byTooltip('Home')), const Offset(260, 0));
    await tester.pumpAndSettle();
    expect(selectedTab('Home'), findsOneWidget);
  });

  test("the open tab's pill shows, softly, on black and clear glass whatever the theme's background", () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    const glass = Color(0xFF1A1A1A);
    for (final bg in const [Color(0xFF000000), Color(0xFF101F4A), Color(0xFF5A0F12), Color(0xFFFF8048)]) {
      final bubble = Color.alphaBlend(selectionBubble(bg, glassIsLight: false), glass);
      expect(contrast(bubble, glass), greaterThan(1.4), reason: '$bg on black glass');
    }
    const clear = Color(0xFFF2F2F2);
    for (final bg in const [Color(0xFFFFFFFF), Color(0xFFFFE08A), Color(0xFFFF8048)]) {
      final bubble = Color.alphaBlend(selectionBubble(bg, glassIsLight: true), clear);
      expect(contrast(bubble, clear), greaterThan(1.15), reason: '$bg on light glass');
    }
  });
}
