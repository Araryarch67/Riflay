// Windows jank probe: the moves people feel as slow (Library tabs, the expanded player, full screen, the
// full-screen video) timed in a profile build with throwaway app data. Run:
//   flutter build windows --profile --no-pub -t tool/jank_probe_app.dart --dart-define=RIFLAY_NO_UPDATE_CHECK=true
//   $env:APPDATA=...; $env:LOCALAPPDATA=...; build\windows\x64\runner\Profile\riflay.exe
// Prints one "JANK <step> ..." line per step: frames, frames over 16.7 ms, the worst build and raster, the longest
// the UI isolate was blocked, and for video steps the frames mpv dropped or showed late.
// ignore_for_file: invalid_use_of_visible_for_testing_member, depend_on_referenced_packages
import 'dart:async';
import 'dart:io';
import 'dart:ui' show FramePhase;

import 'package:flutter/rendering.dart' show debugProfileLayoutsEnabled;
import 'package:flutter/scheduler.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';
import 'package:riflay/main.dart' as app;
import 'package:riflay/models/track.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/services/library_store.dart';
import 'package:riflay/services/player_controller.dart';
import 'package:riflay/services/splash_window.dart';
import 'package:riflay/services/video_mode.dart';
import 'package:riflay/ui/navigation.dart' show Locations;
import 'package:riflay/ui/pages/library_page.dart';
import 'package:riflay/ui/pages/local_file_explorer.dart';
import 'package:riflay/ui/player/full_screen_player.dart';
import 'package:riflay/ui/player/video_full_view.dart';
import 'package:riflay/ui/shell_scope.dart';
import 'package:riflay/ui/widgets/page_scaffold.dart';

