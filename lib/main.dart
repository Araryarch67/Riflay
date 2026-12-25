import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui show ParagraphBuilder, ParagraphConstraints, ParagraphStyle, TextStyle;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:window_manager/window_manager.dart';

import 'app_version.dart';
import 'l10n/generated/app_localizations.dart';
import 'models/track.dart';
import 'platform/app_icons.dart';
import 'platform/network.dart';
import 'platform/host.dart';
import 'services/lock_screen_lyrics.dart';
import 'ui/widgets/ui_zoom.dart';
import 'ui/pages/alarm_wake_page.dart';
import 'ui/pages/lock_screen_lyrics_page.dart';
import 'services/device_setup.dart';
import 'services/app_updates.dart';
import 'platform/web_audio.dart';
import 'services/incoming_links.dart';
import 'platform/cli_server.dart';
import 'services/appearance.dart';
import 'services/splash_window.dart';
import 'services/window_redraw.dart';
import 'services/tiling_window.dart';
import 'services/language.dart';
import 'services/network_settings.dart';
import 'services/video_mode.dart';
import 'services/player_presets.dart';
import 'services/layout_prefs.dart';
import 'services/home_widget.dart';
import 'services/media_session/player_binding.dart';
import 'services/metadata.dart';
import 'services/legacy_data.dart';
import 'services/download_notifications.dart';
import 'services/listen_together/listen_together.dart';
import 'services/play_history.dart';
import 'services/scrobbler.dart';
import 'services/shortcuts_service.dart';
import 'services/sleep_timer.dart';
import 'services/player_controller.dart';
import 'services/engine_end.dart';
import 'services/memory_trim.dart';
import 'services/rendering_memory.dart';
import 'services/stay_awake.dart';
import 'services/system_tray.dart';
import 'services/taskbar_buttons.dart';
import 'services/desktop_visibility.dart';
import 'services/window_focus.dart';
import 'services/streak_reminder.dart';
import 'services/update_notifications.dart';
import 'services/wrap_notifications.dart';
import 'ui/widgets/app_update_tile.dart' show showUpdatePopup;
import 'ui/widgets/support_prompt.dart';
import 'ui/widgets/glass_toast.dart';
import 'ui/home_shell.dart';
import 'ui/player_panels.dart' show MiniPlayerWindow, miniPlayer, setMiniPlayer, windowFullScreen;
import 'platform/features.dart';
import 'ui/theme.dart';
import 'ui/widgets/cover_backdrop.dart';
import 'ui/widgets/grain_overlay.dart';
import 'ui/widgets/island_player.dart';
import 'services/music_alarm.dart';
import 'services/offline_prep.dart';
import 'services/media_session.dart';
import 'ui/player/now_playing_page.dart' show phonePlayerOpen;
import 'ui/widgets/marquee_text.dart';
import 'ui/widgets/playing_motion.dart';
import 'ui/widgets/over_video.dart';
import 'ui/widgets/title_bar.dart';
import 'ui/widgets/startup_splash.dart';
import 'services/soloist.dart';
import 'services/hearing_dose.dart';
import 'services/cache_policy.dart';
import 'services/youtube_audio_source.dart';
import 'services/merged_download.dart';

// On the web every request the browser would block goes through Riflay's proxy (lib/platform/network.dart).
// [args]: computers' command line, which may hold a YouTube link to open (lib/services/incoming_links.dart).
Future<void> main(List<String> args) => runWithNetwork(() => _main(args));

