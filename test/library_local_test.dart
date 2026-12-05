import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/language.dart';
import 'package:riflay/services/library_views.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/youtube_music_account.dart';
import 'package:riflay/ui/navigation.dart';
import 'package:riflay/ui/pages/collection_page.dart';
import 'package:riflay/ui/pages/library_page.dart';
import 'package:riflay/ui/pages/settings_page.dart';
import 'package:riflay/ui/shell/desktop_sidebar.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/theme.dart';
import 'package:riflay/ui/widgets/track_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track _file(String path, String title, {String artist = 'Someone', String? sourceUrl}) => Track(
  id: Uri.file(path).toString(),
  uri: Uri.file(path),
  title: title,
  artist: artist,
  tagged: true,
  sourceUrl: sourceUrl,
);

final _library = [
  _file('/music/Rock/b.flac', 'Second rock song'),
  _file('/music/Rock/a.flac', 'First rock song'),
  _file('/music/Rock/Live/c.flac', 'Live rock song'),
  _file('/music/Rocky/d.flac', 'Not in Rock'),
  _file('/other/Jazz/e.flac', 'Jazz song'),
  _file('/downloads/f.opus', 'Downloaded song', sourceUrl: 'https://music.youtube.com/watch?v=abc'),
  Track.youtube(videoId: 'zzz', title: 'Streamed song', artist: 'Someone'),
];

final _folders = ['/music/Rock', '/other/Jazz', '/empty/Folder'].map(p.normalize).toList();

/// The real library, with the music folders given here instead of read from FolderWatch's saved list.
class _Controller extends PlayerController {
  _Controller({YoutubeMusicLibrary? online}) : _account = _LibraryAccount(online);

  final _LibraryAccount _account;

  @override
  YoutubeMusicAccount get ytMusic => _account;

  @override
  List<Collection> get folders => LibraryViews(library, 0).foldersOf(_folders);
}

class _LibraryAccount extends YoutubeMusicAccount {
  _LibraryAccount(this.libraryNow);

  @override
  final YoutubeMusicLibrary? libraryNow;

  @override
  bool get isSignedIn => libraryNow != null;

  final songsByPlaylist = <String, List<Track>>{};
  final detailRequests = <String>[];
  final _shown = <String, RemotePlaylistDetails>{};

  @override
  RemotePlaylistDetails? cachedPlaylist(String id) => _shown[id];

  @override
  Future<RemotePlaylistDetails> playlistDetails(String playlistId) async {
    detailRequests.add(playlistId);
    return _shown[playlistId] = RemotePlaylistDetails(tracks: songsByPlaylist[playlistId] ?? [], owned: true);
  }
}

class _RadioController extends _Controller {
  final similar = Track.youtube(videoId: 'nearby', title: 'Related track', artist: 'Someone');

  @override
  Future<Collection?> startRadio(Track seed) async => Collection(
    kind: CollectionKind.radio,
    title: tr.radioFrom(seed.title),
    subtitle: seed.artist,
    tracks: [seed, similar],
  );
}

Future<_Controller> _controller(WidgetTester tester, {YoutubeMusicLibrary? online}) async {
  SharedPreferences.setMockInitialValues({
    'library.v1': jsonEncode([for (final t in _library) t.toJson()]),
  });
  final c = _Controller(online: online);
  await tester.runAsync(c.load);
  addTearDown(() => tester.runAsync(() async => c.dispose()));
  return c;
}

