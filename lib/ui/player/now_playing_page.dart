import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/appearance.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/metadata.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/faded_cover.dart';
import '../widgets/wavy_seek_track.dart';
import '../widgets/about_music_card.dart';
import '../widgets/audio_visualizer.dart';
import '../widgets/marquee_text.dart';
import '../widgets/signal_path.dart';
import '../widgets/stats_for_nerds.dart';
import '../widgets/soft_video.dart';
import '../widgets/video_mode.dart';
import '../ytmusic_edit.dart';
import 'more_sheet.dart';
import 'player_common.dart' show ArtistLinks;
import 'player_glass.dart';
import 'player_parts.dart';
import 'expanded_modes.dart' show CassetteDeck, CdDiscDeck, DeskClock, PolaroidFrame, VinylDeck;
import 'arc_wave_player.dart';
import 'modern_vinyl_player.dart';
import 'player_styles_page.dart';
import 'video_full_view.dart';
import '../widgets/app_icon.dart';

/// The name of Now Playing's route, so a page above it can tell whether it is underneath.
const nowPlayingRouteName = 'now-playing';

/// The phone player is on screen: the island then leaves the sung line to it.
final phonePlayerOpen = ValueNotifier<bool>(false);

/// Full-screen player on phones. Swipe down or tap the chevron to close.
///
/// On its face: the cover (or the video), title and artist, like, the
/// progress line and shuffle / previous / play / next / repeat, with Lyrics,
/// Queue and ⋯ More. The sleep timer, Play on a device, Listen together,
/// Song / Video, Download, Add to playlist, the equalizer, Signal path and
/// Detail stats are in the ⋯ sheet ([showPlayerMore]).
class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key, this.onDragUpdate, this.onDragEnd, this.onDragCancel});

  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;
  final GestureDragCancelCallback? onDragCancel;

  @override
  Widget build(BuildContext context) {
    // The song and where it plays from; play state lives in the controls.
    return PlayerSelect<({Track? track, String? from})>(
      select: (c) => (track: c.currentTrack, from: c.playingFrom),
      builder: (context, now, _) => BackdropGroup(child: _page(context, now.track, now.from)),
    );
  }

  Widget _page(BuildContext context, Track? track, String? from) {
    final a = Appearance.instance;
    final size = MediaQuery.sizeOf(context);
    final sideways = size.width > size.height && size.height < 480;
    final darkArtwork = LayoutPrefs.instance.playerCover == PlayerCover.background && track != null && !sideways;
    // Full-bleed artwork is already darkened for white foreground content.
    if ((!darkArtwork && a.nowPlaying != NowPlayingBackground.black) || !a.palette.light) {
      return _surface(context, track, from);
    }
    final palette = AppPalette.derive(Colors.black, accent: a.palette.accent);
    final theme = Theme.of(context);
    return AppColorsScope(
      colors: AppColorsView(palette, 1, a.highContrast),
      child: Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(bodyColor: palette.textPrimary, displayColor: palette.textPrimary),
          sliderTheme: theme.sliderTheme.copyWith(
            thumbColor: palette.accent,
            inactiveTrackColor: palette.textPrimary.withValues(alpha: 0.3),
          ),
        ),
        child: Builder(builder: (context) => _surface(context, track, from)),
      ),
    );
  }

  Widget _surface(BuildContext context, Track? track, String? from) {
    final text = Theme.of(context).textTheme;
    final chosen = Appearance.instance.nowPlaying;
    // Music video lies over the blurred cover (Lightweight: the plain colour).
    final useLogo = LayoutPrefs.instance.playerCover == PlayerCover.logo;
    final look = useLogo && chosen == NowPlayingBackground.blurredCover
        ? NowPlayingBackground.color
        : chosen.effective(lightweight: LayoutPrefs.lightweight);
    // Cover: Background is the whole page: sharp at the top, soft below, instead of any background.
    // Not on a phone held sideways: its layout puts the cover (or the music video) beside the controls, and a
    // video behind the page as well showed the video twice.
    final size = MediaQuery.sizeOf(context);
    final sideways = size.width > size.height && size.height < 480;
    final coverPage = LayoutPrefs.instance.playerCover == PlayerCover.background && track != null && !sideways;
    final colors = AppColors.of(context);
    return AccentBuilder(
      morph: true,
      track: track,
      builder: (context, accent) => PlayerGlassBackdrop(
        color: look == NowPlayingBackground.black
            ? Colors.black
            : colors.light
            ? colors.solidBackground
            : Color.lerp(accent, Colors.black, coverPage ? 0.38 : 0.20)!,
        child: GestureDetector(
          // Holding the player opens Styles, the presets side by side.
          onLongPress: () => openPlayerStyles(context),
          onVerticalDragUpdate: onDragUpdate,
          onVerticalDragCancel: onDragCancel,
          onVerticalDragEnd:
              onDragEnd ??
              (d) {
                if ((d.primaryVelocity ?? 0) > 400) Navigator.of(context).pop();
              },
          child: Scaffold(
            backgroundColor: colors.background,
            // Editorial curved-arc & modern vinyl full-bleed player modes.
            body: LayoutPrefs.instance.playerCover == PlayerCover.arcWave && !sideways
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      VideoRotateWatcher(track: track),
                      ArcWavePlayer(track: track, accent: accent),
                    ],
                  )
                : LayoutPrefs.instance.playerCover == PlayerCover.vinyl && !sideways
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      VideoRotateWatcher(track: track),
                      ModernVinylPlayer(track: track, accent: accent),
                    ],
                  )
                : Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (e) {
                      if (e.localPosition.dy < MediaQuery.sizeOf(context).height / 2) _AutoHideState.reveal.value++;
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Turned sideways with the music video showing: it opens full screen.
                        VideoRotateWatcher(track: track),
                        if (coverPage) Positioned.fill(child: FadedCover(track: track, darken: 0.65, blurStart: 0.42)),
                        // Cover: Background: a song that has a music video plays it over the cover, soft under the title and the
                        // controls (as the baked cover is), with a dark gradient to keep them readable. Songs without one keep
                        // the baked cover. Not in Lightweight.
                        if (coverPage && !LayoutPrefs.lightweight) ...[
                          Positioned.fill(child: VideoBackground(track: track)),
                          // Frosted under the title and the controls: the video is only a soft glow there, never in the way.
                          Positioned.fill(child: SoftVideo(track: track, shrink: 28, from: 0.38)),
                          Positioned.fill(
                            child: ListenableBuilder(
                              listenable: VideoMode.instance,
                              builder: (context, _) => VideoMode.instance.coversBackground(track)
                                  ? IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.black.withValues(alpha: 0.35),
                                              Colors.transparent,
                                              Colors.black.withValues(alpha: 0.55),
                                              Colors.black.withValues(alpha: 0.8),
                                            ],
                                            stops: const [0, 0.2, 0.5, 1],
                                          ),
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ],
                        // Not drawn under a playing music video, which covers it.
                        if (!coverPage &&
                            look == NowPlayingBackground.blurredCover &&
                            track != null &&
                            !LayoutPrefs.lightweight)
                          ListenableBuilder(
                            listenable: VideoMode.instance,
                            builder: (context, child) =>
                                VideoMode.instance.coversBackground(track) ? const SizedBox.shrink() : child!,
                            child: RepaintBoundary(child: BlurredCover(track: track)),
                          ),
                        if (!coverPage && chosen == NowPlayingBackground.video && look != NowPlayingBackground.color)
                          Positioned.fill(child: VideoBackground(track: track)),
                        AnimatedContainer(
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 500)),
                          decoration: coverPage
                              ? const BoxDecoration()
                              : BoxDecoration(
                                  color: look == NowPlayingBackground.black ? Colors.black : null,
                                  gradient: switch (look) {
                                    NowPlayingBackground.color => LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        AppColors.sink(accent, 0.55),
                                        AppColors.sink(accent, 0.85),
                                        AppColors.solidBackground,
                                      ],
                                      stops: const [0, 0.6, 1],
                                    ),
                                    // Darkens the blurred cover towards the controls, so text stays readable.
                                    NowPlayingBackground.blurredCover => LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        // A moving picture needs more dimming than a still blur to keep the text readable.
                                        AppColors.solidBackground.withValues(
                                          alpha: chosen == NowPlayingBackground.video ? 0.55 : 0.4,
                                        ),
                                        AppColors.solidBackground.withValues(
                                          alpha: chosen == NowPlayingBackground.video ? 0.82 : 0.75,
                                        ),
                                        AppColors.solidBackground,
                                      ],
                                      stops: [0, 0.6, 1],
                                    ),
                                    _ => null,
                                  },
                                ),
                          // Over a picture, the text gets a soft shadow to stay readable on a bright cover.
                          child: OverPicture(
                            enabled:
                                coverPage ||
                                look == NowPlayingBackground.blurredCover ||
                                chosen == NowPlayingBackground.video,
                            child: SafeArea(
                              child: ListenableBuilder(
                                listenable: VideoMode.instance,
                                builder: (context, _) => LayoutBuilder(
                                  builder: (context, constraints) {
                                    final showsVideo =
                                        VideoMode.instance.videoOf(track) != null && VideoMode.instance.on;
                                    // Leave room for the controls; never let the cover push them off-screen.
                                    // On very short windows the cover (then the quality badge) makes way.
                                    final showBadge =
                                        constraints.maxHeight >= 480 && LayoutPrefs.instance.showQualityBadge;
                                    final badgeBelowArtist =
                                        showBadge &&
                                        LayoutPrefs.instance.qualityBadgePlace == QualityBadgePlace.underArtist;
                                    final seekBar = SeekBar(
                                      phonePlayer: true,
                                      middle: showBadge && !badgeBelowArtist
                                          ? const QualityBadge(onDark: true, alignment: Alignment.center)
                                          : null,
                                    );
                                    final largeCover = LayoutPrefs.instance.phoneCover == PhoneCoverSize.large;
                                    final showStrip =
                                        track != null &&
                                        LayoutPrefs.instance.visualizerEnabled &&
                                        // With the video in the cover's place a radial style draws in the strip instead.
                                        (!LayoutPrefs.instance.visualizerStyle.radial || showsVideo) &&
                                        LayoutPrefs.moves &&
                                        !MediaQuery.disableAnimationsOf(context);
                                    final stripHeight = !showStrip
                                        ? 0.0
                                        : constraints.maxHeight >= 560
                                        ? 88.0
                                        : showsVideo && constraints.maxHeight >= 500
                                        ? 44.0
                                        : 0.0;
                                    // A phone held sideways: the cover goes beside the controls.
                                    final sideways =
                                        constraints.maxWidth > constraints.maxHeight && constraints.maxHeight < 480;
                                    Widget topBarFor({required bool more}) => Row(
                                      children: [
                                        if (LayoutPrefs.instance.classicPlayerStyle ||
                                            LayoutPrefs.instance.showPlayerClose)
                                          IconButton(
                                            tooltip: tr.close,
                                            color: AppColors.of(context).textPrimary,
                                            onPressed: () => Navigator.of(context).pop(),
                                            icon: const AppIcon(Icons.keyboard_arrow_down_rounded, size: 30),
                                          )
                                        else
                                          const SizedBox(width: 48),
                                        Expanded(
                                          child: Column(
                                            children: [
                                              Text(
                                                tr.playingFromCaps,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.labelSmall?.copyWith(
                                                  letterSpacing: 1.2,
                                                  color: AppColors.of(context).textSecondary,
                                                ),
                                              ),
                                              Text(
                                                from ?? tr.yourLibrarySource,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (more) const _MoreButton() else const SizedBox(width: 48),
                                      ],
                                    );
                                    final topBar = topBarFor(more: true);
                                    Widget coverArt(double size, {double radius = 8}) => NowPlayingCover(
                                      child: Hero(
                                        tag: 'now-playing-art',
                                        child: DecoratedBox(
                                          // The video is wider than the square: a square shadow would show around it.
                                          decoration: const BoxDecoration(),
                                          child: TrackVisual(
                                            track: track,
                                            cover: SizedBox.square(
                                              dimension: size,
                                              child: AudioVisualizer(
                                                child: Artwork(
                                                  track: useLogo ? null : track,
                                                  size: size,
                                                  radius: radius,
                                                  keepsGrain: AudioVisualizer.coverKeepsGrain,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                    // Cover: Vinyl and Clock put a turning record (its arm beside it) or a desk clock in the
                                    // cover's square, in every layout.
                                    Widget cover(double size, {double radius = 8}) =>
                                        switch (LayoutPrefs.instance.playerCover) {
                                          PlayerCover.vinyl => SizedBox.square(
                                            dimension: size,
                                            child: Center(
                                              child: VinylDeck(track: track, size: size / VinylDeck.armRoom),
                                            ),
                                          ),
                                          PlayerCover.cassette => SizedBox.square(
                                            dimension: size,
                                            child: Center(
                                              child: CassetteDeck(track: track, size: size),
                                            ),
                                          ),
                                          PlayerCover.cd => SizedBox.square(
                                            dimension: size,
                                            child: Center(
                                              child: CdDiscDeck(track: track, size: size),
                                            ),
                                          ),
                                          PlayerCover.polaroid => SizedBox.square(
                                            dimension: size,
                                            child: Center(
                                              child: PolaroidFrame(track: track, size: size),
                                            ),
                                          ),
                                          PlayerCover.clock => SizedBox.square(
                                            dimension: size,
                                            child: Center(child: DeskClock(size: size * 0.42)),
                                          ),
                                          _ => coverArt(size, radius: radius),
                                        };
                                    final info = Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              MarqueeText(
                                                track?.title ?? tr.nothingPlaying,
                                                style: text.headlineSmall?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.5,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              if (track != null)
                                                ArtistLinks(
                                                  track: track,
                                                  style: text.titleMedium?.copyWith(
                                                    color: AppColors.of(context).textSecondary,
                                                  ),
                                                ),
                                              if (badgeBelowArtist) ...[
                                                const SizedBox(height: 8),
                                                const QualityBadge(onDark: true),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (track != null)
                                          LikeButton(track: track, size: 28, color: AppColors.of(context).textPrimary),
                                      ],
                                    );
                                    if (sideways) {
                                      // A music video is 16:9: its box takes the height and up to 58% of the width, so the
                                      // controls keep the rest. The square cover stays square.
                                      final wide = showsVideo;
                                      final art = wide
                                          ? math.min(constraints.maxHeight - 32, constraints.maxWidth * 0.58 * 9 / 16)
                                          : math.min(constraints.maxHeight - 32, constraints.maxWidth * 0.4);
                                      final artWidth = wide ? art * 16 / 9 : art;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 24),
                                        child: Row(
                                          children: [
                                            if (art >= 96) ...[
                                              // A video has its own aspect ratio: in an unconstrained Row it otherwise
                                              // grows to the full viewport height and squeezes the controls into a sliver.
                                              SizedBox(
                                                width: artWidth,
                                                height: art,
                                                child: Center(child: cover(art)),
                                              ),
                                              const SizedBox(width: 32),
                                            ],
                                            Expanded(
                                              child: Column(
                                                children: [
                                                  topBar,
                                                  const Spacer(),
                                                  if (showsVideo && showStrip && constraints.maxHeight >= 350)
                                                    const AudioVisualizer(linearOnly: true, height: 36),
                                                  info,
                                                  const SizedBox(height: 8),
                                                  seekBar,
                                                  const TransportControls(large: true),
                                                  const _SecondaryRow(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                    if (!LayoutPrefs.instance.classicPlayerFace) {
                                      return ComposedNowPlaying(
                                        track: track,
                                        from: from,
                                        accent: accent,
                                        cover: cover,
                                        classicTopBar: topBarFor,
                                        showBadge: showBadge,
                                        strip: stripHeight > 0,
                                      );
                                    }
                                    // Nothing Flutter draws shows over a native video (Windows/Linux): the Song / Video
                                    // switch and the top bar's tooltips get a row of their own above it.
                                    final switchRow =
                                        showsVideo && VideoMode.native && LayoutPrefs.instance.showVideoSwitch
                                        ? nativeVideoSwitchRow
                                        : 0.0;
                                    final volumeRowH = LayoutPrefs.instance.showVolumeRow ? playerVolumeRowHeight : 0.0;
                                    final art =
                                        (largeCover
                                            ? math.min(
                                                constraints.maxWidth - 24,
                                                constraints.maxHeight -
                                                    (badgeBelowArtist
                                                        ? 364
                                                        : showBadge
                                                        ? 344
                                                        : 328) -
                                                    volumeRowH -
                                                    stripHeight,
                                              )
                                            : math.min(
                                                constraints.maxWidth - 48,
                                                constraints.maxHeight -
                                                    (badgeBelowArtist
                                                        ? 400
                                                        : showBadge
                                                        ? 380
                                                        : 364) -
                                                    volumeRowH -
                                                    stripHeight,
                                              )) -
                                        switchRow;
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 24),
                                      child: Column(
                                        children: [
                                          topBar,
                                          SizedBox(height: switchRow),
                                          const Spacer(),
                                          // The large cover runs 12 px into the page's margin on each side.
                                          if (art >= 96)
                                            largeCover
                                                ? SizedBox(
                                                    height: art,
                                                    child: OverflowBox(maxWidth: art, child: cover(art)),
                                                  )
                                                // As tall as the cover: the music video is 16:9 and, unbounded in the
                                                // Column, took the full width's height and pushed the controls off a
                                                // wide window.
                                                : SizedBox(height: art, child: cover(art)),
                                          const Spacer(),
                                          if (stripHeight > 0) ...[
                                            AudioVisualizer(linearOnly: true, height: stripHeight - 8),
                                            const SizedBox(height: 8),
                                          ],
                                          info,
                                          const SizedBox(height: 16),
                                          seekBar,
                                          const SizedBox(height: 8),
                                          const TransportControls(large: true),
                                          const SizedBox(height: 4),
                                          const _SecondaryRow(),
                                          if (LayoutPrefs.instance.showVolumeRow) const PlayerVolumeRow(),
                                          const SizedBox(height: 8),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Song / Video at the top, over every layout (classic, the composed presets, sideways): one tap to switch,
                        // without opening ⋯. Only for a song with a music video (the switch draws nothing otherwise).
                        if (track != null && LayoutPrefs.instance.showVideoSwitch)
                          Positioned(
                            // Sideways: above the cover, over the left part of the page it takes (up to 58%), not over the
                            // middle of the video or the controls.
                            top: MediaQuery.paddingOf(context).top + (sideways ? 12 : 60),
                            left: 0,
                            right: sideways ? size.width * 0.42 : 0,
                            child: Center(
                              child: _AutoHide(
                                track: track,
                                child: VideoModeSwitch(track: track, onDark: true),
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

/// Shows [child] (the Song / Video switch) for a few seconds, then fades it so the cover reads clearly. Back on a
/// new song, a switch of Song / Video, or a touch on the top half of the page ([reveal]).
class _AutoHide extends StatefulWidget {
  const _AutoHide({required this.track, required this.child});

  final Track track;
  final Widget child;

  @override
  State<_AutoHide> createState() => _AutoHideState();
}

class _AutoHideState extends State<_AutoHide> {
  /// Bumped by a touch on the cover.
  static final reveal = ValueNotifier(0);

  static const _shownFor = Duration(seconds: 3);

  bool _shown = true;
  Timer? _timer;
  bool? _wasOn;

  @override
  void initState() {
    super.initState();
    reveal.addListener(_show);
    VideoMode.instance.addListener(_modeChanged);
    _wasOn = VideoMode.instance.on;
    _show();
  }

  @override
  void didUpdateWidget(_AutoHide old) {
    super.didUpdateWidget(old);
    if (old.track.id != widget.track.id) _show();
  }

  /// Picking Song or Video keeps it up a little longer: the eye is on it.
  void _modeChanged() {
    final on = VideoMode.instance.on;
    if (on == _wasOn) return;
    _wasOn = on;
    _show();
  }

  void _show() {
    _timer?.cancel();
    if (!_shown && mounted) setState(() => _shown = true);
    _timer = Timer(_shownFor, () {
      if (mounted) setState(() => _shown = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    reveal.removeListener(_show);
    VideoMode.instance.removeListener(_modeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !_shown,
    child: AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: LayoutPrefs.dur(const Duration(milliseconds: 300)),
      child: widget.child,
    ),
  );
}

/// ⋯ More: lit while a sleep timer, a device or a Listen together session is on.
class _MoreButton extends StatelessWidget {
  const _MoreButton();

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c.sleep, c.cast]),
      builder: (context, _) => IconButton(
        tooltip: tr.more,
        color: c.sleep.active || c.cast.target != null
            ? AppColors.of(context).accent
            : AppColors.of(context).textPrimary,
        onPressed: () => showPlayerMore(context, closePlayer: true),
        icon: const AppIcon(Icons.more_horiz_rounded, size: 28),
      ),
    );
  }
}

/// Height of the [PlayerVolumeRow] at the bottom of the portrait player.
const playerVolumeRowHeight = 40.0;

/// Volume at the very bottom of the portrait player: quieter icon, slider, louder icon. It is the
/// same level the desktop [VolumeSlider] sets (also the cast device's while casting).
class PlayerVolumeRow extends StatelessWidget {
  const PlayerVolumeRow({super.key, this.mute = false, this.shape});

  /// The left icon mutes (and unmutes) instead of turning the volume down a step.
  final bool mute;

  /// The slider's look; null follows Settings › Look & feel › Now Playing › Slider look.
  final VolumeSliderShape? shape;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final look = shape ?? LayoutPrefs.instance.volumeSlider;
    final colors = PlayerGlassSurface.colorsOf(context, enabled: LayoutPrefs.instance.glassVolume);
    final thin = look == VolumeSliderShape.thin;
    final pill = look == VolumeSliderShape.pill;
    return PlayerSelect<({bool casting, double device, bool canSet, bool dop})>(
      select: (c) => (
        casting: c.casting,
        device: c.casting ? c.volume : 0,
        canSet: c.canSetVolume,
        // DoP must reach the DAC untouched: its volume is the one to use.
        dop: !c.casting && c.audio.dopPlaying != null,
      ),
      builder: (context, v, _) => ValueListenableBuilder<double>(
        valueListenable: c.volumeLevel,
        builder: (context, level, _) {
          final volume = v.dop ? 1.0 : (v.casting ? v.device : level);
          final setVolume = v.canSet && !v.dop ? c.setVolume : null;
          Widget nudge(String tooltip, IconData icon, double by) => IconButton(
            tooltip: tooltip,
            iconSize: 22,
            visualDensity: VisualDensity.compact,
            color: colors.textSecondary,
            onPressed: setVolume == null ? null : () => c.nudgeVolume(by),
            icon: AppIcon(icon),
          );
          return PlayerGlassSurface(
            enabled: LayoutPrefs.instance.glassVolume,
            child: SizedBox(
              height: playerVolumeRowHeight,
              child: Row(
                children: [
                  if (mute)
                    IconButton(
                      tooltip: volume == 0 ? tr.unmute : tr.mute,
                      iconSize: 22,
                      visualDensity: VisualDensity.compact,
                      color: colors.textSecondary,
                      onPressed: setVolume == null ? null : c.toggleMute,
                      // The thin look keeps the crossed speaker at rest, like the mute button it is.
                      icon: AppIcon(thin || volume == 0 ? Icons.volume_off_rounded : Icons.volume_mute_rounded),
                    )
                  else
                    nudge(tr.quieter, Icons.volume_down_rounded, -0.05),
                  Expanded(
                    child: SliderTheme(
                      data: thin
                          ? thinSliderTheme(SliderTheme.of(context), colors.textPrimary)
                          : pill
                          ? pillSliderTheme(SliderTheme.of(context), colors.inverse, height: 12, thumb: 28)
                          : SliderTheme.of(context),
                      child: Slider(
                        value: volume.clamp(0, 1),
                        onChangeStart: setVolume == null ? null : (_) => c.volumeDragStarted(),
                        onChanged: setVolume,
                      ),
                    ),
                  ),
                  nudge(tr.louder, Icons.volume_up_rounded, 0.05),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Lyrics on the left, Queue on the right, under the transport controls.
class _SecondaryRow extends StatelessWidget {
  const _SecondaryRow();

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    final track = PlayerScope.of(context).currentTrack;
    final hasAbout = track != null && track.videoId != null && track.soundcloudId == null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: tr.lyrics,
          color: AppColors.of(context).textPrimary,
          onPressed: shell.openLyrics,
          icon: const AppIcon(Icons.lyrics_outlined),
        ),
        if (hasAbout)
          IconButton(
            tooltip: tr.aboutThisMusic,
            color: AppColors.of(context).textPrimary,
            onPressed: () => showAboutMusicSheet(context, track),
            icon: const AppIcon(Icons.info_outline_rounded),
          ),
        IconButton(
          tooltip: tr.queue,
          color: AppColors.of(context).textPrimary,
          onPressed: shell.openQueue,
          icon: const AppIcon(Icons.queue_music_rounded),
        ),
      ],
    );
  }
}

/// The blurred-cover background, worked out once per cover: a small decode is
/// blurred into a still image and stretched over the page. Blurring the cover
/// live cost every frame several full-window passes (the renderer keeps no
/// cache of a filtered layer), for a picture that only changes with the song.
/// Also behind the expanded player on desktop, under the Music video background.
class BlurredCover extends StatefulWidget {
  const BlurredCover({super.key, required this.track});

  final Track track;

  @override
  State<BlurredCover> createState() => _BlurredCoverState();
}

class _BlurredCoverState extends State<BlurredCover> {
  // The last one made, so reopening Now Playing on the same song draws it at once.
  static String? _lastKey;
  static ui.Image? _last;

  // Matches the old live blur: sigma 48 on a cover filling ~1600 px, at this size.
  static const _side = 64;
  static const _sigma = 2.0;

  ui.Image? _image;
  String? _key;

  String _keyOf(Track t) => t.albumKey ?? t.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(BlurredCover old) {
    super.didUpdateWidget(old);
    if (_keyOf(widget.track) != _key) _load();
  }

  Future<void> _load() async {
    final key = _key = _keyOf(widget.track);
    if (key == _lastKey && _last != null) {
      _show(_last!.clone());
      return;
    }
    final bytes = Metadata.cachedThumbnail(widget.track) ?? await Metadata.thumbnail(widget.track);
    if (bytes == null || !mounted || key != _key) return;
    ui.Image? small;
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: _side, targetHeight: _side);
      small = (await codec.getNextFrame()).image;
      codec.dispose();
      final recorder = ui.PictureRecorder();
      final size = _side.toDouble();
      Canvas(recorder).drawImageRect(
        small,
        Rect.fromLTWH(0, 0, small.width.toDouble(), small.height.toDouble()),
        Rect.fromLTWH(0, 0, size, size),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma, tileMode: TileMode.clamp),
      );
      final picture = recorder.endRecording();
      final blurred = await picture.toImage(_side, _side);
      picture.dispose();
      if (!mounted || key != _key) {
        blurred.dispose();
        return;
      }
      _last?.dispose();
      _lastKey = key;
      _last = blurred;
      _show(blurred.clone());
    } catch (e) {
      debugPrint('Blurring the cover failed: $e');
    } finally {
      small?.dispose();
    }
  }

  // Each view holds its own handle, so a newer cover replacing [_last] never pulls one out from under it.
  void _show(ui.Image image) {
    _image?.dispose();
    setState(() => _image = image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.expand();
    // Stretched smoothly, the small blurred picture keeps the soft look of the live blur.
    return RawImage(
      image: image,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      width: double.infinity,
      height: double.infinity,
    );
  }
}
