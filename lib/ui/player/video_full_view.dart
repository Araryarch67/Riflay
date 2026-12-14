import 'dart:async';

import 'video_controls_bar.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../../models/track.dart';
import '../../platform/host.dart';
import '../../services/appearance.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../widgets/video_quality.dart';
import '../widgets/video_timing_sheet.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../debug_switches.dart';
import '../pages/queue_page.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/audio_visualizer.dart';
import '../ytmusic_edit.dart' show LikeButton;
import '../widgets/video_mode.dart';
import 'full_screen_player.dart' show windowFullScreen;
import '../widgets/app_icon.dart';

/// The name of the full-screen video's route, so Now Playing can tell it is on top.
const videoFullViewRouteName = 'video-full-view';

/// A phone (not a tablet): the full-screen video turns it sideways. A tablet keeps its orientation, since turning
/// it wide would swap the phone layout (and Now Playing under the video) for the desktop one.
bool _isPhone(BuildContext context) =>
    (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) &&
    MediaQuery.sizeOf(context).shortestSide < 600;

/// Opens the music video full screen ([VideoFullView]) over Now Playing. [rotated]: the phone was turned sideways
/// to open it, so turning it back upright closes it (the orientation isn't locked then).
Future<void> openVideoFullView(BuildContext context, {bool rotated = false, bool? lockLandscape}) {
  final shell = context.dependOnInheritedWidgetOfExactType<ShellScope>();
  final phone = _isPhone(context);
  // The root navigator: on a computer the cover sits in the page history, which this view must not join.
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: videoFullViewRouteName),
      transitionDuration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
      reverseTransitionDuration: LayoutPrefs.dur(const Duration(milliseconds: 180)),
      pageBuilder: (_, _, _) => VideoFullView(
        lockLandscape: lockLandscape ?? (phone && !rotated),
        closeUpright: phone && rotated,
        openQueue: shell?.openQueue,
        shell: shell,
      ),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

/// The music video full screen, uncropped (letterboxed), in step with the song as on the cover: the same player
/// and picture ([VideoPicture]), no second decoder. A tap shows the controls (play, previous / next, the seek bar,
/// the title, like, a line of lyrics, Queue and a close button) for a few seconds. The phone turns sideways and the
/// system bars hide; closing puts both back.
///
/// On a computer it fills the window: the controls sit above and below the picture (the native video's surface lies
/// over anything drawn on it) and go, with the pointer, after a few seconds without a move. F11 or a centre double click
/// fills the screen, Esc leaves it (then the view), and Queue opens beside the picture.
class VideoFullView extends StatefulWidget {
  const VideoFullView({super.key, this.lockLandscape = false, this.closeUpright = false, this.openQueue, this.shell});

  /// Turns the phone sideways while open (opened from the button).
  final bool lockLandscape;

  /// Closes when the phone is held upright again (opened by turning it sideways).
  final bool closeUpright;

  /// A phone's Queue, opened over this view.
  final VoidCallback? openQueue;

  /// The shell it was opened from: a computer's Queue panel beside the picture is built with it.
  final ShellScope? shell;

  /// How long the controls stay after the last touch.
  static const controlsFor = Duration(seconds: 4);

  /// How long after a double-tap skip's last tap another tap still adds to it.
  static const burstWindow = Duration(milliseconds: 800);

  @override
  State<VideoFullView> createState() => _VideoFullViewState();
}

class _VideoFullViewState extends State<VideoFullView> {
  /// Kept between openings in a session: someone who reads along wants it again.
  static bool _lyricsShown = false;

  bool _controls = true;
  Timer? _hide;

  /// A double tap's skip, as YouTube's: [_seekForward] is its side (null: none showing), [_seekTotal] the seconds
  /// it has gone so far, and while [_burstOpen] every further tap on that side goes [seekStep] more, at once.
  Timer? _seekHintTimer;
  bool? _seekForward;
  int _seekTotal = 0;
  bool _burstOpen = false;
  bool _restored = false;
  bool _closing = false;

  /// The pointer is over the bars: they stay.
  bool _overBars = false;