Future<void> _main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final startupIcon = Features.appIcon ? AppIcons.startupStyle() : Future.value(AppIconStyle.original);
  // Riflay already runs: the link goes to it, and this process ends before showing a window.
  await IncomingLinks.instance.claimDesktop(args);
  if (Host.isAndroid || Host.isWindows || Host.isLinux) {
    final updates = AppUpdates();
    unawaited(updates.cleanUp().whenComplete(updates.dispose));
  }
  // just_audio has no native Linux/Windows backend; route those through libmpv.
  // Android, macOS and iOS too: libmpv gives them the equalizer, Virtual
  // speakers, ReplayGain, gapless, the signal path and decoders (ALAC,
  // WavPack, DSD) that ExoPlayer and AVPlayer lack.
  JustAudioMediaKit.ensureInitialized(linux: true, windows: true, android: true, macOS: true, iOS: true);
  // The web build's effects and visualizer (a no-op in native builds).
  WebAudio.install();
  // The KEMAR data behind Virtual speakers asks to be credited.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'KEMAR HRTF data (Virtual speakers)',
    ], await rootBundle.loadString('assets/audio/HRIR-NOTICE.txt'));
  });
  // The typeface asks to be credited too.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Space Grotesk',
    ], await rootBundle.loadString('assets/fonts/SpaceGrotesk-OFL.txt'));
    yield LicenseEntryWithLineBreaks(['Figtree'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });

  // Independent of each other: the old data is brought over (it must land before the settings are read),
  // while the window's manager starts and the screen is measured.
  if (_phoneWindow != null) debugDefaultTargetPlatformOverride = TargetPlatform.android;
  Size? startSize;
  await Future.wait([
    LegacyData.bringOver(),
    if (kDebugMode && !Host.isWeb) _logErrorsToFile(),
    if (hasNativeWindow)
      () async {
        await windowManager.ensureInitialized();
        startSize = await _startSize();
      }(),
  ]);
  await Future.wait([
    NetworkSettings.instance.load(),
    Appearance.instance.load(),
    LayoutPrefs.instance.load(),
    CustomPresets.instance.load(),
    Language.instance.load(),
    DeviceSetup.instance.load(),
  ]);
  // The environment's `RIFLAY_PHONE_TAB_BAR=floating`, with RIFLAY_PHONE_WINDOW: that tab bar and its mini player,
  // for this run only (not saved).
  if (_phoneWindow != null) {
    if (TabBarStyle.values.asNameMap()[Host.environment['RIFLAY_PHONE_TAB_BAR']] case final bar?) {
      LayoutPrefs.instance
        ..tabBar = bar
        ..miniPlayer = bar.mini ?? LayoutPrefs.instance.miniPlayer;
    }
  }
  // After the Layout settings: a low-end phone starts in Lightweight, once.
  await DeviceSetup.instance.fitPhone();
  unawaited(RenderingMemory.configure());

  // The window opens (sized, centred, in the theme's colour) while the player loads behind it.
  final windowShown = _showWindow(startSize);
  final windowSettled = windowShown.then((_) {
    // A window that opens behind another counts as unfocused (decorations and the video wait).
    if (hasNativeWindow) WindowFocus.start().ignore();
    return Appearance.instance.applyWindow();
  });

  final controller = PlayerController();
  // Titles move while music plays and the desktop window is visible, including
  // behind another app; minimized/hidden windows stop their visual clocks.
  final playing = ValueNotifier(false);
  void syncPlaying() =>
      playing.value = controller.showsPlaying && PlayingMotion.decorates(WidgetsBinding.instance.lifecycleState);
  controller.addListener(syncPlaying);
  AppLifecycleListener(onStateChange: (_) => syncPlaying());
  MarqueeText.playing = playing;
  // The library is read in another isolate: meanwhile this one gets the text engine ready.
  final loading = controller.load();
  warmUpText();
  await windowSettled;
  runApp(RiflayApp(controller: controller, startup: loading, startupIcon: await startupIcon));
  await loading;
  // Android can start this engine from a home-screen widget without ever rendering an activity.
  if (Host.isAndroid) unawaited(_startServices(controller));
  // Other platforms and incoming links can wait until the UI has rendered.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!Host.isAndroid) unawaited(_startServices(controller));
    unawaited(IncomingLinks.instance.start(args));
  });
  // Downloads from before they were named "Artist - Title" get that name, once the app is up.
  unawaited(
    Future<void>.delayed(const Duration(seconds: 8), controller.renameDownloads).catchError((Object e) {
      debugPrint('Renaming downloads failed: $e');
    }),
  );
}

/// The first line of text laid out in a process makes the engine list the computer's fonts (a few dozen
/// milliseconds). Doing it while the library loads in its isolate keeps it out of the first frame.
void warmUpText() {
  try {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle())
      ..pushStyle(ui.TextStyle(fontFamily: AppTypeface.defaultFamily, fontSize: 14))
      ..addText('Riflay');
    builder.build().layout(const ui.ParagraphConstraints(width: 200));
  } catch (e) {
    debugPrint('Text warm-up skipped: $e');
  }
}

