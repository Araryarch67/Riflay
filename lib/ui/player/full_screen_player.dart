import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../../models/track.dart';
import '../../services/appearance.dart';
import '../../services/audio_engine.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../pages/equalizer_page.dart';
import '../pages/lyrics_page.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/audio_visualizer.dart';
import '../widgets/marquee_text.dart';
import '../widgets/signal_path.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/video_mode.dart';
import 'now_playing_page.dart' show BlurredCover;
import 'expanded_modes.dart';
import 'lyric_code_mode.dart' show CodeColors;
import 'player_common.dart';
import 'player_glass.dart';
import 'player_parts.dart';
import '../../services/language.dart';
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

/// Desktop expanded player: the cover art (and lyrics beside it, if asked)
/// fills the space above the player bar, inside the window (under the title
/// bar) or with the window full screen (Esc, F11 or the bar's buttons leave).
final fullScreenPlayer = ValueNotifier<bool>(false);

/// Whether the window fills the screen too.
final windowFullScreen = ValueNotifier<bool>(false);

/// What sits beside the cover in the expanded player.
enum ExpandedPanel { none, lyrics, equalizer }

/// The panel beside the cover in the expanded player.
final expandedPlayerPanel = ValueNotifier<ExpandedPanel>(ExpandedPanel.none);

/// Shows [panel] beside the cover, or closes it when it is the one already open.
void toggleExpandedPanel(ExpandedPanel panel) =>
    expandedPlayerPanel.value = expandedPlayerPanel.value == panel ? ExpandedPanel.none : panel;

/// Expanded player with the window full screen, or neither.
Future<void> setFullScreenPlayer(bool on) => showExpandedPlayer(on, fullScreen: on);

/// Opens or closes the expanded player; [fullScreen] makes the window fill the screen as well.
Future<void> showExpandedPlayer(bool on, {bool fullScreen = false}) async {
  fullScreenPlayer.value = on;
  final full = on && fullScreen;
  if (windowFullScreen.value == full) return;
  windowFullScreen.value = full;
  try {
    await windowManager.setFullScreen(full);
  } catch (e) {
    debugPrint('Full screen: $e'); // the view still works inside the window
  }
}

class FullScreenPlayer extends StatefulWidget {
  const FullScreenPlayer({super.key});

  @override
  State<FullScreenPlayer> createState() => _FullScreenPlayerState();
}