  /// A computer's Queue panel beside the picture.
  bool _queuePanel = false;

  /// This view made the window fill the screen (and puts it back on closing).
  bool _madeFull = false;

  /// A computer: the window layout, not the phone's.
  bool get _desktop => !(widget.lockLandscape || widget.closeUpright) && !(widget.shell?.compact ?? true);

  @override
  void initState() {
    super.initState();
    if (widget.lockLandscape) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _showControls();
  }

  /// The orientation and the system bars as they were: back to what the app declares, both bars shown.
  void _restore() {
    if (_restored) return;
    _restored = true;
    if (widget.lockLandscape) SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    if (_madeFull && windowFullScreen.value) _setWindowFull(false);
  }

  /// Fills the screen with the window, or leaves it (F11, a double click, the button). The title bar goes with it
  /// ([windowFullScreen]).
  Future<void> _setWindowFull(bool full) async {
    windowFullScreen.value = full;
    _madeFull = full;
    if (mounted) setState(() {});
    try {
      await windowManager.setFullScreen(full);
    } catch (e) {
      debugPrint('Video full screen: $e'); // the view still fills the window
    }
  }

  /// Esc: out of the screen-filling window first, then out of the view.
  void _escape() {
    if (_madeFull && windowFullScreen.value) {
      _setWindowFull(false);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.closeUpright && MediaQuery.orientationOf(context) == Orientation.portrait) _close();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    _seekHintTimer?.cancel();
    _restore();
    super.dispose();
  }

  void _showControls() {
    _hide?.cancel();
    if (!_controls) setState(() => _controls = true);
    _hide = Timer(VideoFullView.controlsFor, () {
      if (mounted && !_overBars && !_queuePanel) setState(() => _controls = false);
    });
  }

  void _hideControls() {
    _hide?.cancel();
    _overBars = false;
    setState(() => _controls = false);
  }

  void _toggleLyrics() {
    setState(() => _lyricsShown = !_lyricsShown);
    _showControls();
  }

  void _toggleControls() => _controls ? _hideControls() : _showControls();