Future<void> _showWindow(Size? size) async {
  if (!hasNativeWindow) return;
  const minimum = Size(320, 420);
  final appSize = size ?? const Size(1280, 820);
  // On Windows and macOS the intro uses a small, frameless window. On Linux it uses the
  // app's own window so the compositor can keep the same mapped surface.
  final splash = SplashWindow.wanted;
  final smallSplash = splash && (Host.isWindows || Host.isMacOS);
  await windowManager.waitUntilReadyToShow(
    WindowOptions(
      title: appName,
      // Wayland compositors place the window themselves.
      size: smallSplash ? SplashWindow.size : appSize,
      center: !Host.isLinux,
      minimumSize: smallSplash ? null : minimum,
      // The Linux runner clears its GTK surface before Flutter starts.
      backgroundColor: Host.isLinux ? null : (splash ? Colors.transparent : AppColors.background),
      titleBarStyle: TitleBarStyle.hidden,
    ),
  );
  // Not in waitUntilReadyToShow's callback: it isn't awaited, and the app must not start before the window is the
  // intro's (StartupSplash reads SplashWindow.active once, at its first build).
  if (splash && await SplashWindow.open(appSize: appSize, appMinimum: minimum) && smallSplash) return;
  // The Linux runner shows it with the first frame: shown now, it is an empty see-through tile until then.
  if (TilingWindow.active) return;
  await windowManager.show();
  await windowManager.focus();
}

/// Media controls, wake locks, the download queue, notifications and the listening history.
Future<void> _startServices(PlayerController controller) async {
  if (Features.miniPlayer) {
    SystemTray.miniPlayer = miniPlayer;
    miniPlayer.addListener(() => MemoryTrim.mini(miniPlayer.value));
    SystemTray.setMiniPlayer = (on) => setMiniPlayer(on);
  }
  final notes = controller.youtube.restoreQueue().then((_) => DownloadNotifications.attach(controller.youtube));
  final history = PlayHistory.instance.start(controller);
  DownloadNotifications.bringAppToFront = SystemTray.bringToFront;
  await Future.wait(
    [
      // One media session for every platform (SMTC, MPRIS, MediaSession, MPRemoteCommandCenter, the web's).
      startMediaSession(controller).then((_) => HomeWidget.start(controller)),
      DesktopCli.start(controller),
      // Windows: Previous, Play / Pause and Next on the taskbar thumbnail.
      // After the start-up intro: its window has no taskbar button to put them on.
      SplashWindow.appShown.then((_) => TaskbarButtons.start(controller)),
      // Computers: the tray icon, and closing the window hides Riflay there (Settings › Performance & power).
      SystemTray.start(controller),
      StayAwake.start(controller),
      EngineEnd.start(),
      // Notifications watch the queue, so they attach once it is restored.
      notes,
      history.then((_) => WrapNotifier.instance.run(PlayHistory.instance)),
      // Its notifications go through the plugin the downloads start.
      Future.wait([notes, history]).then((_) => StreakReminder.instance.start(PlayHistory.instance)),
      (Scrobbler.instance..onMessage = controller.notify).start(controller),
    ].map((f) => f.catchError((Object e) => debugPrint('Start-up task failed: $e'))),
  );
}

/// For checking the phone layout on a computer: `--dart-define=RIFLAY_PHONE_WINDOW=412x915` opens a window that
/// size and lays out as Android, so Settings lists the phone's own (tab bar, mini player). Debug builds only.
final List<double>? _phoneWindow = () {
  const v = String.fromEnvironment('RIFLAY_PHONE_WINDOW');
  final parts = v.split('x').map(double.tryParse).toList();
  return kDebugMode && parts.length == 2 && !parts.contains(null) ? parts.cast<double>() : null;
}();

/// A window that suits the screen: 85% of its height (up to 960), about
/// 16:10 wide, never wider than 85% of the screen. Falls back to 1280 x 820.
Future<Size> _startSize() async {
  if (_phoneWindow case [final w, final h]) return Size(w, h);
  try {
    // The Linux plugin's primary-display call can't respond when GDK has no
    // outputs yet. The display list reports that case as an empty list.
    final display = Host.isLinux
        ? (await screenRetriever.getAllDisplays()).firstOrNull
        : await screenRetriever.getPrimaryDisplay();
    final screen = display?.visibleSize;
    if (screen == null || screen.isEmpty) throw StateError('no display size');
    final height = math.min(screen.height * 0.85, 960.0);
    final width = math.min(screen.width * 0.85, height * 1.6);
    return Size(width.roundToDouble(), height.roundToDouble());
  } catch (_) {
    return const Size(1280, 820);
  }
}