Element? _page() {
  Element? found;
  void visit(Element element) {
    if (element.widget is PageScaffold && element.getInheritedWidgetOfExactType<ShellScope>() != null) found = element;
    if (found == null) element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}

final _timings = <FrameTiming>[];
var _stall = 0;
final _clock = Stopwatch()..start();

/// The longest the event loop was late: a 4 ms timer that fires late by that much was blocked.
void _watchdog() {
  var last = _clock.elapsedMicroseconds;
  Timer.periodic(const Duration(milliseconds: 4), (_) {
    final now = _clock.elapsedMicroseconds;
    final late = (now - last) ~/ 1000 - 4;
    if (late > _stall) _stall = late;
    last = now;
  });
}

Future<void> _step(String name, FutureOr<void> Function() action, {int settleMs = 2500}) async {
  await Future<void>.delayed(const Duration(milliseconds: 400));
  _timings.clear();
  _stall = 0;
  final drops0 = await _drops();
  final sw = Stopwatch()..start();
  await action();
  final actionMs = sw.elapsedMilliseconds;
  await Future<void>.delayed(Duration(milliseconds: settleMs));
  final drops1 = await _drops();
  final t = List.of(_timings);
  double ms(Duration d) => d.inMicroseconds / 1000;
  final builds = [for (final f in t) ms(f.buildDuration)]..sort();
  final rasters = [for (final f in t) ms(f.rasterDuration)]..sort();
  final janky = t.where((f) => ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7).length;
  double p(List<double> l, double q) => l.isEmpty ? 0 : l[((l.length - 1) * q).round()];
  String f1(double v) => v.toStringAsFixed(1);
  stdout.writeln(
    'JANK $name action=${actionMs}ms frames=${t.length} janky=$janky '
    'build p50=${f1(p(builds, .5))} p90=${f1(p(builds, .9))} max=${f1(p(builds, 1))} '
    'raster p50=${f1(p(rasters, .5))} p90=${f1(p(rasters, .9))} max=${f1(p(rasters, 1))} '
    'stall=${_stall}ms mpvDropped=${drops1.$1 - drops0.$1} mpvDelayed=${drops1.$2 - drops0.$2}',
  );
  if (Platform.environment['RIFLAY_PROBE_FRAMES'] == '1') {
    final start = t.isEmpty ? 0 : t.first.timestampInMicroseconds(FramePhase.buildStart);
    for (final f in t) {
      stdout.writeln(
        '  frame +${(f.timestampInMicroseconds(FramePhase.buildStart) - start) ~/ 1000}ms '
        'build=${f1(ms(f.buildDuration))} raster=${f1(ms(f.rasterDuration))} total=${f1(ms(f.totalSpan))}',
      );
    }
  }
}

/// mpv's dropped and late video frames so far (the picture's own smoothness, which Flutter's frame timings miss).
Future<(int, int)> _drops() async {
  Future<int> read(String name) async =>
      int.tryParse(await VideoMode.instance.debugProperty(name).catchError((Object _) => null) ?? '') ?? 0;
  return (await read('frame-drop-count'), await read('vo-delayed-frame-count'));
}

Future<void> main() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    final folder = Directory(Platform.environment['APPDATA']!);
    PathProviderPlatform.instance = _IsolatedPaths(folder.path);
    SharedPreferences.setMockInitialValues({
      'discord.enabled': false,
      'videoMode.on': true,
      'deviceSetup.v1': true,
      'sources.smartMerge.v1': false,
      'autoplay.v1': false,
    });
    await LibraryStore.save(await SharedPreferences.getInstance(), _fakeTracks(3000));
    await app.main([]);
    final watch = Stopwatch()..start();
    while (_page() == null && watch.elapsed.inSeconds < 90) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (_page() == null) throw StateError('App did not become ready');
    while (SplashWindow.active.value && watch.elapsed.inSeconds < 90) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await windowManager.show();
    await windowManager.focus();
    WidgetsBinding.instance.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    _watchdog();
    await Future<void>.delayed(const Duration(seconds: 3));
    final c = PlayerScope.read(_page()!);
    final tree = Stopwatch()..start();
    LocalExplorerTree.build(c.library, const []);
    final treeMs = tree.elapsedMilliseconds;
    int pathsUs() {
      final sw = Stopwatch()..start();
      c.library.where((t) => t.path != null).length;
      return sw.elapsedMicroseconds;
    }

    stdout.writeln(
      'LIBRARY ${c.library.length} tracks, local tree built in ${treeMs}ms, every path ${pathsUs()}us then ${pathsUs()}us',
    );
    final dirs = Stopwatch()..start();
    for (final t in c.library) {
      p.normalize(p.dirname(t.path!));
    }
    final sorted = Stopwatch()..start();
    List.of(c.library).sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    stdout.writeln('TREE PARTS dirs=${dirs.elapsedMicroseconds - sorted.elapsedMicroseconds}us sort=${sorted.elapsedMicroseconds}us');
    ShellScope shell() => ShellScope.of(_page()!);

    // Library: open it, then each type (what a chip tap does: the chip saved, the open Library follows).
    await _step('library-open', () => shell().open(const LibraryPage(), location: Locations.library));
    for (final f in [...LibraryFilter.values, null]) {
      // RIFLAY_PROBE_WIDGETS=1: each widget's build on the timeline (for a VM-service trace of one step).
      debugProfileBuildsEnabled = Platform.environment['RIFLAY_PROBE_WIDGETS'] == '1' && f == LibraryFilter.local;
      await _step('library-tab-${f?.name ?? 'all'}', () => LayoutPrefs.instance.setLibraryChip(f?.name ?? ''));
      debugProfileBuildsEnabled = false;
    }

    // A music video playing (the cached Kyapi of the Windows GPU scenario).
    await c.setAutoplay(false);
    final songs = await c.searchYoutube('Houshou Marine Kyapi');
    final song = songs.first;
    final file = File('${Directory.current.path}/build/kyapi-benchmark/kyapi.mp4');
    if (!file.existsSync()) throw StateError('Run tool/windows_gpu_app.dart once to cache the video');
    final local = Track(
      id: file.uri.toString(),
      uri: file.uri,
      title: song.title,
      artist: song.artist,
      artworkUrl: song.artworkUrl,
      duration: song.duration,
      sourceUrl: 'https://music.youtube.com/watch?v=${song.videoId}',
      tagged: true,
    );
    await c.playList([local], 0);
    VideoMode.instance.follow(c);
    VideoMode.instance.setOn(true);
    watch.reset();
    while ((VideoMode.instance.videoState?.position ?? Duration.zero) == Duration.zero && watch.elapsed.inSeconds < 60) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    stdout.writeln('VIDEO ${VideoMode.instance.videoState}');
    await Future<void>.delayed(const Duration(seconds: 2));

    await _step('video-steady-normal', () {}, settleMs: 4000);
    await _step('library-tab-playlists+video', () => LayoutPrefs.instance.setLibraryChip('playlists'));
    await _step('expanded-open', () => showExpandedPlayer(true));
    await _step('video-steady-expanded', () {}, settleMs: 4000);
    debugProfileLayoutsEnabled = Platform.environment['RIFLAY_PROBE_WIDGETS'] == '1';
    debugProfileBuildsEnabled = debugProfileLayoutsEnabled;
    await _step('expanded-fullscreen', () => setFullScreenPlayer(true), settleMs: 3500);
    debugProfileLayoutsEnabled = debugProfileBuildsEnabled = false;
    await _step('expanded-fullscreen-leave', () => setFullScreenPlayer(false), settleMs: 3500);
    await _step('expanded-close', () => showExpandedPlayer(false));
    await _step('video-full-view-open', () {
      openVideoFullView(_page()!);
    }, settleMs: 3500);
    await _step('video-steady-full-view', () {}, settleMs: 4000);
    await _step('video-full-view-close', () => Navigator.of(_page()!, rootNavigator: true).maybePop(), settleMs: 3500);
    stdout.writeln('JANK done');
    exit(0);
  } catch (error, stack) {
    stderr.writeln('PROBE FAILED: $error\n$stack');
    exit(1);
  }
}

List<Track> _fakeTracks(int n) => [
  for (var i = 0; i < n; i++)
    Track(
      id: Uri.file('C:/nonexistent/album${i ~/ 10}/${i % 10 + 1} Perf $i.flac').toString(),
      uri: Uri.file('C:/nonexistent/album${i ~/ 10}/${i % 10 + 1} Perf $i.flac'),
      title: 'Perf Song $i',
      artist: 'Artist ${(i ~/ 10) % 300}',
      album: 'Album ${i ~/ 10}',
      duration: Duration(seconds: 150 + i % 120),
      trackNumber: i % 10 + 1,
      addedAt: i,
      tagged: true,
    ),
];

class _IsolatedPaths extends PathProviderWindows {
  _IsolatedPaths(this.path);
  final String path;
  @override
  Future<String> getApplicationSupportPath() async => path;
  @override
  Future<String> getApplicationCachePath() async => path;
  @override
  Future<String> getTemporaryPath() async => path;
  @override
  Future<String> getApplicationDocumentsPath() async => path;
}