  /// A double tap on either side goes back or ahead [seekStep]; each tap that follows on that side within
  /// [VideoFullView.burstWindow] of the last goes [seekStep] more (a triple tap is 20 s), as on YouTube. The middle
  /// toggles the window's full screen on a computer. A single tap waits out the double-tap time; during a skip, taps
  /// count at once.
  Widget _videoGestures({Key? key, required Widget child, required VoidCallback onTap}) => LayoutBuilder(
    builder: (context, box) {
      double at(Offset p) => box.maxWidth > 0 ? p.dx / box.maxWidth : 0.5;
      bool middle(double x) => x >= 0.44 && x <= 0.56;
      if (_burstOpen) {
        // No double-tap recognizer while skipping: each tap counts as it lands.
        return GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTapDown: (event) {
            final x = at(event.localPosition);
            if (middle(x)) {
              _endBurst();
              onTap();
            } else {
              _skip(forward: x > 0.56);
            }
          },
          child: child,
        );
      }
      var tap = 0.5;
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onDoubleTapDown: (event) => tap = at(event.localPosition),
        onDoubleTap: () {
          if (middle(tap)) {
            if (_desktop) {
              _setWindowFull(!windowFullScreen.value).ignore();
            } else {
              onTap();
            }
            return;
          }
          _skip(forward: tap > 0.56);
        },
        child: child,
      );
    },
  );

  /// How far one tap of a double-tap skip goes.
  static const seekStep = Duration(seconds: 10);

  /// One more [seekStep] from where the song is, clamped to the song; on the other side a skip starts again.
  void _skip({required bool forward}) {
    final c = PlayerScope.read(context);
    if (c.currentTrack == null) return;
    final target = c.position + (forward ? seekStep : -seekStep);
    final length = c.duration ?? c.currentTrack?.duration;
    c
        .seek(
          target.isNegative
              ? Duration.zero
              : length != null && target > length
              ? length
              : target,
        )
        .ignore();
    _seekHintTimer?.cancel();
    setState(() {
      _seekTotal = _burstOpen && _seekForward == forward ? _seekTotal + seekStep.inSeconds : seekStep.inSeconds;
      _seekForward = forward;
      _burstOpen = true;
    });
    _seekHintTimer = Timer(VideoFullView.burstWindow, _endBurst);
  }

  /// The skip is over: its overlay fades, and taps are single and double ones again.
  void _endBurst() {
    _seekHintTimer?.cancel();
    if (mounted && _burstOpen) setState(() => _burstOpen = false);
  }

  /// YouTube's ripple on the side skipped to: a shaded half-oval with the arrows and the running total, fading out
  /// shortly after the last tap.
  Widget _seekHint(bool forward) => IgnorePointer(
    key: const ValueKey('video-seek-hint'),
    child: AnimatedOpacity(
      opacity: _burstOpen ? 1 : 0,
      duration: LayoutPrefs.dur(const Duration(milliseconds: 250)),
      onEnd: () {
        if (mounted && !_burstOpen) setState(() => _seekForward = null);
      },
      child: Align(
        alignment: forward ? Alignment.centerRight : Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: 0.4,
          heightFactor: 1,
          child: ClipPath(
            clipper: _SideOval(right: forward),
            child: ColoredBox(
              color: Colors.white.withValues(alpha: 0.12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(
                      forward ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
                      color: Colors.white,
                      size: 32,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr.seekSkipSeconds(_seekTotal),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  void _queue() {
    if (_desktop) {
      setState(() => _queuePanel = !_queuePanel);
      _showControls();
      return;
    }
    widget.openQueue?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    // Windows / Linux draw the video in a surface of their own over the window: nothing Flutter draws can lie over
    // it, so the controls stay above and below the picture there instead of over it. Phones draw it in the page.
    final stacked = _desktop || VideoMode.native && !_isPhone(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _restore();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _escape,
          const SingleActivator(LogicalKeyboardKey.space): c.togglePlay,
          if (_desktop) const SingleActivator(LogicalKeyboardKey.f11): () => _setWindowFull(!windowFullScreen.value),
        },
        child: Focus(
          autofocus: true,
          child: _OnBlack(
            child: Material(
              color: Colors.black,
              child: PlayerSelect<Track?>(
                select: (c) => c.currentTrack,
                builder: (context, track, _) => stacked ? _stacked(context, track) : _overlaid(context, track),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Phones (and macOS): the picture fills the screen, the controls fade in over it on a tap.
  Widget _overlaid(BuildContext context, Track? track) {
    final lyrics = _lyricsShown && track != null;
    final visualizer =
        track != null &&
        LayoutPrefs.instance.visualizerEnabled &&
        LayoutPrefs.moves &&
        !MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        _videoGestures(
          key: const ValueKey('video-full-surface'),
          onTap: _toggleControls,
          child: VideoPicture(track: track),
        ),
        if (lyrics)
          Positioned(
            left: 48,
            right: 48,
            bottom: (_controls ? 132.0 : 24.0) + (visualizer ? 40 : 0),
            child: IgnorePointer(child: _playbackLyrics(track)),
          ),
        if (visualizer)
          Positioned(
            left: 24,
            right: 24,
            bottom: _controls ? 88 : 6,
            child: const SafeArea(top: false, child: AudioVisualizer(linearOnly: true, height: 40)),
          ),
        // Taken out of the tree once faded: a hidden seek bar would still tick.
        AnimatedSwitcher(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 200)),
          child: _controls
              ? Listener(
                  key: const ValueKey('video-full-controls'),
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _showControls(),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // The empty middle closes them again, as a tap on the picture opened them.
                      _videoGestures(onTap: _hideControls, child: const SizedBox.expand()),
                      const IgnorePointer(child: _Shade()),
                      // A phone's play, previous and next sit large in the middle, as in YouTube's app.
                      const Center(child: VideoCenterControls()),
                      SafeArea(
                        child: Column(
                          children: [_topBar(context, track), const Spacer(), _bottomBar(context, track, phone: true)],
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (_seekForward case final forward?) _seekHint(forward),
      ],
    );
  }

  /// Computers: the controls above and below the picture (nothing can lie over the native video's surface), gone
  /// with the pointer after a few seconds without a move; the picture takes the whole window then.
  Widget _stacked(BuildContext context, Track? track) {
    Widget bars(Widget child) =>
        MouseRegion(onEnter: (_) => _overBars = true, onExit: (_) => _overBars = false, child: child);
    final picture = Column(
      children: [
        // Below the bar, room for its buttons' tooltips: under the native video's surface they never showed.
        if (_controls)
          bars(
            Padding(
              padding: EdgeInsets.only(bottom: VideoMode.native ? 36 : 0),
              child: _topBar(context, track),
            ),
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _videoGestures(
                key: const ValueKey('video-full-surface'),
                onTap: _toggleControls,
                child: VideoPicture(track: track),
              ),
              if (_seekForward case final forward?) _seekHint(forward),
            ],
          ),
        ),
        if (track != null) const AudioVisualizer(linearOnly: true, height: 42),
        if (_lyricsShown && track != null)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 8), child: _playbackLyrics(track)),
        // Taken out of the tree while hidden: a hidden seek bar would still tick.
        if (_controls) bars(_bottomBar(context, track)),
      ],
    );
    final shell = widget.shell;
    return MouseRegion(
      cursor: _controls ? MouseCursor.defer : SystemMouseCursors.none,
      onHover: (_) => _showControls(),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(child: picture),
            if (_queuePanel && shell != null)
              SizedBox(
                key: const ValueKey('video-full-queue'),
                width: 380,
                child: bars(_QueuePanel(shell: shell)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, Track? track) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          IconButton(
            // A computer's view closes back to the window; full screen is the button on the right.
            tooltip: _desktop ? tr.close : tr.exitFullScreen,
            color: Colors.white,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: AppIcon(_desktop ? Icons.close_rounded : Icons.fullscreen_exit_rounded, size: 28),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  track?.title ?? tr.nothingPlaying,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
                ),
                if (track != null)
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: Colors.white70),
                  ),
              ],
            ),
          ),
          if (track != null) LikeButton(track: track, size: 24, color: Colors.white),
          VideoTimingButton(track: track, color: Colors.white),
          ValueListenableBuilder<bool>(
            valueListenable: LyricsTranslation.romanize,
            builder: (context, enabled, _) => IconButton(
              tooltip: tr.pronunciation,
              isSelected: enabled,
              color: enabled ? AppColors.of(context).accent : Colors.white,
              onPressed: track == null
                  ? null
                  : () {
                      LyricsTranslation.romanize.value = !enabled;
                      if (!enabled) setState(() => _lyricsShown = true);
                      _showControls();
                    },
              icon: const AppIcon(Icons.abc_rounded),
            ),
          ),
        ],
      ),
    );
  }

  /// YouTube's player bar: the red bar, play, next, volume and the time on the left; these on the right.
  Widget _bottomBar(BuildContext context, Track? track, {bool phone = false}) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: VideoControlsBar(
      transport: !phone,
      trailing: [
        IconButton(
          tooltip: _lyricsShown ? tr.hideLyrics : tr.showLyrics,
          color: _lyricsShown ? AppColors.of(context).accent : Colors.white,
          isSelected: _lyricsShown,
          onPressed: track == null ? null : _toggleLyrics,
          icon: const AppIcon(Icons.lyrics_outlined),
        ),
        IconButton(
          tooltip: tr.queue,
          color: _queuePanel ? AppColors.of(context).accent : Colors.white,
          onPressed: _desktop || widget.openQueue != null ? _queue : null,
          icon: const AppIcon(Icons.queue_music_rounded),
        ),
        if (_desktop)
          ValueListenableBuilder(
            valueListenable: windowFullScreen,
            builder: (context, full, _) => IconButton(
              tooltip: full ? tr.exitFullScreen : tr.fullScreen,
              color: Colors.white,
              onPressed: () => _setWindowFull(!full),
              icon: AppIcon(full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
            ),
          ),
        const VideoQualityButton(color: Colors.white),
      ],
    ),
  );
}

/// The half-oval of a double-tap skip's ripple: rounded toward the middle of the picture, flat at its edge.
class _SideOval extends CustomClipper<Path> {
  const _SideOval({required this.right});

  final bool right;

  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    // An oval twice as wide as the box, centred on the picture's edge, so only its inner half shows.
    return Path()..addOval(Rect.fromLTWH(right ? 0 : -w, -h * 0.1, w * 2, h * 1.2));
  }

  @override
  bool shouldReclip(_SideOval oldClipper) => oldClipper.right != right;
}