/// Debug builds: also append every framework error (with full stack) to
/// `<app support>/errors.log`. The terminal only shows the first error in full and
/// collapses repeats to "Another exception was thrown", which hides the cause.
Future<void> _logErrorsToFile() async {
  final file = File(p.join((await getApplicationSupportDirectory()).path, 'errors.log'));
  await file.parent.create(recursive: true);
  if (file.existsSync() && file.lengthSync() > 2 << 20) await file.writeAsString('');
  final sink = file.openWrite(mode: FileMode.append)..writeln('\n===== run ${DateTime.now()} =====');
  var logged = 0;
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (logged++ < 50) sink.writeln('--- ${DateTime.now()}\n${details.toString()}\n${details.stack}');
    previous?.call(details);
  };
}

class RiflayApp extends StatefulWidget {
  const RiflayApp({
    super.key,
    required this.controller,
    this.theme,
    this.startup,
    this.startupIcon = AppIconStyle.original,
  });

  final PlayerController controller;

  /// Actual launches show the mark while loading; embedded app views can open directly.
  final Future<void>? startup;
  final AppIconStyle startupIcon;

  /// Overridable so tests can render with a locally loaded font.
  final ThemeData? theme;

  @override
  State<RiflayApp> createState() => _RiflayAppState();
}

class _RiflayAppState extends State<RiflayApp> with WidgetsBindingObserver {
  (AppUpdates, AppRelease)? _pendingUpdate;
  bool _animate =
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden &&
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused &&
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.detached;
  final _appearance = Appearance.instance;
  final _layout = LayoutPrefs.instance;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _navigator = GlobalKey<NavigatorState>();