class _FullScreenPlayerState extends State<FullScreenPlayer> {
  bool _hint = true;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _hintTimer = Timer(const Duration(seconds: 3), () => setState(() => _hint = false));
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  /// The cover with the title and what's next under it, sized to [box].
  Widget _cover(BuildContext context, Track track, Track? next, BoxConstraints box, {required double widthShare}) {
    final text = Theme.of(context).textTheme;

    final hasVideo = VideoMode.instance.videoOf(track) != null;
    // The expanded player is always the Classic layout, whatever the player parts are set to.
    final share = widthShare;
    // Room for the title lines and "Next" under the cover (and the Song / Video switch above it).
    final art = math.min(box.maxHeight - 150 - (hasVideo ? 44 : 0), box.maxWidth * share).clamp(120.0, 900.0);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VideoModeSwitch(track: track, expandable: true),
          SizedBox.square(
            dimension: art,
            child: NowPlayingCover(
              child: DecoratedBox(
                // The video is wider than the square: a square shadow would show around it.
                decoration: const BoxDecoration(),
                child: TrackVisual(
                  track: track,
                  cover: AudioVisualizer(
                    radialOnly: true,
                    child: TrackSwitcher(
                      trackId: track.id,
                      slide: false,
                      child: Artwork(
                        key: ValueKey(track.id),
                        track: LayoutPrefs.instance.playerCover == PlayerCover.logo ? null : track,
                        radius: 12,
                        keepsGrain: AudioVisualizer.coverKeepsGrain,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: math.min(math.max(art, 420), box.maxWidth * share),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarqueeText(
                        track.title,
                        style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
                      ),
                      const SizedBox(height: 4),
                      ArtistLinks(
                        track: track,
                        suffix: next == null ? '' : '   ·   Next: ${next.title}',
                        style: text.bodyLarge?.copyWith(color: AppColors.textSecondary),
                      ),
                      // The file's type, its quality and the bitrate as it plays.
                      if (LayoutPrefs.instance.showQualityBadge) ...[
                        const SizedBox(height: 6),
                        Transform.translate(offset: const Offset(-6, 0), child: const QualityBadge()),
                      ],
                    ],
                  ),
                ),
                ...desktopTitleActions(context, track, classic: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The song, what is next and where it plays from: not each play / pause or buffering.
    return PlayerSelect<({Track? track, Track? next, String? from})>(
      select: (c) => (track: c.currentTrack, next: c.nextTrack, from: c.playingFrom),
      builder: (context, now, _) => _screen(context, now.track, now.next, now.from),
    );
  }

  Widget _screen(BuildContext context, Track? track, Track? next, String? from) {
    final text = Theme.of(context).textTheme;
    return AccentBuilder(
      morph: true,
      track: track,
      builder: (context, accent) => CallbackShortcuts(
        // 1-9 and 0 pick the mode, as the mode menu lists them.
        bindings: {
          for (final m in ExpandedMode.offered)
            if (m.digit case final digit?)
              SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + digit)): () =>
                  expandedMode.value = m,
        },
        child: Focus(
          autofocus: true,
          child: PlayerGlassBackdrop(
            color: AppColors.sink(accent, 0.75),
            child: AnimatedContainer(
              duration: LayoutPrefs.dur(const Duration(milliseconds: 500)),
              color: AppColors.sink(accent, 0.75),
              child: Stack(
                children: [
                  // Music video: the blurred cover first, the video over it once it plays, then a dimming for the text.
                  // Card Deck mode always shows the track's MV as its ambient background whenever available.
                  // Lightweight keeps the plain colour.
                  Positioned.fill(
                    child: ValueListenableBuilder<ExpandedMode>(
                      valueListenable: expandedMode,
                      builder: (context, mode, _) {
                        if (mode == ExpandedMode.stage && track != null) return _StageBackground(track: track);
                        if (mode == ExpandedMode.code) return ColoredBox(color: CodeColors.of(accent).background);
                        if (LayoutPrefs.lightweight) return const SizedBox.shrink();
                        final isVideoBg = Appearance.instance.nowPlaying == NowPlayingBackground.video;
                        final isDeck = mode == ExpandedMode.deck;
                        if (!isVideoBg && !isDeck) return const SizedBox.shrink();
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            if (isVideoBg && track != null && LayoutPrefs.instance.playerCover != PlayerCover.logo)
                              _UnlessVideo(
                                track: track,
                                child: RepaintBoundary(child: BlurredCover(track: track)),
                              ),
                            VideoBackground(track: track),
                            ListenableBuilder(
                              listenable: VideoMode.instance,
                              builder: (context, _) {
                                if (!isVideoBg && !VideoMode.instance.coversBackground(track)) {
                                  return const SizedBox.shrink();
                                }
                                return IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          AppColors.solidBackground.withValues(alpha: 0.55),
                                          AppColors.solidBackground.withValues(alpha: 0.82),
                                          AppColors.solidBackground,
                                        ],
                                        stops: const [0, 0.6, 1],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  Padding(
                    // Top: the title bar that slides in over the window; the picture behind still fills it.
                    padding: EdgeInsets.only(
                      top: MediaQuery.paddingOf(context).top,
                      bottom: MediaQuery.paddingOf(context).bottom,
                    ),
                    child: Column(
                      children: [
                        _StageChrome(
                          padding: const EdgeInsets.fromLTRB(32, 20, 20, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: PlayerFromLabel(from: from, album: track?.album, classic: true),
                              ),
                              const ExpandedModeButton(),
                              const SizedBox(width: 4),
                              // Queue, volume etc. are in the player bar right below.
                              // Always there (but in the Lyrics mode), even with nothing playing: Lyrics is never hidden.
                              ValueListenableBuilder(
                                valueListenable: expandedMode,
                                builder: (context, mode, _) =>
                                    const {ExpandedMode.lyrics, ExpandedMode.stage, ExpandedMode.code}.contains(mode)
                                    ? const SizedBox.shrink()
                                    : _PanelButtons(hasTrack: track != null),
                              ),
                              const SizedBox(width: 4),
                              ValueListenableBuilder(
                                valueListenable: windowFullScreen,
                                builder: (context, full, _) => IconButton(
                                  tooltip: full ? tr.exitFullScreen : tr.closeExpandedPlayer,
                                  onPressed: () => showExpandedPlayer(false),
                                  icon: AppIcon(full ? Icons.fullscreen_exit_rounded : Icons.close_fullscreen_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: track == null
                              ? Center(child: Text(tr.nothingIsPlaying, style: text.titleMedium))
                              : ListenableBuilder(
                                  // The Song / Video switch and the room it takes.
                                  listenable: Listenable.merge([
                                    expandedPlayerPanel,
                                    expandedMode,
                                    VideoMode.instance,
                                    LayoutPrefs.instance,
                                  ]),
                                  builder: (context, _) => LayoutBuilder(
                                    builder: (context, box) {
                                      // The mode (the cover, or another filling the space), with Lyrics or the equalizer beside it in every
                                      // mode but Lyrics itself.
                                      final mode = expandedMode.value;
                                      Widget main(BoxConstraints room, {required bool beside}) {
                                        final content = KeyedSubtree(
                                          key: ValueKey(mode),
                                          child: mode == ExpandedMode.cover
                                              ? _cover(context, track, next, room, widthShare: beside ? 0.8 : 0.5)
                                              : expandedModeView(mode, track, accent: accent),
                                        );
                                        return AnimatedSwitcher(
                                          duration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder: (child, anim) => FadeTransition(
                                            opacity: anim,
                                            child: ScaleTransition(
                                              scale: anim.drive(Tween<double>(begin: 0.95, end: 1.0)),
                                              child: child,
                                            ),
                                          ),
                                          child: content,
                                        );
                                      }

                                      final panel =
                                          mode == ExpandedMode.lyrics ||
                                              mode == ExpandedMode.kinetic ||
                                              mode == ExpandedMode.stage ||
                                              mode == ExpandedMode.code ||
                                              (mode == ExpandedMode.deck &&
                                                  expandedPlayerPanel.value == ExpandedPanel.lyrics)
                                          ? ExpandedPanel.none
                                          : expandedPlayerPanel.value;
                                      if (panel == ExpandedPanel.none) return main(box, beside: false);
                                      final side = panel == ExpandedPanel.lyrics
                                          ? Padding(
                                              padding: const EdgeInsets.only(top: 8),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                                children: [
                                                  Align(
                                                    alignment: Alignment.centerRight,
                                                    child: Padding(
                                                      padding: const EdgeInsets.only(right: 20),
                                                      child: LyricsExtrasButtons(key: ValueKey(track.id), track: track),
                                                    ),
                                                  ),
                                                  Expanded(child: LyricsView(track: track)),
                                                ],
                                              ),
                                            )
                                          // Scrolls when the bands and presets don't fit the height.
                                          : SmoothWheel(
                                              builder: (_, wheel) => SingleChildScrollView(
                                                controller: wheel,
                                                padding: EdgeInsets.only(top: 8, bottom: 16),
                                                child: EqualizerPanel(pad: 20),
                                              ),
                                            );
                                      // Too narrow for both: the panel alone.
                                      if (box.maxWidth < 900) return side;
                                      return Row(
                                        children: [
                                          Expanded(
                                            flex: 5,
                                            child: LayoutBuilder(builder: (context, half) => main(half, beside: true)),
                                          ),
                                          Expanded(flex: 6, child: side),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                        ),
                        // The strip under the song, but not under the modes that are the music's motion or a clock.
                        if (track != null)
                          ValueListenableBuilder(
                            valueListenable: expandedMode,
                            builder: (context, mode, _) => mode == ExpandedMode.code
                                // Its last line is the window's, as in a terminal.
                                ? const SizedBox.shrink()
                                : const {
                                    ExpandedMode.visualizer,
                                    ExpandedMode.hifi,
                                    ExpandedMode.ambient,
                                    ExpandedMode.deck,
                                    ExpandedMode.kinetic,
                                    ExpandedMode.stage,
                                  }.contains(mode)
                                ? const SizedBox(height: 16)
                                : const Padding(
                                    padding: EdgeInsets.fromLTRB(32, 8, 32, 16),
                                    child: AudioVisualizer(linearOnly: true),
                                  ),
                          ),
                      ],
                    ),
                  ),
                  // Tells first-timers how to get out, then fades away.
                  Positioned(
                    top: 20,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: _hint && windowFullScreen.value ? 1 : 0,
                          duration: const Duration(milliseconds: 400),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(color: AppColors.menu, borderRadius: BorderRadius.circular(8)),
                            child: Text(tr.pressEscToExit, style: text.bodyMedium),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The expanded player's top row. The Lyric stage and Lyric code show only the words: there it fades out until the pointer moves;
/// it keeps its place and its buttons, for the keyboard and screen readers.
class _StageChrome extends StatefulWidget {
  const _StageChrome({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  State<_StageChrome> createState() => _StageChromeState();
}

class _StageChromeState extends State<_StageChrome> {
  Timer? _idle;
  bool _shown = true;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    expandedMode.addListener(_wake);
    _wake();
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerHoverEvent || event is PointerDownEvent) _wake();
  }

  void _wake() {
    _idle?.cancel();
    if (!_shown) setState(() => _shown = true);
    if (!const {ExpandedMode.stage, ExpandedMode.code}.contains(expandedMode.value)) return;
    _idle = Timer(const Duration(milliseconds: 2500), () => setState(() => _shown = false));
  }

  @override
  void dispose() {
    _idle?.cancel();
    expandedMode.removeListener(_wake);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _shown ? 1 : 0,
    alwaysIncludeSemantics: true,
    duration: LayoutPrefs.dur(const Duration(milliseconds: 400)),
    child: Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (focused) _wake();
      },
      child: Padding(padding: widget.padding, child: widget.child),
    ),
  );
}

/// Lyrics and Equalizer: a toggle pair for the panel beside the cover.
class _PanelButtons extends StatelessWidget {
  const _PanelButtons({required this.hasTrack});

  final bool hasTrack;

  @override
  Widget build(BuildContext context) {
    final audio = PlayerScope.read(context).audio;
    return ListenableBuilder(
      listenable: Listenable.merge([expandedPlayerPanel, audio]),
      builder: (context, _) {
        final panel = expandedPlayerPanel.value;
        final lyrics = panel == ExpandedPanel.lyrics, eq = panel == ExpandedPanel.equalizer;
        return _PanelSwitch(
          selected: lyrics ? 0 : (eq ? 1 : null),
          segments: [
            (
              icon: Icons.lyrics_outlined,
              tooltip: lyrics ? tr.hideLyrics : tr.lyrics,
              onPressed: hasTrack || lyrics ? () => toggleExpandedPanel(ExpandedPanel.lyrics) : null,
            ),
            (
              icon: Icons.equalizer_rounded,
              tooltip: eq ? tr.hideEqualizer : tr.equalizer,
              // Like the equalizer's own switch: nothing to turn on in bit-perfect mode or without the engine.
              // An open panel can always be closed.
              onPressed: eq || ((AudioEngine.supported || AudioEngine.webEffects) && !audio.bitPerfect)
                  ? () => toggleExpandedPanel(ExpandedPanel.equalizer)
                  : null,
            ),
          ],
        );
      },
    );
  }
}

/// A capsule of on / off switches, at most one on: a pill slides behind the one that is on, and tapping it
/// again turns it off. Like a light switch rather than a row of buttons.
class _PanelSwitch extends StatelessWidget {
  const _PanelSwitch({required this.selected, required this.segments});

  /// The segment that is on, or null.
  final int? selected;
  final List<({IconData icon, String tooltip, VoidCallback? onPressed})> segments;

  static const _width = 44.0, _height = 34.0, _pad = 3.0;

  @override
  Widget build(BuildContext context) {
    final on = selected;
    final duration = LayoutPrefs.dur(const Duration(milliseconds: 220));
    // Liquid glass under a Liquid preset's glass controls, like the phone's capsules; the thumb stays solid.
    final glass = LayoutPrefs.instance.playerGlassControls;
    final capsule = Container(
      padding: const EdgeInsets.all(_pad),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: glass ? Colors.transparent : AppColors.textPrimary.withValues(alpha: 0.1),
      ),
      child: SizedBox(
        width: _width * segments.length,
        height: _height,
        child: Stack(
          children: [
            // The thumb: stays where it was when everything is off, and fades out.
            AnimatedPositioned(
              duration: duration,
              curve: Curves.easeOutCubic,
              left: _width * (on ?? 0),
              top: 0,
              bottom: 0,
              width: _width,
              child: AnimatedOpacity(
                duration: duration,
                opacity: on == null ? 0 : 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(shape: const StadiumBorder(), color: AppColors.textPrimary),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < segments.length; i++)
                  Tooltip(
                    message: segments[i].tooltip,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: segments[i].onPressed,
                      child: SizedBox(
                        width: _width,
                        height: _height,
                        child: AppIcon(
                          segments[i].icon,
                          size: 20,
                          color: i == on
                              ? AppColors.solidBackground
                              : segments[i].onPressed == null
                              ? AppColors.textMuted
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return PlayerGlassSurface(radius: _height / 2 + _pad, child: capsule);
  }
}

/// Behind the Lyric stage: the song's music video when it plays, else its cover, as dark as white words
/// need.
class _StageBackground extends StatelessWidget {
  const _StageBackground({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _UnlessVideo(
        track: track,
        child: Artwork(track: track, radius: 0, keepsGrain: true),
      ),
      if (!LayoutPrefs.lightweight) VideoBackground(track: track),
      const IgnorePointer(child: ColoredBox(color: Color(0x73000000))),
    ],
  );
}

/// [child], until the background music video of [track] plays over it.
class _UnlessVideo extends StatelessWidget {
  const _UnlessVideo({required this.track, required this.child});

  final Track? track;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: VideoMode.instance,
    builder: (context, child) => VideoMode.instance.coversBackground(track) ? const SizedBox.shrink() : child!,
    child: child,
  );
}