class _OnBlack extends StatelessWidget {
  const _OnBlack({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final a = Appearance.instance;
    final palette = AppPalette.derive(Colors.black, accent: a.palette.accent);
    final theme = Theme.of(context);
    return AppColorsScope(
      colors: AppColorsView(palette, 1, a.highContrast),
      child: Theme(
        data: theme.copyWith(
          brightness: Brightness.dark,
          textTheme: theme.textTheme.apply(bodyColor: palette.textPrimary, displayColor: palette.textPrimary),
          iconTheme: theme.iconTheme.copyWith(color: palette.textPrimary),
          sliderTheme: theme.sliderTheme.copyWith(
            thumbColor: palette.accent,
            inactiveTrackColor: palette.textPrimary.withValues(alpha: 0.3),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// A computer's Queue beside the picture: the Queue page in a navigator of its own, so it has no back button that
/// would close the view, and with no page history, which lies under this view.
class _QueuePanel extends StatelessWidget {
  const _QueuePanel({required this.shell});

  final ShellScope shell;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.of(context).elevated,
    child: Navigator(
      onGenerateRoute: (_) => PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => ShellScope(
          compact: false,
          width: 380,
          open: shell.open,
          openCollection: shell.openCollection,
          openQueue: shell.openQueue,
          openNowPlaying: shell.openNowPlaying,
          openLyrics: shell.openLyrics,
          openDownloads: shell.openDownloads,
          importFromYoutube: shell.importFromYoutube,
          addFiles: shell.addFiles,
          addFolder: shell.addFolder,
          child: const Material(type: MaterialType.transparency, child: QueuePage()),
        ),
      ),
    ),
  );
}

/// Dark at the top and the foot, under the controls, so white reads over a bright frame.
class _Shade extends StatelessWidget {
  const _Shade();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        // Strong enough for white text over a bright picture: the title above, the lyrics, seek bar and buttons below.
        colors: [
          Colors.black.withValues(alpha: 0.72),
          Colors.transparent,
          Colors.transparent,
          Colors.black.withValues(alpha: 0.7),
          Colors.black.withValues(alpha: 0.9),
        ],
        stops: const [0, 0.3, 0.4, 0.72, 1],
      ),
    ),
  );
}

Widget _playbackLyrics(Track track) => PlayerSelect<Track?>(
  select: (c) => c.currentTrack?.id == track.id ? c.currentAudioTrack : null,
  builder: (context, audio, _) =>
      _LyricsLine(key: ValueKey((track.id, audio?.id, audio?.uri)), track: track, audio: audio),
);

/// The line of synced lyrics being sung, over the video. Redrawn only when the line changes; position comes a few
/// times a second while playing and stops while paused ([PlayerController.positionUpdates]).
class _LyricsLine extends StatefulWidget {
  const _LyricsLine({super.key, required this.track, this.audio});

  final Track track;
  final Track? audio;

  @override
  State<_LyricsLine> createState() => _LyricsLineState();
}

class _LyricsLineState extends State<_LyricsLine> {
  List<LyricLine> _lines = const [];
  List<LineExtras>? _extras;
  bool _asked = false;
  int _generation = 0;
  int _index = -1;
  StreamSubscription<Duration>? _ticks;
  String? _for;

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_pronunciationChanged);
  }