  /// The lyrics page over the lock screen: on top of everything while locked, gone once unlocked.
  Route<void>? _lockRoute;
  void _lockScreen() {
    final nav = _navigator.currentState;
    if (LockScreenLyrics.locked.value) {
      if (_lockRoute != null || nav == null) return;
      final route = _lockRoute = PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const LockScreenLyricsPage(),
        transitionDuration: Duration.zero,
      );
      nav.push(route).whenComplete(() {
        if (identical(_lockRoute, route)) _lockRoute = null;
      });
    } else if (_lockRoute case final route?) {
      _lockRoute = null;
      if (route.isActive) nav?.removeRoute(route);
    }
  }

  /// The wake screen over everything while the Music alarm rings; stopping or snoozing takes it away.
  Route<void>? _alarmRoute;
  void _alarmScreen() {
    final nav = _navigator.currentState;
    if (MusicAlarm.instance.ringing) {
      if (_alarmRoute != null || nav == null) return;
      final route = _alarmRoute = PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const AlarmWakePage(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      );
      nav.push(route).whenComplete(() {
        if (identical(_alarmRoute, route)) _alarmRoute = null;
      });
    } else if (_alarmRoute case final route?) {
      _alarmRoute = null;
      if (route.isActive) nav?.removeRoute(route);
    }
  }

  /// The music video moved to another height to keep up with the connection: said once, briefly.
  void _videoQuality() {
    final change = VideoMode.instance.qualityChanged.value;
    if (change == null) return;
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            change.lower ? tr.videoQualityLower('${change.height}p') : tr.videoQualityHigher('${change.height}p'),
          ),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _touched(PointerEvent event) {
    if (event is PointerDownEvent) widget.controller.touched();
  }

  @override
  void initState() {
    super.initState();
    _memoryMode = _layout.performance;
    _styleRevision = _layout.styleRevision;
    MemoryTrim.currentTrack = () => widget.controller.currentTrack;
    DesktopVisibility.instance.start();
    WindowRedraw.instance.start();
    DesktopVisibility.instance.addListener(_windowVisibilityChanged);
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    _appearance.addListener(_restyle);
    _layout.addListener(_onLayoutChanged);
    Language.instance.addListener(_relanguage);
    widget.controller.addListener(_syncTint);
    _syncTint();
    _listenTogether = ListenTogether.of(widget.controller);
    widget.controller.youtube.addListener(_syncLiveNotch);
    widget.controller.sleep.addListener(_syncLiveNotch);
    _listenTogether.addListener(_syncLiveNotch);
    MediaSession.lyricLine.addListener(_syncLiveNotch);
    LayoutPrefs.instance.addListener(_syncLiveNotch);
    phonePlayerOpen.addListener(_syncLiveNotch);
    widget.controller.addListener(_playingChanged);
    // The Music alarm rings from now on, whether or not its page is ever opened.
    MusicAlarm.instance
      ..attach(widget.controller, ready: widget.startup)
      ..addListener(_syncLiveNotch)
      ..addListener(_alarmScreen);
    // Songs for the alarm and the favourites kept whole on Wi-Fi, once the library is in.
    (widget.startup ?? Future<void>.value()).then((_) => OfflinePrep.instance.attach(widget.controller)).ignore();
    HearingDose.instance.attach(widget.controller).ignore();
    // Short of space: the least recently played kept songs go first, YouTube's then Smart merge's.
    CachePolicy.instance.onLowSpace = (bytes) async {
      final freed = await YoutubeAudioSource.kept.freeUp(bytes);
      if (freed < bytes) await MergedDownload.freeUp(bytes - freed);
    };
    CachePolicy.instance.onExpire = (age) async {
      await YoutubeAudioSource.kept.expire(age);
      await MergedDownload.expireKept(age);
    };
    CachePolicy.instance.load().ignore();
    _syncLiveNotch();
    VideoMode.instance.qualityChanged.addListener(_videoQuality);
    LockScreenLyrics.locked.addListener(_lockScreen);
    MemoryTrim.schedule();
    unawaited(
      AppUpdates.checkAtStart((updates, release) {
        final context = _navigator.currentContext;
        if (!mounted || context == null) return updates.dispose();
        unawaited(UpdateNotifier.markSeen(release));
        unawaited(showUpdatePopup(context, updates, release));
      }),
    );
    // Later checks while Riflay keeps running tell through a system notification; its tap opens the popup.
    AppUpdates.recheckPeriodically((updates, release) async {
      if (!await UpdateNotifier.instance.offer(release)) return updates.dispose();
      _pendingUpdate?.$1.dispose();
      _pendingUpdate = (updates, release);
    });
    DownloadNotifications.openUpdate = () {
      final pending = _pendingUpdate;
      final context = _navigator.currentContext;
      if (pending == null || !mounted || context == null) return;
      _pendingUpdate = null;
      unawaited(showUpdatePopup(context, pending.$1, pending.$2));
    };
    unawaited(
      SupportPrompt.checkAtStart(
        () async {
          final context = _navigator.currentContext;
          if (!mounted || context == null || widget.controller.showsPlaying) return;
          await SupportPrompt.show(context);
        },
        isIdleAndAllowed: () {
          final context = _navigator.currentContext;
          if (!mounted || context == null || widget.controller.showsPlaying) return false;
          final route = ModalRoute.of(context);
          return route == null || route.isCurrent;
        },
      ),
    );
  }

  @override
  void dispose() {
    LockScreenLyrics.locked.removeListener(_lockScreen);
    unawaited(DesktopCli.close());
    DesktopVisibility.instance.removeListener(_windowVisibilityChanged);
    WindowRedraw.instance.stop();
    DesktopVisibility.instance.stop();
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    _appearance.removeListener(_restyle);
    _layout.removeListener(_onLayoutChanged);
    Language.instance.removeListener(_relanguage);
    widget.controller.removeListener(_syncTint);
    widget.controller.youtube.removeListener(_syncLiveNotch);
    widget.controller.sleep.removeListener(_syncLiveNotch);
    _listenTogether.removeListener(_syncLiveNotch);
    MediaSession.lyricLine.removeListener(_syncLiveNotch);
    LayoutPrefs.instance.removeListener(_syncLiveNotch);
    phonePlayerOpen.removeListener(_syncLiveNotch);
    widget.controller.removeListener(_playingChanged);
    MusicAlarm.instance
      ..removeListener(_syncLiveNotch)
      ..removeListener(_alarmScreen);
    _liveNotch.dispose();
    VideoMode.instance.qualityChanged.removeListener(_videoQuality);
    MemoryTrim.currentTrack = null;
    super.dispose();
  }

  // Library changes are saved after a short pause; write them before the system may end the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _windowVisibilityChanged();
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(widget.controller.flushSaves());
    }
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.resumed) {
      MemoryTrim.focus(state == AppLifecycleState.resumed);
    }
  }

  @override
  void didHaveMemoryPressure() {
    MemoryTrim.pressure(keep: widget.controller.currentTrack);
  }

  void _windowVisibilityChanged() {
    final state = WidgetsBinding.instance.lifecycleState;
    final animate =
        DesktopVisibility.instance.value &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached;
    if (_animate != animate) setState(() => _animate = animate);
    animate ? MemoryTrim.shown() : MemoryTrim.hidden(soonBack: DesktopVisibility.instance.onlyCovered);
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await widget.controller.flushSaves();
    await Soloist.instance.stop();
    await ShortcutsService.instance.releaseGlobal();
    return AppExitResponse.exit;
  }

  @override
  void didChangePlatformBrightness() => _appearance.platformBrightnessChanged();

  @override
  void didChangeLocales(List<Locale>? locales) => Language.instance.deviceLocaleChanged();

  /// Another language: every screen builds again, as most read their words through [tr] rather than a
  /// dependency. Rare (a setting), so the whole tree; the pages open and where they are stay as they were.
  void _relanguage() {
    setState(() {});
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  final _liveNotch = ValueNotifier<NotchLiveStatus?>(null);
  late final ListenTogether _listenTogether;

  void _syncLiveNotch() {
    if (LayoutPrefs.instance.notchNotificationsOnly) {
      _liveNotch.value = null;
      return;
    }
    final alarm = MusicAlarm.instance;
    if (alarm.ringing) {
      _liveNotch.value = NotchLiveStatus(
        id: 'alarm',
        icon: Icons.alarm_rounded,
        label: tr.musicAlarmRinging(alarm.ringingAlarm?.formattedTime() ?? ''),
        onTap: alarm.stop,
      );
      return;
    }
    final yt = widget.controller.youtube;
    final activeDownloads = yt.activeCount;
    if (activeDownloads > 0) {
      final p = (yt.activeProgress ?? 0).clamp(0.0, 1.0);
      final pct = (p * 100).round();
      final activeJob = yt.jobs.where((j) => j.isActive).firstOrNull;
      final label = activeDownloads == 1 && activeJob != null
          ? '${activeJob.title} · $pct%'
          : '${tr.downloadingSongsNote(activeDownloads)} · $pct%';
      _liveNotch.value = NotchLiveStatus(id: 'download', icon: Icons.downloading_rounded, label: label, progress: p);
      return;
    }

    final sleep = widget.controller.sleep;
    if (sleep.active) {
      final rem = sleep.remaining;
      if (sleep.mode == SleepMode.endOfSong) {
        _liveNotch.value = NotchLiveStatus(
          id: 'sleep',
          icon: Icons.bedtime_rounded,
          label: sleep.songsLeft <= 1 ? tr.notchSleepAfterSong : tr.notchSleepAfterSongs(sleep.songsLeft),
        );
        return;
      }
      if (rem != null && rem <= const Duration(minutes: 5)) {
        final mins = rem.inMinutes;
        final secs = (rem.inSeconds % 60).toString().padLeft(2, '0');
        _liveNotch.value = NotchLiveStatus(
          id: 'sleep',
          icon: Icons.bedtime_rounded,
          label: tr.notchSleepIn('$mins:$secs'),
          progress: (rem.inSeconds / 300.0).clamp(0.0, 1.0),
        );
        return;
      }
    }

    if (_listenTogether.role != ListenRole.none) {
      final count = _listenTogether.listeners.length;
      final roleLabel = _listenTogether.role == ListenRole.host ? tr.hosting : tr.discordListeningTogether;
      _liveNotch.value = NotchLiveStatus(
        id: 'listen',
        icon: Icons.groups_rounded,
        label: count > 1 ? '$roleLabel · $count' : roleLabel,
      );
      return;
    }

    // Least of all, the line being sung, on a phone's island while the player isn't on screen. Each line its own
    // id, so the island cross-fades from one to the next.
    final line = MediaSession.lyricLine.value;
    if (line != null &&
        LayoutPrefs.instance.notchLyrics &&
        _wasPlaying &&
        !phonePlayerOpen.value &&
        (Host.isAndroid || Host.isIOS)) {
      _liveNotch.value = NotchLiveStatus(id: 'lyric:$line', icon: Icons.lyrics_rounded, label: line);
      return;
    }

    _liveNotch.value = null;
  }

  bool _wasPlaying = false;

  /// Pausing hides the sung line from the island; only the play state matters here, not every tick.
  void _playingChanged() {
    final playing = widget.controller.isPlaying;
    if (playing == _wasPlaying) return;
    _wasPlaying = playing;
    _syncLiveNotch();
  }

  String? _tintTrack;
  String? _colorsTrack;
  ThemeChoice? _colorsTheme;

  /// "Colours from what's playing: Whole app": follows the current song's cover colour (the same cached
  /// extraction the player uses, so a cover is never read twice). Nothing playing: the theme's own colours.
  void _syncTint() {
    final track = widget.controller.currentTrack;
    _syncCoverColors(track);
    if (_appearance.coverMode != CoverColorMode.app || track == null) {
      _tintTrack = null;
      _appearance.setCoverTint(null);
      return;
    }
    if (_tintTrack == track.id) return;
    _tintTrack = track.id;
    Color? usable(Color c) => c == Metadata.fallbackAccent ? null : c;
    final cached = Metadata.cachedAccent(track);
    if (cached != null) {
      _appearance.setCoverTint(usable(cached));
      return;
    }
    Metadata.accent(track).then((c) {
      if (mounted && _tintTrack == track.id) _appearance.setCoverTint(usable(c));
    });
  }

  /// The Dynamic theme follows the song's cover colours (null when nothing plays or it has no artwork).
  void _syncCoverColors(Track? track) {
    if (_colorsTheme != _appearance.theme) {
      _colorsTheme = _appearance.theme;
      _colorsTrack = null;
    }
    // Only the Dynamic theme needs them: other themes don't spend a decode per song.
    if (track == null || _appearance.theme != ThemeChoice.dynamic) {
      _colorsTrack = null;
      _appearance.setCoverColors(null);
      return;
    }
    if (_colorsTrack == track.id) return;
    _colorsTrack = track.id;
    final cached = Metadata.cachedCoverColors(track);
    if (cached != null) {
      _appearance.setCoverColors(cached);
      return;
    }
    Metadata.coverColors(track).then((c) {
      if (mounted && _colorsTrack == track.id) _appearance.setCoverColors(c);
    });
  }

  /// A palette, accent, font or layout change. The theme is rebuilt once per distinct set of settings (a cache
  /// answers repeats) and handed to [MaterialApp], which has no animation of its own here ([Appearance] fades
  /// the colours itself); widgets that read colours through [AppColors.of] or [Theme] follow by dependency.
  /// Widgets that still read [AppColors] statically are rebuilt by [restyleTree], which leaves out everything
  /// that cannot show a colour.
  late PerformanceMode _memoryMode;
  late int _styleRevision;

  void _onLayoutChanged() {
    if (_layout.styleRevision == _styleRevision && _memoryMode == _layout.performance) return;
    _styleRevision = _layout.styleRevision;
    _restyle();
  }

  void _restyle() {
    if (_memoryMode != _layout.performance) {
      final lighter = _layout.performance.index < _memoryMode.index;
      _memoryMode = _layout.performance;
      if (_animate && !miniPlayer.value) {
        MemoryTrim.performanceChanged(lighter: lighter);
      }
    }
    _syncTint();
    setState(() {});
    restyleTree(context as Element);
  }

  @override
  Widget build(BuildContext context) {
    // The decoded image budget follows the selected mode, including when hidden.
    final imageCache = PaintingBinding.instance.imageCache;
    imageCache.maximumSizeBytes = RenderingMemory.decodedImageBytes;
    imageCache.maximumSize = RenderingMemory.maxImageCount;
    final theme = widget.theme == null ? appThemeNow(desktopFrame: hasCustomTitleBar) : _layout.themed(widget.theme!);
    return PlayerScope(
      controller: widget.controller,
      child: MaterialApp(
        // Phones: a flick glides on and slows softly, the list's ends giving a little (Android's own stops short).
        scrollBehavior: const MaterialScrollBehavior().copyWith(
          scrollbars: false,
          physics: Host.isAndroid ? const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics()) : null,
        ),
        navigatorKey: _navigator,
        // Dialogs open over the music video's window: it makes room for them (see OverVideo).
        navigatorObservers: [OverVideo.root],
        // The playing song on the web, where this is the tab's title (see `network.dart`).
        title: pageTitle,
        debugShowCheckedModeBanner: false,
        // English or Indonesian (Settings › Look & feel › Language & text › Language); Material's own words follow.
        locale: Language.instance.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // The colours already ease in [Appearance]; a second animation here would run them twice.
        themeAnimationDuration: Duration.zero,
        // On desktop the frame paints the (maybe see-through) window
        // background once; pages on top mustn't stack a second layer.
        theme: widget.theme != null && hasCustomTitleBar
            ? theme.copyWith(scaffoldBackgroundColor: Colors.transparent)
            : theme,
        builder: (context, child) {
          final scaled = MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: LayoutPrefs.effectiveMotion != Motion.full,
              textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * _appearance.textScale),
            ),
            child: TickerMode(
              enabled: _animate,
              child: ToastIsland(
                liveStatus: _liveNotch,
                expanded: (context, keepOpen) => IslandPlayer(onUsed: keepOpen),
                canExpand: (context) => !LayoutPrefs.instance.notchNotificationsOnly && IslandPlayer.available(context),
                child: child!,
              ),
            ),
          );
          // The title bar sits above every route (including full-screen ones like Now Playing).
          // Component opacity lives in the panel, card and menu colours ([AppColors]), so text,
          // artwork and controls on them stay solid.
          return AppColorsScope(
            colors: AppColorsScope.current(),
            child: GlassToastMessenger(
              key: _messenger,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverBackdrop(
                    child: UiZoom(
                      enabled: _appearance.autoScale && Appearance.hasComponentOpacity,
                      child: hasCustomTitleBar ? _DesktopFrame(child: scaled) : scaled,
                    ),
                  ),
                  const Positioned.fill(child: GrainOverlay()),
                ],
              ),
            ),
          );
        },
        home: widget.startup == null
            ? const HomeShell()
            : StartupSplash(ready: widget.startup!, iconStyle: widget.startupIcon, child: const HomeShell()),
      ),
    );
  }
}