Widget _app(
  PlayerController c,
  Widget page, {
  void Function(Collection)? openCollection,
  void Function(Widget, {String? location})? open,
}) => MaterialApp(
  home: PlayerScope(
    controller: c,
    child: ShellScope(
      compact: false,
      width: 1200,
      open: open ?? (_, {location}) {},
      openCollection: openCollection ?? (_) {},
      openQueue: () {},
      openNowPlaying: () {},
      openLyrics: () {},
      openDownloads: () {},
      importFromYoutube: () {},
      addFiles: () {},
      addFolder: null,
      child: Scaffold(body: page),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => Directory.systemTemp.path,
  );
  // The library remembers the last type picked; every test starts on All.
  setUp(() => LayoutPrefs.instance.libraryChip = '');

  testWidgets('Library search finds songs inside local and online playlists', (tester) async {
    final player = await _controller(
      tester,
      online: const YoutubeMusicLibrary(
        liked: [],
        recent: [],
        playlists: [RemotePlaylist(id: 'PLtest', title: 'Online mix', count: 1)],
      ),
    );
    final local = Track.youtube(videoId: 'localHidden', title: 'Hidden local song', artist: 'Someone');
    final online = Track.youtube(videoId: 'onlineHidden', title: 'Hidden online song', artist: 'Someone');
    player.createPlaylist('Local mix', tracks: [local]);
    player._account.songsByPlaylist['PLtest'] = [local, online];
    await tester.pumpWidget(_app(player, const LibraryList(full: true)));
    await tester.enterText(find.byType(TextField), 'hidden');
    await tester.pump();
    expect(find.text('Hidden local song'), findsOneWidget);
    expect(find.text('Hidden online song'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Hidden local song'), findsOneWidget);
    expect(find.text('Hidden online song'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'online song');
    await tester.pumpAndSettle();
    expect(find.text('Hidden local song'), findsNothing);
    expect(find.text('Hidden online song'), findsOneWidget);
    expect(player._account.detailRequests, ['PLtest']);
  });

  testWidgets('Start radio opens a labeled temporary playlist from the song menu', (tester) async {
    final player = _RadioController();
    addTearDown(player.dispose);
    final seed = Track.youtube(videoId: 'seed', title: 'Radio seed', artist: 'Someone');
    final opened = <Collection>[];
    await tester.pumpWidget(
      _app(
        player,
        Center(child: TrackMenuButton(track: seed)),
        openCollection: opened.add,
      ),
    );
    await tester.tap(find.byType(TrackMenuButton));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(tr.startRadio));
    await tester.tap(find.text(tr.startRadio));
    await tester.pumpAndSettle();
    expect(opened.single.kind, CollectionKind.radio);
    expect(opened.single.tracks, [seed, player.similar]);

    await tester.pumpWidget(_app(player, CollectionPage(collection: opened.single)));
    await tester.pumpAndSettle();
    expect(find.text(tr.temporaryRadio), findsOneWidget);
    expect(find.text('Related track'), findsOneWidget);
  });

  testWidgets('expanded Library shows its playlists, artists and local music in sections, in order', (tester) async {
    final c = await _controller(
      tester,
      online: const YoutubeMusicLibrary(
        liked: [],
        recent: [],
        artists: [RemotePlaylist(id: 'UCtest', browseId: 'UCtest', title: 'Followed artist', count: 0)],
        playlists: [RemotePlaylist(id: 'PLtest', title: 'Online mix', count: 0)],
      ),
    );
    c.createPlaylist('Local mix');
    await tester.binding.setSurfaceSize(const Size(1500, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opened = <Widget>[];
    await tester.pumpWidget(_app(c, const LibraryList(full: true), open: (page, {location}) => opened.add(page)));
    await tester.pumpAndSettle();
    // One section per type: playlists (smart ones last), the artists' carousel, then the music on this device.
    final items = [
      'Online mix',
      'Local mix',
      tr.qualityLossless,
      'Followed artist',
      'Someone',
      'Rock',
      tr.musicFolders,
    ];
    final sorted = items.toList()
      ..sort((a, b) {
        final first = tester.getTopLeft(find.ancestor(of: find.text(a), matching: find.byType(InkWell)).first);
        final second = tester.getTopLeft(find.ancestor(of: find.text(b), matching: find.byType(InkWell)).first);
        return first.dy == second.dy ? first.dx.compareTo(second.dx) : first.dy.compareTo(second.dy);
      });
    expect(sorted, items);
    for (final artist in ['Followed artist', 'Someone']) {
      expect(find.ancestor(of: find.text(artist), matching: find.byType(Card)), findsNothing);
    }
    expect(find.ancestor(of: find.text('Online mix'), matching: find.byType(Card)), findsOneWidget);
    // A long name slides (a second copy follows it), so the first is the one to tap.
    await tester.ensureVisible(find.text(tr.musicFolders).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr.musicFolders).first);
    expect((opened.single as SettingsTopicPage).section, SettingsTopic.library);

    await tester.tap(find.byTooltip(tr.moreOptions));
    await tester.pumpAndSettle();
    expect(find.text(tr.importPlaylist), findsNothing);
    await tester.tap(find.text(tr.manageLibrary));
    await tester.pumpAndSettle();
    final settings = opened.last as SettingsTopicPage;
    expect(settings.section, SettingsTopic.library);
    await tester.pumpWidget(_app(c, settings));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, tr.importPlaylist), findsOneWidget);
    expect(find.widgetWithText(ListTile, tr.importPlaylistFile), findsOneWidget);
  });

  testWidgets('the sidebar title stays on one line and the actions fit when resized', (tester) async {
    final c = await _controller(tester);
    c.createPlaylist('First mix');
    c.createPlaylist('Second mix');
    final title = find.text('Your Library');
    final menu = find.byTooltip('More options');
    for (final width in [360.0, 200.0, 260.0, 360.0]) {
      await tester.pumpWidget(
        _app(
          c,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const ShellPanel(child: LibraryList(dense: true)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(title).maxLines, 1);
      final titleRect = tester.getRect(title);
      final menuRect = tester.getRect(menu);
      expect(menuRect.right, lessThanOrEqualTo(width));
      expect(titleRect.center.dy, closeTo(menuRect.center.dy, 1));
      final panel = find.byType(ShellPanel);
      final material = find.descendant(of: panel, matching: find.byType(Material)).first;
      expect(tester.widget<Material>(material).color, AppColors.of(tester.element(panel)).panel);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Library sorts playlists by name and moves the pinned playlist above them', (tester) async {
    SharedPreferences.setMockInitialValues({
      'library.v1': '[]',
      'discord.enabled': false,
      'playlists.v1': jsonEncode([
        for (final name in ['Zulu', 'Alpha', 'Beta'])
          UserPlaylist(id: name, name: name, tracks: const [], createdAt: 0).toJson(),
      ]),
    });
    final c = PlayerController();
    addTearDown(c.dispose);
    await tester.runAsync(() async {
      await LayoutPrefs.instance.reset();
      await c.load();
    });
    await tester.pumpWidget(_app(c, const LibraryList()));
    // The phone opens on the grid; the order reads down the list.
    await tester.tap(find.byTooltip('List view'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sort playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name A–Z'));
    await tester.pumpAndSettle();
    double row(String name) => tester.getCenter(find.text(name)).dy;
    expect(row('Alpha'), lessThan(row('Zulu')));
    await tester.tap(find.byTooltip('Playlist options').at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin playlist'));
    await tester.pumpAndSettle();
    expect(row('Zulu'), lessThan(row('Alpha')));
    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit playlists'));
    await tester.pumpAndSettle();
    final handles = find.byIcon(Icons.drag_handle_rounded);
    expect(handles, findsNWidgets(3));
    final gesture = await tester.startGesture(tester.getCenter(handles.at(2)), kind: PointerDeviceKind.mouse);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    for (var step = 0; step < 5; step++) {
      await gesture.moveBy(const Offset(0, -14));
      await tester.pump(const Duration(milliseconds: 45));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Beta'), findsWidgets, reason: 'the drag proxy still has the row layout');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(row('Zulu'), lessThan(row('Beta')));
    expect(row('Beta'), lessThan(row('Alpha')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(handles, findsNothing);
    expect(row('Beta'), lessThan(row('Alpha')));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(LayoutPrefs.instance.reset);
  });
  group('LibraryViews.foldersOf', () {
    test('each folder holds the files under it, by path; a streamed song is in none', () {
      final folders = LibraryViews(_library, 0).foldersOf(_folders);
      expect(folders.map((f) => f.title), ['Rock', 'Jazz', 'Folder']);
      expect(folders.map((f) => f.kind).toSet(), {CollectionKind.folder});
      expect(folders.map((f) => f.id), _folders);
      // '/music/Rocky' only starts like '/music/Rock'; the subfolder's song sorts where its path does.
      expect(folders[0].tracks.map((t) => t.title), ['Live rock song', 'First rock song', 'Second rock song']);
      expect(folders[1].tracks.map((t) => t.title), ['Jazz song']);
      expect(folders[2].tracks, isEmpty);
    });

    test('a download saved inside a music folder is in it', () {
      final folders = LibraryViews(_library, 0).foldersOf([p.normalize('/downloads')]);
      expect(folders.single.tracks.map((t) => t.title), ['Downloaded song']);
    });

    test('is worked out once per list of folders', () {
      final views = LibraryViews(_library, 0);
      expect(views.foldersOf(_folders), same(views.foldersOf([..._folders])));
      expect(views.foldersOf(const ['/music/Rock']), hasLength(1));
    });

    test('two folders of the same name are two places in the history', () {
      final folders = LibraryViews(_library, 0).foldersOf(const ['/a/Music', '/b/Music']);
      expect(Locations.collection(folders[0]), isNot(Locations.collection(folders[1])));
    });
  });

  testWidgets('Library switches between its types and remembers the last one', (tester) async {
    final c = await _controller(tester);
    Future<void> show(Widget library) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(c, library));
      await tester.pumpAndSettle();
    }

    bool selected(String label) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;
    Future<void> pick(String label) async {
      await tester.tap(find.widgetWithText(FilterChip, label));
      await tester.pumpAndSettle();
    }

    await show(const LibraryList());
    expect(selected(tr.all), isTrue);
    expect(find.text(tr.allSongs), findsOneWidget, reason: 'All opens on its shortcut tiles');

    await pick(tr.artists);
    expect(selected(tr.artists), isTrue);
    expect(find.text(tr.yourArtists), findsOneWidget);
    expect(find.text('Someone'), findsOneWidget);
    expect(find.text(tr.allSongs), findsNothing);
    expect(LayoutPrefs.instance.libraryChip, 'artists');

    await pick(tr.albums);
    expect(find.text(tr.yourAlbums), findsOneWidget);
    expect(find.text('Someone'), findsNothing);

    await pick(tr.local);
    expect(find.text(tr.onThisDevice), findsOneWidget);
    expect(find.text('Rock'), findsOneWidget);
    expect(find.byTooltip(tr.gridView), findsNothing, reason: 'Local is always a list');

    // A new library (the phone tab again, or the desktop page) opens where the person left it.
    await show(const LibraryList());
    expect(selected(tr.local), isTrue);
    await show(const LibraryList(full: true));
    expect(selected(tr.local), isTrue);
    expect(find.text(tr.onThisDevice), findsOneWidget);

    await pick(tr.all);
    expect(find.text(tr.onThisDevice), findsNothing);
    expect(find.text(tr.allSongs), findsOneWidget);
    expect(LayoutPrefs.instance.libraryChip, '');
  });

  testWidgets('a swipe sideways moves to the next or previous Library type', (tester) async {
    final c = await _controller(tester);
    await tester.pumpWidget(_app(c, const LibraryList()));
    await tester.pumpAndSettle();
    bool selected(String label) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;
    Future<void> swipe(double dx) async {
      await tester.fling(find.byType(CustomScrollView).first, Offset(dx, 0), 1200);
      await tester.pumpAndSettle();
    }

    expect(selected(tr.all), isTrue);
    await swipe(-300);
    expect(selected(tr.playlists), isTrue);
    await swipe(-300);
    expect(selected(tr.artists), isTrue);
    await swipe(300);
    expect(selected(tr.playlists), isTrue);
    await swipe(300);
    await swipe(300);
    expect(selected(tr.all), isTrue, reason: 'nothing before All');
  });

  testWidgets('a Library swipe drags the list with the finger, springs back when short, slides to the next type when long', (
    tester,
  ) async {
    final c = await _controller(tester);
    await tester.pumpWidget(_app(c, const LibraryList()));
    await tester.pumpAndSettle();
    bool selected(String label) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;
    final list = find.byType(CustomScrollView).first;
    double shift() => tester
        .widget<FractionalTranslation>(find.ancestor(of: list, matching: find.byType(FractionalTranslation)).first)
        .translation
        .dx;
    // Moves slowly, then rests before letting go, so it is a drag and not a fling.
    Future<void> slowDrag(double dx) async {
      final g = await tester.startGesture(tester.getCenter(list));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(Offset(dx / 10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
    }

    final width = tester.getSize(list).width;
    final g = await tester.startGesture(tester.getCenter(list));
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(shift(), lessThan(0), reason: 'the list follows the finger');
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shift(), inExclusiveRange(-.2, 0), reason: 'settling back, not jumping');
    await tester.pumpAndSettle();
    expect(shift(), 0);
    expect(selected(tr.all), isTrue, reason: 'a short drag keeps the type');

    await slowDrag(-width * .6);
    await tester.pump(const Duration(milliseconds: 100));
    expect(shift(), isNot(0), reason: 'the next type slides in instead of swapping at once');
    await tester.pumpAndSettle();
    expect(shift(), 0);
    expect(selected(tr.playlists), isTrue, reason: 'a long drag moves on');

    await slowDrag(width * .6);
    await tester.pumpAndSettle();
    expect(selected(tr.all), isTrue);
    await slowDrag(width * .6);
    await tester.pumpAndSettle();
    expect(selected(tr.all), isTrue, reason: 'nothing before All: it only gives a little');
  });

  testWidgets('with motion off a Library swipe switches types without sliding', (tester) async {
    LayoutPrefs.instance.motion = Motion.off;
    addTearDown(() => LayoutPrefs.instance.motion = Motion.full);
    final c = await _controller(tester);
    await tester.pumpWidget(_app(c, const LibraryList()));
    await tester.pumpAndSettle();
    final list = find.byType(CustomScrollView).first;
    final g = await tester.startGesture(tester.getCenter(list));
    await g.moveBy(const Offset(-100, 0));
    await tester.pump();
    final shift = tester
        .widget<FractionalTranslation>(find.ancestor(of: list, matching: find.byType(FractionalTranslation)).first)
        .translation
        .dx;
    expect(shift, 0);
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Library › Local browses the music folders, and a folder page shows its songs', (tester) async {
    final c = await _controller(tester);
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_app(c, const LibraryList()));
    await tester.pump();

    // Everything: no folder rows.
    expect(find.text('All Songs'), findsOneWidget);
    expect(find.text('Rock'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, 'Local'));
    await tester.pump();
    expect(find.text('Rock'), findsOneWidget);
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.textContaining('1 folder • 3 songs'), findsOneWidget, reason: 'Rock holds Live and three songs');
    expect(find.text('All Songs'), findsNothing);

    // Local is a file explorer: a folder opens in place, its songs listed.
    await tester.tap(find.text('Rock'));
    await tester.pump();
    expect(find.text('First rock song'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);

    // The folder's own page shows every song in it, the subfolder's too.
    final rock = c.folderAt(p.normalize('/music/Rock'))!;
    expect(rock.kind, CollectionKind.folder);
    await tester.pumpWidget(_app(c, CollectionPage(collection: rock)));
    await tester.pump();
    expect(find.text('First rock song'), findsOneWidget);
    expect(find.text('Live rock song'), findsOneWidget);
    expect(find.text('Jazz song'), findsNothing);
    // The covers' lookups (files that aren't there) finish on the fake clock.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Library › Local says what goes there while it is empty', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final c = PlayerController();
    await tester.runAsync(c.load);
    addTearDown(() => tester.runAsync(() async => c.dispose()));
    await tester.pumpWidget(_app(c, const LibraryList()));
    await tester.pump();

    await tester.tap(find.widgetWithText(FilterChip, 'Local'));
    await tester.pump();
    expect(find.text('Music folders you add and songs you download show up here.'), findsOneWidget);
  });
}
