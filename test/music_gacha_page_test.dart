import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/models/track.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/ui/pages/music_gacha_page.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends PlayerController {
  final played = <List<Track>>[];
  final queued = <List<Track>>[];

  @override
  Future<void> playList(List<Track> tracks, int index, {String? from, bool shuffled = false}) async =>
      played.add(tracks);

  @override
  Future<void> addToQueue(List<Track> tracks) async => queued.add(tracks);
}

final _library = [
  for (var i = 0; i < 12; i++)
    Track(
      id: 'g$i',
      uri: Uri.parse('file:///music/g$i.${i.isEven ? 'flac' : 'mp3'}'),
      title: 'Song $i',
      artist: 'Artist ${i % 4}',
      album: 'Album ${i % 3}',
      duration: Duration(seconds: 100 + i * 40),
      addedAt: i,
    ),
];

final _shot = GlobalKey();

/// Set RIFLAY_GACHA_SHOTS to a folder to keep frames of the animation as PNGs.
final _shots = Platform.environment['RIFLAY_GACHA_SHOTS'];

Future<void> _save(WidgetTester tester, String name) async {
  if (_shots == null) return;
  final render = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$_shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => Directory.systemTemp.path,
  );

  setUpAll(() async {
    if (_shots == null) return;
    // Real glyphs for the frames (the test font draws squares).
    await (FontLoader(
      'Space Grotesk',
    )..addFont(File('assets/fonts/SpaceGrotesk.ttf').readAsBytes().then(ByteData.sublistView))).load();
    // flutter_tester sits under the SDK's bin/cache/artifacts, next to the icon font.
    var dir = File(Platform.resolvedExecutable).parent;
    while (!Directory('${dir.path}/material_fonts').existsSync()) {
      dir = dir.parent;
    }
    await (FontLoader('MaterialIcons')
          ..addFont(File('${dir.path}/material_fonts/MaterialIcons-Regular.otf').readAsBytes().then(ByteData.sublistView)))
        .load();
  });

  Future<_Player> show(WidgetTester tester, List<Track> library, {Motion motion = Motion.full}) async {
    SharedPreferences.setMockInitialValues({'library.v1': jsonEncode([for (final t in library) t.toJson()])});
    await tester.runAsync(() => Language.instance.set(AppLanguage.indonesian));
    addTearDown(() => tester.runAsync(() => Language.instance.set(AppLanguage.english)));
    LayoutPrefs.instance.motion = motion;
    addTearDown(() => LayoutPrefs.instance.motion = Motion.full);
    final c = _Player();
    await tester.runAsync(c.load);
    tester.view.physicalSize = const Size(420, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PlayerScope(
        controller: c,
        child: MaterialApp(
          locale: const Locale('id'),
          theme: buildAppTheme(),
          home: ShellScope(
            compact: true,
            width: 420,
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
              body: RepaintBoundary(key: _shot, child: MusicGachaPage(random: Random(7))),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return c;
  }

  Future<void> finish(WidgetTester tester, _Player c) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(() async => c.dispose());
  }

  testWidgets('an empty library explains itself and cannot roll', (tester) async {
    final c = await show(tester, const []);
    expect(find.text(tr.gachaEmpty), findsOneWidget);
    final roll = tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, tr.gachaRoll));
    expect(roll.onPressed, isNull);
    await finish(tester, c);
  });

  testWidgets('rolling hops the pawn, shows the draw, plays it and remembers where it stopped', (tester) async {
    final c = await show(tester, _library);
    await _save(tester, '0-board');
    await tester.tap(find.widgetWithText(FilledButton, tr.gachaRoll));
    for (var frame = 1; frame <= 6; frame++) {
      await tester.pump(const Duration(milliseconds: 120));
      await _save(tester, '1-dice-$frame');
    }
    for (var frame = 1; frame <= 40; frame++) {
      await tester.pump(const Duration(milliseconds: 80));
      if (frame % 4 == 0) await _save(tester, '2-hop-${frame ~/ 4}');
    }
    await tester.pumpAndSettle();
    await _save(tester, '3-result');

    final prefs = await SharedPreferences.getInstance();
    final position = prefs.getInt(MusicGachaPage.positionKey);
    expect(position, isNotNull);
    expect(position, inInclusiveRange(2, 12)); // two dice from Start
    expect(find.textContaining(RegExp(r'^Kamu dapat \d+$')), findsOneWidget);

    final play = find.widgetWithText(FilledButton, tr.play);
    if (play.evaluate().isEmpty) {
      // Start or a bonus card: roll on.
      expect(find.text(tr.gachaRollAgain), findsOneWidget);
    } else {
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.tap(find.widgetWithText(OutlinedButton, tr.addToQueue));
      await tester.pump();
      // The draw starts playing by itself (with follow-ups after it); Play plays just the draw.
      expect(c.played, hasLength(2));
      expect(c.played.first.take(c.played.last.length), c.played.last);
      expect(c.queued.single, c.played.last);
      expect(find.text(tr.gachaAddedToQueue), findsOneWidget);
    }
    await finish(tester, c);
  });

  testWidgets('with motion reduced the result shows at once', (tester) async {
    final c = await show(tester, _library, motion: Motion.reduced);
    await tester.tap(find.widgetWithText(FilledButton, tr.gachaRoll));
    await tester.pump();
    expect(find.textContaining('Kamu dapat'), findsOneWidget);
    await finish(tester, c);
  });
}