/// Custom title bar on top; on Linux also invisible resize edges, since the
/// window has no native frame there (tiling WMs simply ignore them).
class _DesktopFrame extends StatelessWidget {
  const _DesktopFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The start-up intro's window (SplashWindow) is see-through and frameless: no background and no title bar.
    final frame = ValueListenableBuilder(
      valueListenable: SplashWindow.active,
      builder: (context, splash, column) =>
          ColoredBox(color: splash ? Colors.transparent : AppColors.of(context).background, child: column),
      child: Column(
        children: [
          // Hidden while the player fills the screen (the expanded player inside the window keeps it).
          ListenableBuilder(
            listenable: Listenable.merge([windowFullScreen, titleBarInShell, SplashWindow.active]),
            // A browser tab has its own title: the web build only draws the desktop layout's bar.
            builder: (context, bar) =>
                windowFullScreen.value || titleBarInShell.value || SplashWindow.active.value || !hasNativeWindow
                ? const SizedBox.shrink()
                : bar!,
            child: const AppTitleBar(),
          ),
          Expanded(
            child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
          ),
        ],
      ),
    );
    // Mini player: the app stays alive (hidden) under it, so leaving it returns to the same page.
    final withMini = ValueListenableBuilder(
      valueListenable: miniPlayer,
      builder: (context, mini, app) => Stack(
        fit: StackFit.expand,
        children: [
          // Kept, not drawn: its tickers stop too, so the music video under it lets go of its player and the pages'
          // animations rest (Offstage alone kept the video decoding for nobody).
          TickerMode(
            enabled: !mini,
            child: Offstage(offstage: mini, child: app),
          ),
          if (mini) const Material(type: MaterialType.transparency, child: MiniPlayerWindow()),
        ],
      ),
      child: frame,
    );
    if (!Host.isLinux) return withMini;
    return ValueListenableBuilder(
      valueListenable: SplashWindow.active,
      builder: (context, splash, child) =>
          DragToResizeArea(resizeEdgeSize: 6, enableResizeEdges: splash ? const [] : null, child: child!),
      child: withMini,
    );
  }
}