  void _pronunciationChanged() {
    if (!mounted) return;
    setState(() {});
    _loadExtras();
  }

  void _loadExtras() {
    if (_asked ||
        !LyricsTranslation.romanize.value ||
        _lines.isEmpty ||
        !_lines.any((line) => LyricsTranslation.hasNonLatin(line.text))) {
      return;
    }
    _asked = true;
    final generation = _generation;
    // The same per-song cache as the lyrics page: never a translation request per frame or per sung line.
    LyricsTranslation.of(_lines.map((line) => line.text).toList()).then(
      (extras) {
        if (mounted && generation == _generation) setState(() => _extras = extras);
      },
      onError: (Object error) {
        if (!mounted || generation != _generation) return;
        _asked = false;
        debugPrint('Video pronunciation: $error');
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.couldntTranslateLyrics)));
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticks ??= PlayerScope.read(context).lyricsPosition().listen(_at);
    _load();
  }

  @override
  void didUpdateWidget(_LyricsLine old) {
    super.didUpdateWidget(old);
    _load();
  }

  void _load() {
    final track = widget.track;
    if (track.id == _for) return;
    _for = track.id;
    _generation++;
    _asked = false;
    _extras = null;
    _lines = widget.audio == null || widget.audio?.id == track.id
        ? LyricsService.loaded(track)?.lines ?? const []
        : const [];
    _index = -1;
    _at(PlayerScope.read(context).position);
    _loadExtras();
    LyricsService.forPlayback(track, widget.audio).then((l) {
      if (!mounted || _for != track.id) return;
      setState(() => _lines = l.lines);
      _at(PlayerScope.read(context).position);
      _loadExtras();
    }, onError: (Object e) => debugPrint('Lyrics over the video: $e'));
  }

  void _at(Duration position) {
    var i = -1;
    for (var n = 0; n < _lines.length && _lines[n].time <= position; n++) {
      i = n;
    }
    if (i != _index) setState(() => _index = i);
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_pronunciationChanged);
    _ticks?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final line = _index < 0 ? '' : _lines[_index].text;
    final pronunciation = LyricsTranslation.romanize.value && _index >= 0 && _index < (_extras?.length ?? 0)
        ? _extras![_index].romanized
        : null;
    return AnimatedSwitcher(
      // On a computer the next line comes at once: each 200 ms fade drew ~12 frames over the video's own surface, ~20 ms
      // of the Linux main thread each (Heavy's full screen was ~1% of the CPU with it). Phones keep the fade.
      duration: Host.isLinux || Host.isWindows || Host.isMacOS
          ? Duration.zero
          : LayoutPrefs.dur(const Duration(milliseconds: 320)),
      // The old line fades out in the first half, the new one in during the second: never two lines over each other.
      switchInCurve: const Interval(0.5, 1, curve: Curves.easeOut),
      switchOutCurve: const Interval(0.5, 1, curve: Curves.easeIn),
      child: Column(
        key: ValueKey((_for, _index)),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            line,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700, shadows: _lyricShadows),
          ),
          if (pronunciation != null && pronunciation.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              pronunciation,
              key: const ValueKey('video-lyrics-pronunciation'),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Colors.white70, shadows: _lyricShadows),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens [VideoFullView] when a phone showing the music video in Now Playing is turned sideways
/// ([VideoFullView.closeUpright]: turning it back closes it). Off with `RIFLAY_NO_VIDEO_ROTATE`.
class VideoRotateWatcher extends StatefulWidget {
  const VideoRotateWatcher({super.key, required this.track});

  final Track? track;

  @override
  State<VideoRotateWatcher> createState() => _VideoRotateWatcherState();
}

class _VideoRotateWatcherState extends State<VideoRotateWatcher> {
  Orientation? _was;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = MediaQuery.orientationOf(context);
    final turned = _was == Orientation.portrait && now == Orientation.landscape;
    _was = now;
    // Only from Now Playing itself: the full view's own turn (it locks landscape) reaches this page underneath too.
    if (!turned || DebugSwitches.noVideoRotate || !_isPhone(context)) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final mode = VideoMode.instance;
    if (!mode.on || mode.videoOf(widget.track) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) openVideoFullView(context, rotated: true);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Over a bright picture too: a tight dark edge and a wide soft glow.
const _lyricShadows = [
  Shadow(blurRadius: 3, color: Color(0xCC000000)),
  Shadow(blurRadius: 16, color: Color(0x99000000)),
];
