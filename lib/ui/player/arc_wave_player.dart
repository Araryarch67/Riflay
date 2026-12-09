import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PathMetric;

import 'package:flutter/gestures.dart' show VelocityTracker, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyrics.dart';
import '../../services/lyrics_translation.dart';
import '../../services/player_controller.dart';
import '../../services/video_mode.dart';
import '../shell_scope.dart';
import '../widgets/controls.dart';
import '../widgets/marquee_text.dart';
import '../widgets/signal_path.dart';
import '../widgets/video_mode.dart';
import 'kinetic_lyrics_mode.dart';
import 'more_sheet.dart';
import 'player_parts.dart';
import 'video_full_view.dart';
import '../widgets/app_icon.dart';

/// Editorial Material You Now Playing screen inspired by curved-arc players:
/// full-bleed top artwork sliced by a sweeping diagonal Bezier arc, an interactive
/// curved progress bar hugging the arc, live synced lyrics with romanization on
/// the left, and a vertical stack of translucent pill transport buttons on the right.
///
/// Gestures:
/// - Anywhere: the songs are pages side by side. Drag left and the next song's page comes in from the right, drag
///   right and the previous one's from the left; let go far or fast enough and it plays, otherwise it springs back.
///   The transport pills stay put.
/// - Top artwork: double-tap for full-screen MV or play/pause.
/// - Bottom stage: flick up for Queue, tap lyrics for Lyrics, tap title/artist for More sheet.
class ArcWavePlayer extends StatefulWidget {
  const ArcWavePlayer({super.key, required this.track, required this.accent});

  final Track? track;
  final Color accent;

  @override
  State<ArcWavePlayer> createState() => _ArcWavePlayerState();
}

class _ArcWavePlayerState extends State<ArcWavePlayer> with TickerProviderStateMixin {
  /// How far the page is dragged sideways, in pixels: the neighbouring song's page shows beside it.
  late final AnimationController _swipe = AnimationController.unbounded(vsync: this);

  /// A new song arriving: its title shows big where the lyrics go, then shrinks down into the label at the bottom
  /// as the lyrics fade in. 0 to [_settled] brings the big title in, [_flyFrom] to [_flyTo] moves it down.
  late final AnimationController _arrival = AnimationController(vsync: this, duration: _arrivalLength);
  static const _arrivalLength = Duration(milliseconds: 2200);
  static const _settled = 0.2, _flyFrom = 0.6, _flyTo = 0.88;

  /// How fast this cover moves under the finger while the other song's slides over it at full speed.
  static const _outgoingDrift = 0.3;

  Offset? _swipeDown;
  bool _swiping = false;
  VelocityTracker? _swipeVelocity;

  /// Set while the page waits, scrolled all the way over, for the player to switch to the song shown beside it.
  Timer? _landing;
  Offset? _bottomDownPos;
  DateTime? _bottomDownTime;
  bool _arcRevealed = true;
  bool _scrubbing = false;
  Timer? _arcHideTimer;

  @override
  void initState() {
    super.initState();
    _scheduleArcHide();
    _arrive();
  }

  @override
  void didUpdateWidget(ArcWavePlayer old) {
    super.didUpdateWidget(old);
    if (old.track?.id == widget.track?.id) return;
    // A swipe that scrolled the neighbour fully in lands without a jump: that page is this one now.
    final swiped = _landing != null;
    _landing?.cancel();
    _landing = null;
    _swipe.stop();
    _swipe.value = 0;
    _dragNeighbours = (null, null);
    _arrive(swiped: swiped);
    _revealArc();
  }

  @override
  void dispose() {
    _arcHideTimer?.cancel();
    _landing?.cancel();
    _swipe.dispose();
    _arrival.dispose();
    super.dispose();
  }

  void _arrive({bool swiped = false}) {
    if (widget.track == null || LayoutPrefs.effectiveMotion == Motion.off) {
      _arrival.value = 1;
      return;
    }
    // Full length under reduced motion too: there it is only fades, and the title still needs time to be read.
    // Swiped in, the big title already came in with the page.
    _arrival.forward(from: swiped ? _settled : 0);
  }

  /// The neighbours as the current drag found them (read once per drag: the queue is a fresh list each time).
  (Track?, Track?) _dragNeighbours = (null, null);

  /// The song a drag of [dx] brings in: the next one dragging left, the previous one dragging right.
  Track? _over(double dx) => dx == 0 ? null : (dx < 0 ? _dragNeighbours.$2 : _dragNeighbours.$1);

  /// The songs before and after this one in the queue.
  (Track?, Track?) _neighbours(PlayerController c) {
    final id = widget.track?.id;
    final q = c.queue;
    final i = id == null ? -1 : q.indexWhere((t) => t.id == id);
    if (i < 0) return (null, null);
    return (i > 0 ? q[i - 1] : null, i + 1 < q.length ? q[i + 1] : null);
  }

  // A raw Listener rather than a drag recognizer: the seek arc's own drag (which claims first, near the curve) and
  // the page's vertical close drag keep their gestures; a sideways move that is neither scrolls the pages.
  void _onSwipeDown(PointerDownEvent e) {
    if (_landing != null) return;
    _swipeDown = e.position;
    _swiping = false;
    _dragNeighbours = _neighbours(PlayerScope.read(context));
    _swipeVelocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
  }

  void _onSwipeMove(PointerMoveEvent e) {
    final down = _swipeDown;
    if (down == null) return;
    _swipeVelocity?.addPosition(e.timeStamp, e.position);
    if (_scrubbing) return _cancelSwipe();
    final d = e.position - down;
    if (!_swiping) {
      if (d.distance < kTouchSlop) return;
      if (d.dx.abs() < d.dy.abs() * 1.2) {
        _swipeDown = null; // vertical: the page's close drag or the queue flick
        return;
      }
      _swiping = true;
      _swipe.stop();
    }
    // Dragging left pulls the next song in from the right; dragging right, the previous one from the left.
    final there = _over(d.dx);
    // With nothing there it only gives a little, like a list at its edge.
    _swipe.value = there != null ? d.dx : d.dx * 0.3;
  }

  void _onSwipeUp(PointerUpEvent e) {
    if (!_swiping) {
      _swipeDown = null;
      return;
    }
    final vx = _swipeVelocity?.getVelocity().pixelsPerSecond.dx ?? 0;
    _swipeDown = null;
    _swiping = false;
    final dx = _swipe.value;
    final w = context.size?.width ?? 400;
    final c = PlayerScope.read(context);
    final toNext = dx < 0;
    final far = dx.abs() > w * 0.25 || (vx.abs() > 650 && vx.sign == dx.sign);
    if (_over(dx) == null || !far) return _springBack();
    HapticFeedback.lightImpact();
    _landing = Timer(const Duration(seconds: 3), () {
      // The player never switched (the song failed to open): back to this one.
      _landing = null;
      if (mounted) _springBack();
    });
    final left = (w - dx.abs()) / w;
    _swipe
        .animateTo(
          dx.sign * w,
          duration: LayoutPrefs.dur(Duration(milliseconds: (240 + 160 * left).round())),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (!mounted || _landing == null) return;
          toNext ? c.next() : c.previousTrack();
        });
  }

  void _cancelSwipe() {
    final was = _swiping;
    _swipeDown = null;
    _swiping = false;
    if (was) _springBack();
  }

  void _springBack() =>
      // No overshoot: past 0 the other neighbour would flash in.
      _swipe.animateTo(0, duration: LayoutPrefs.dur(const Duration(milliseconds: 360)), curve: Curves.easeOutCubic);

  void _scheduleArcHide() {
    _arcHideTimer?.cancel();
    _arcHideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || _scrubbing) return;
      if (PlayerScope.read(context).isPlaying) {
        setState(() => _arcRevealed = false);
      }
    });
  }

  void _revealArc() {
    if (!_arcRevealed) setState(() => _arcRevealed = true);
    _scheduleArcHide();
  }

  void _onScrubbingChanged(bool active) {
    _scrubbing = active;
    if (active) {
      _arcHideTimer?.cancel();
      if (!_arcRevealed) setState(() => _arcRevealed = true);
    } else {
      _scheduleArcHide();
    }
  }

  void _onArtworkDoubleTap() {
    final track = widget.track;
    if (track == null) return;
    HapticFeedback.lightImpact();
    if (!LayoutPrefs.lightweight && VideoMode.instance.on && VideoMode.instance.videoOf(track) != null) {
      openVideoFullView(context);
    } else {
      PlayerScope.read(context).togglePlay();
    }
  }

  void _onBottomPointerDown(PointerDownEvent e) {
    _bottomDownPos = e.position;
    _bottomDownTime = DateTime.now();
  }

  void _onBottomPointerUp(PointerUpEvent e) {
    final start = _bottomDownPos;
    final startTime = _bottomDownTime;
    _bottomDownPos = null;
    _bottomDownTime = null;
    if (start == null || startTime == null) return;
    final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
    if (elapsedMs > 450) return;
    final delta = e.position - start;
    // Fast upward flick opens Queue without competing with parent NowPlayingPage's swipe-down dismiss.
    if (delta.dy < -65 && delta.dy.abs() > delta.dx.abs() * 1.4) {
      HapticFeedback.selectionClick();
      ShellScope.of(context).openQueue();
    }
  }

  /// How far the big title has moved down into the label, 0 to 1.
  double get _fly =>
      Curves.easeInOutCubic.transform(((_arrival.value - _flyFrom) / (_flyTo - _flyFrom)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final pad = MediaQuery.paddingOf(context);
        final geometry = _CrescentGeometry(w, h, pad);
        final current = _page(context, geometry, track, widget.accent);

        return Listener(
          onPointerDown: _onSwipeDown,
          onPointerMove: _onSwipeMove,
          onPointerUp: _onSwipeUp,
          onPointerCancel: (_) => _cancelSwipe(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The page stays: a swipe only changes what is in the cover and blends the colour under it.
              current,
              // The other song's title fades in, blurred, where it will stay, drifting the last few pixels into
              // place, and is sharp as its cover lands.
              Positioned(
                left: 24,
                right: 92,
                top: geometry.startY + 46 + 6,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _swipe,
                    builder: (context, _) {
                      final dx = _swipe.value;
                      final over = _over(dx);
                      if (over == null) return const SizedBox.shrink();
                      final p = (dx.abs() / w).clamp(0.0, 1.0);
                      return Transform.translate(
                        offset: Offset(dx.sign * (1 - p) * 48, 0),
                        child: Opacity(
                          key: ValueKey('crescent-incoming-title-${over.id}'),
                          opacity: Curves.easeIn.transform(p),
                          child: _blurred(6 * (1 - p), _BigTitle(track: over)),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Bottom-right vertical stack of translucent Material You transport pills: they stay put.
              Positioned(
                right: 18,
                bottom: pad.bottom + 22,
                child: _VerticalTransportPills(track: track, accent: widget.accent),
              ),

              // Top drag handle: it bends into a down arrow as the player is pulled down, and a tap closes it.
              Positioned(
                left: 0,
                right: 0,
                top: pad.top + 8,
                child: Center(
                  child: Tooltip(
                    message: tr.close,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        width: 72,
                        height: 44,
                        child: AnimatedOpacity(
                          key: const ValueKey('crescent-handle'),
                          opacity: _arcRevealed ? 1 : arcGhost / 0.72,
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                          child: AnimatedBuilder(
                            animation: ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation,
                            builder: (context, _) => RepaintBoundary(
                              child: CustomPaint(
                                painter: _HandlePainter(
                                  // Fully an arrow halfway to where letting go closes the player.
                                  ((1 - (ModalRoute.of(context)?.animation?.value ?? 1)) / 0.12).clamp(0.0, 1.0),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              if (track != null)
                Positioned(
                  right: 16,
                  top: pad.top + 10,
                  child: AnimatedOpacity(
                    opacity: _arcRevealed ? 1 : arcGhost / 0.72,
                    duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
                    child: _CrescentFullscreenButton(track: track),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// This song's page: background, seek arc, cover, and the stage under it with the lyrics and the label.
  Widget _page(BuildContext context, _CrescentGeometry g, Track? track, Color accent) {
    final moving = LayoutPrefs.effectiveMotion == Motion.full;
    return _CrescentBackdrop(
      geometry: g,
      track: track,
      accent: accent,
      swipe: _swipe,
      overFor: _over,
      // Interactive curved arc seek bar, drawn over the cover: idle during playback it moves up onto the cover as a
      // faint ghost, still in sight.
      onCover: _CurvedArcSeekBar(
        startY: g.startY + 22,
        ctrlX: g.ctrlX,
        ctrlY: g.ctrlY + 22,
        endY: g.endY + 22,
        revealed: _arcRevealed,
        onReveal: _revealArc,
        onScrubbingChanged: _onScrubbingChanged,
      ),
      onCoverTap: _revealArc,
      onCoverDoubleTap: _onArtworkDoubleTap,
      // Bottom-left live synced lyrics + track title & artist.
      // Gestures: tap lyrics -> Lyrics, flick up -> Queue, tap title -> More sheet.
      stage: _leavesWithSwipe(
        g,
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onBottomPointerDown,
          onPointerUp: _onBottomPointerUp,
          onPointerCancel: (_) {
            _bottomDownPos = null;
            _bottomDownTime = null;
          },
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => ShellScope.of(context).openLyrics(),
                        child: track != null
                            ? _fadeIn(
                                // The lyrics take the big title's place as it moves down.
                                () => _fly,
                                KineticLyricsMode(track: track, accent: accent, embedded: true, compact: true),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: track != null ? () => showPlayerMore(context, closePlayer: true) : null,
                      // The label, with the codec badge under the title: it shows as the big title lands in it.
                      child: _fadeIn(() => ((_fly - 0.65) / 0.35).clamp(0.0, 1.0), _CrescentLabel(track: track)),
                    ),
                  ],
                ),
                if (track != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 6,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _arrival,
                        builder: (context, big) {
                          final v = _arrival.value;
                          if (v >= 1) return const SizedBox.shrink();
                          final into = Curves.easeOutCubic.transform((v / _settled).clamp(0.0, 1.0));
                          final fly = _fly;
                          final gone = ((fly - 0.6) / 0.4).clamp(0.0, 1.0);
                          if (gone >= 1) return const SizedBox.shrink();
                          // Down to where the label sits, at its size (18 / 30).
                          final drop =
                              box.maxHeight - _CrescentLabel.height - 6 - _BigTitle.height(box.maxWidth, track);
                          return Opacity(
                            key: const ValueKey('crescent-big-title'),
                            opacity: into * (1 - gone),
                            child: moving
                                ? Transform(
                                    alignment: Alignment.bottomLeft,
                                    transform: Matrix4.identity()
                                      ..translateByDouble(0, -12 * (1 - into) + fly * math.max(0.0, drop), 0, 1)
                                      ..scaleByDouble(1 - 0.4 * fly, 1 - 0.4 * fly, 1, 1),
                                    child: _blurred(6 * (1 - into), big!),
                                  )
                                : big,
                          );
                        },
                        child: RepaintBoundary(child: _BigTitle(track: track)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [stage] as a swipe takes its song away: it fades and blurs out in place early, gone by a third of the way.
  Widget _leavesWithSwipe(_CrescentGeometry g, Widget stage) => AnimatedBuilder(
    animation: _swipe,
    builder: (context, stage) {
      final dx = _swipe.value;
      final p = (dx.abs() / g.w).clamp(0.0, 1.0);
      if (p == 0) return stage!;
      final out = (p * 3).clamp(0.0, 1.0);
      return Opacity(opacity: 1 - out, child: _blurred(6 * out, stage!));
    },
    child: stage,
  );

  /// [child] at the opacity [value] gives, over the arrival; only the opacity changes per frame.
  Widget _fadeIn(double Function() value, Widget child) => AnimatedBuilder(
    animation: _arrival,
    builder: (context, child) {
      final v = value();
      return v >= 1 ? child! : Opacity(opacity: v, child: child);
    },
    child: child,
  );
}

/// [child] blurred by [sigma] when motion is on and the device isn't in Lightweight; as is otherwise.
Widget _blurred(double sigma, Widget child) {
  if (sigma < 0.05 || LayoutPrefs.lightweight || LayoutPrefs.effectiveMotion != Motion.full) return child;
  return ImageFiltered(
    imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
    child: child,
  );
}

/// Where Crescent's curve and stage sit, for a page of [w] by [h].
class _CrescentGeometry {
  _CrescentGeometry(this.w, this.h, this.pad);

  final double w, h;
  final EdgeInsets pad;
  double get startY => h * 0.525;
  double get ctrlX => w * 0.58;
  double get ctrlY => h * 0.545;
  double get endY => h * 0.345;
}

/// A Crescent page's look: the gradient of its song's colour, the cover cut by the curve (with its shadow), and the
/// [stage] under it. [onCover] lies over the cover (the seek arc).
class _CrescentBackdrop extends StatelessWidget {
  const _CrescentBackdrop({
    required this.geometry,
    required this.track,
    required this.accent,
    required this.stage,
    this.onCover,
    this.onCoverTap,
    this.onCoverDoubleTap,
    this.swipe,
    this.overFor,
  });

  /// The page's colour from its song's [accent].
  static Gradient gradient(Color accent) => LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [
      Color.lerp(accent, const Color(0xFF181116), 0.34)!,
      Color.lerp(accent, const Color(0xFF120C10), 0.48)!,
      Color.lerp(accent, const Color(0xFF0A0709), 0.62)!,
    ],
    stops: const [0.0, 0.55, 1.0],
  );

  /// How far the cover is dragged sideways, and which song that brings in ([overFor]).
  final Animation<double>? swipe;
  final Track? Function(double dx)? overFor;

  final _CrescentGeometry geometry;
  final Track? track;
  final Color accent;
  final Widget stage;
  final Widget? onCover;
  final VoidCallback? onCoverTap;
  final VoidCallback? onCoverDoubleTap;

  @override
  Widget build(BuildContext context) {
    final g = geometry;
    final track = this.track;
    final mid = Color.lerp(accent, const Color(0xFF120C10), 0.48)!;
    final swipe = this.swipe;
    final cover = Stack(
      key: ValueKey('crescent-cover-${track?.id}'),
      fit: StackFit.expand,
      children: [
        if (track != null)
          Artwork(track: track, size: math.max(g.w, g.h * 0.58), radius: 0)
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent.withValues(alpha: 0.7), mid],
              ),
            ),
          ),
        if (track != null && !LayoutPrefs.lightweight)
          ListenableBuilder(
            listenable: VideoMode.instance,
            builder: (context, _) => VideoMode.instance.videoOf(track) != null && VideoMode.instance.on
                ? VideoBackground(track: track)
                : const SizedBox.shrink(),
          ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(gradient: gradient(accent)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // While dragged, the other song's colour spreads in from the side its cover comes from, a soft gradient
          // from this song's colour to that one's just ahead of the cover's edge, all of it once the cover lands.
          if (swipe != null)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: swipe,
                  builder: (context, _) {
                    final dx = swipe.value;
                    final over = overFor?.call(dx);
                    if (over == null) return const SizedBox.shrink();
                    final p = (dx.abs() / g.w).clamp(0.0, 1.0);
                    final edge = dx < 0 ? g.w + dx : dx;
                    final band = 0.6 * g.w * p;
                    double x(double px) => px / g.w * 2 - 1;
                    return AccentBuilder(
                      track: over,
                      builder: (context, theirs) => ShaderMask(
                        key: ValueKey('crescent-blend-${over.id}'),
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => LinearGradient(
                          begin: Alignment(x(dx < 0 ? edge - band : edge), 0),
                          end: Alignment(x(dx < 0 ? edge : edge + band), 0),
                          colors: dx < 0
                              ? const [Colors.transparent, Colors.white]
                              : const [Colors.white, Colors.transparent],
                        ).createShader(rect),
                        child: DecoratedBox(decoration: BoxDecoration(gradient: gradient(theirs))),
                      ),
                    );
                  },
                ),
              ),
            ),

          // Soft curved drop shadow cast by the diagonal artwork onto the stage below.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: g.h * 0.64,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DiagonalArcShadowPainter(
                    startY: g.startY,
                    ctrlX: g.ctrlX,
                    ctrlY: g.ctrlY,
                    endY: g.endY,
                    shade: crescentShade(accent),
                  ),
                ),
              ),
            ),
          ),

          // Edge-to-edge top artwork (or music video) clipped by the sweeping diagonal arc.
          // GestureDetector sits inside ClipPath so taps below the curve still reach the seek bar.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: g.h * 0.58,
            child: ClipPath(
              clipper: _DiagonalArcClipper(startY: g.startY, ctrlX: g.ctrlX, ctrlY: g.ctrlY, endY: g.endY),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCoverTap,
                onDoubleTap: onCoverDoubleTap,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // While dragged, the other song's cover slides over this one at the finger's speed, while this
                    // one drifts a little the same way and darkens under it. The MV, if any, starts once it lands.
                    if (swipe == null)
                      cover
                    else
                      AnimatedBuilder(
                        animation: swipe,
                        builder: (context, cover) {
                          final dx = swipe.value;
                          final over = overFor?.call(dx);
                          final p = (dx.abs() / g.w).clamp(0.0, 1.0);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform.translate(
                                offset: Offset(dx * _ArcWavePlayerState._outgoingDrift, 0),
                                child: cover,
                              ),
                              if (over != null) ...[
                                ColoredBox(color: Colors.black.withValues(alpha: 0.3 * p)),
                                Transform.translate(
                                  offset: Offset(dx < 0 ? dx + g.w : dx - g.w, 0),
                                  child: Artwork(
                                    key: ValueKey('crescent-cover-${over.id}'),
                                    track: over,
                                    size: math.max(g.w, g.h * 0.58),
                                    radius: 0,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                        child: cover,
                      ),
                    // Soft top vignette so the status bar, handle pill & chevron stay legible.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x5A000000), Colors.transparent, Color(0x28000000)],
                          stops: [0.0, 0.28, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (onCover != null) Positioned.fill(child: onCover!),

          Positioned(left: 24, right: 92, top: g.startY + 46, bottom: g.pad.bottom + 24, child: stage),
        ],
      ),
    );
  }
}

/// A song's title big, with its artist under it: how a new song first shows on Crescent.
class _BigTitle extends StatelessWidget {
  const _BigTitle({required this.track});

  final Track track;

  static const _title = TextStyle(
    fontSize: 30,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
    color: Colors.white,
  );
  static const _artist = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w600);

  /// How tall it lays out at [width], to move it down onto the label.
  static double height(double width, Track track) {
    final title = TextPainter(
      text: TextSpan(text: track.title, style: _title),
      maxLines: 2,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    final h = title.height + 4 + _artist.fontSize! * _artist.height!;
    title.dispose();
    return h;
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _title),
      const SizedBox(height: 4),
      Text(
        track.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _artist.copyWith(color: Colors.white.withValues(alpha: 0.72)),
      ),
    ],
  );
}

/// Crescent's label at the bottom left: artist, title, and the codec badge under it.
class _CrescentLabel extends StatelessWidget {
  const _CrescentLabel({required this.track});

  final Track? track;

  /// About how tall it is, to land the big title on it.
  static const height = 64.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        track?.artist ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.72)),
      ),
      const SizedBox(height: 2),
      MarqueeText(
        track?.title ?? tr.nothingPlaying,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: Colors.white),
      ),
      // Under the title, its inset pulled back so the codec lines up with the words above.
      if (LayoutPrefs.instance.showQualityBadge)
        Transform.translate(offset: const Offset(-6, 0), child: const QualityBadge(onDark: true)),
    ],
  );
}

/// A flat bar that bends into a down-pointing chevron as [bend] goes from 0 to 1.
class _HandlePainter extends CustomPainter {
  const _HandlePainter(this.bend);

  final double bend;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final dip = 7 * bend;
    final half = 22 - 6 * bend;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - half, c.dy - dip / 2)
        ..lineTo(c.dx, c.dy + dip / 2)
        ..lineTo(c.dx + half, c.dy - dip / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HandlePainter old) => old.bend != bend;
}

class _DiagonalArcClipper extends CustomClipper<Path> {
  const _DiagonalArcClipper({required this.startY, required this.ctrlX, required this.ctrlY, required this.endY});

  final double startY;
  final double ctrlX;
  final double ctrlY;
  final double endY;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, endY)
    ..quadraticBezierTo(ctrlX, ctrlY, 0, startY)
    ..close();

  @override
  bool shouldReclip(_DiagonalArcClipper old) =>
      old.startY != startY || old.ctrlX != ctrlX || old.ctrlY != ctrlY || old.endY != endY;
}

/// The colour of the shadow under Crescent's cover: a deep shade of the page's own [accent], so it darkens the page
/// without turning it grey (black over the navy page read as a separate, duller band under the cover).
@visibleForTesting
Color crescentShade(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  return hsl.withLightness(math.min(hsl.lightness * 0.3, 0.1)).toColor();
}

class _DiagonalArcShadowPainter extends CustomPainter {
  const _DiagonalArcShadowPainter({
    required this.startY,
    required this.ctrlX,
    required this.ctrlY,
    required this.endY,
    required this.shade,
  });

  final double startY;
  final double ctrlX;
  final double ctrlY;
  final double endY;
  final Color shade;

  @override
  void paint(Canvas canvas, Size size) {
    final curve = Path()
      ..moveTo(-12, startY + 5)
      ..quadraticBezierTo(ctrlX, ctrlY + 6, size.width + 12, endY + 5);

    // Wide ambient shadow beneath the curved cover edge.
    canvas.drawPath(
      curve,
      Paint()
        ..color = shade.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    // Tighter contact shadow right along the arc rim for crisp depth.
    canvas.drawPath(
      curve,
      Paint()
        ..color = shade.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_DiagonalArcShadowPainter old) =>
      old.startY != startY || old.ctrlX != ctrlX || old.ctrlY != ctrlY || old.endY != endY || old.shade != shade;
}

/// How much of the seek arc and the top handle stays when they are tucked away: a faint ghost, never gone.
@visibleForTesting
const arcGhost = 0.2;

/// How far up the hidden seek arc slides, past the cover's curved edge (it lies 22 px below it) and onto it.
@visibleForTesting
const arcTuck = 34.0;

class _CurvedArcSeekBar extends StatefulWidget {
  const _CurvedArcSeekBar({
    required this.startY,
    required this.ctrlX,
    required this.ctrlY,
    required this.endY,
    required this.revealed,
    required this.onReveal,
    required this.onScrubbingChanged,
  });

  final double startY;
  final double ctrlX;
  final double ctrlY;
  final double endY;
  final bool revealed;
  final VoidCallback onReveal;
  final ValueChanged<bool> onScrubbingChanged;

  @override
  State<_CurvedArcSeekBar> createState() => _CurvedArcSeekBarState();
}

class _CurvedArcSeekBarState extends State<_CurvedArcSeekBar> {
  double? _scrub;

  ({
    double width,
    double startY,
    double ctrlX,
    double ctrlY,
    double endY,
    Path trackPath,
    PathMetric? metric,
    double startLen,
    double span,
    Offset leftPt,
    Offset rightPt,
    double leftAngle,
    double rightAngle,
  })?
  _arcCache;

  String _fmt(Duration d) {
    final total = d.inSeconds.clamp(0, 359999);
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  static const _trimStart = 0.16;
  static const _trimEnd = 0.85;

  /// Builds the full-width Bezier curve (exact parallel copy of [_DiagonalArcClipper]).
  Path _fullArcPath(double width) => Path()
    ..moveTo(0, widget.startY)
    ..quadraticBezierTo(widget.ctrlX, widget.ctrlY, width, widget.endY);

  /// Evaluates the full-width quadratic Bezier curve at parameter [t] in `0..1`.
  Offset _pointAt(double t, double width) {
    final p0 = Offset(0, widget.startY);
    final p1 = Offset(widget.ctrlX, widget.ctrlY);
    final p2 = Offset(width, widget.endY);
    final mt = 1 - t;
    return Offset(
      mt * mt * p0.dx + 2 * mt * t * p1.dx + t * t * p2.dx,
      mt * mt * p0.dy + 2 * mt * t * p1.dy + t * t * p2.dy,
    );
  }

  ({
    double width,
    double startY,
    double ctrlX,
    double ctrlY,
    double endY,
    Path trackPath,
    PathMetric? metric,
    double startLen,
    double span,
    Offset leftPt,
    Offset rightPt,
    double leftAngle,
    double rightAngle,
  })
  _arcGeometry(double width) {
    final cached = _arcCache;
    if (cached != null &&
        cached.width == width &&
        cached.startY == widget.startY &&
        cached.ctrlX == widget.ctrlX &&
        cached.ctrlY == widget.ctrlY &&
        cached.endY == widget.endY) {
      return cached;
    }
    final fullPath = _fullArcPath(width);
    final metrics = fullPath.computeMetrics().toList();
    final metric = metrics.isNotEmpty ? metrics.first : null;
    final totalLen = metric?.length ?? 1.0;
    final startLen = totalLen * _trimStart;
    final endLen = totalLen * _trimEnd;
    final span = math.max(1.0, endLen - startLen);
    final trackPath = metric?.extractPath(startLen, endLen) ?? Path();
    final leftCenterOff = math.max(24.0, startLen - 25.0);
    final rightCenterOff = math.min(math.max(0.0, totalLen - 24.0), endLen + 25.0);
    final leftTangent = metric?.getTangentForOffset(leftCenterOff);
    final rightTangent = metric?.getTangentForOffset(rightCenterOff);
    final leftPt = leftTangent?.position ?? _pointAt(_trimStart, width);
    final rightPt = rightTangent?.position ?? _pointAt(_trimEnd, width);
    final leftAngle = leftTangent != null ? math.atan2(leftTangent.vector.dy, leftTangent.vector.dx) : 0.0;
    final rightAngle = rightTangent != null ? math.atan2(rightTangent.vector.dy, rightTangent.vector.dx) : 0.0;
    return _arcCache = (
      width: width,
      startY: widget.startY,
      ctrlX: widget.ctrlX,
      ctrlY: widget.ctrlY,
      endY: widget.endY,
      trackPath: trackPath,
      metric: metric,
      startLen: startLen,
      span: span,
      leftPt: leftPt,
      rightPt: rightPt,
      leftAngle: leftAngle,
      rightAngle: rightAngle,
    );
  }

  bool _isNearCurve(Offset pos, double width) {
    final t = (pos.dx / width).clamp(0.0, 1.0);
    final curvePt = _pointAt(t, width);
    return (pos.dy - curvePt.dy).abs() <= 36;
  }

  double _fractionFor(Offset pos, double width) {
    final leftX = _pointAt(_trimStart, width).dx;
    final rightX = _pointAt(_trimEnd, width).dx;
    return ((pos.dx - leftX) / math.max(1.0, rightX - leftX)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final arc = _arcGeometry(w);

        return PlayerSelect<bool>(
          select: (p) => p.isPlaying,
          builder: (context, playing, _) {
            // Idle while playing it slides up onto the cover (it is drawn over it) as a thin faint ghost; revealed,
            // scrubbing or paused it comes back out as the full bar with its two times.
            final visible = widget.revealed || _scrub != null || !playing;
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: visible ? 1.0 : 0.0),
              duration: LayoutPrefs.dur(const Duration(milliseconds: 420)),
              curve: Curves.easeInOutCubicEmphasized,
              builder: (context, t, _) => Transform.translate(
                key: const ValueKey('crescent-arc-tuck'),
                offset: Offset(0, -arcTuck * (1 - t)),
                child: Opacity(
                  key: const ValueKey('crescent-arc'),
                  opacity: arcGhost + (1 - arcGhost) * t.clamp(0.0, 1.0),
                  child: RepaintBoundary(
                    child: StreamBuilder<Duration>(
                      stream: c.smoothPosition(),
                      initialData: c.position,
                      builder: (context, snap) {
                        final dur = c.duration ?? Duration.zero;
                        final pos = snap.data ?? c.position;
                        final totalMs = dur.inMilliseconds;
                        final progress = _scrub ?? (totalMs > 0 ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0) : 0.0);
                        final shownPos = _scrub != null && totalMs > 0
                            ? Duration(milliseconds: (_scrub! * totalMs).round())
                            : pos;

                        return Stack(
                          children: [
                            // Non-blocking hit area strictly around the curved track.
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onHorizontalDragStart: (d) {
                                  if (totalMs <= 0 || !_isNearCurve(d.localPosition, w)) return;
                                  widget.onScrubbingChanged(true);
                                  setState(() => _scrub = _fractionFor(d.localPosition, w));
                                },
                                onHorizontalDragUpdate: (d) {
                                  if (_scrub == null) return;
                                  setState(() => _scrub = _fractionFor(d.localPosition, w));
                                },
                                onHorizontalDragEnd: (_) {
                                  final target = _scrub;
                                  setState(() => _scrub = null);
                                  widget.onScrubbingChanged(false);
                                  if (target != null && totalMs > 0) {
                                    c.seek(Duration(milliseconds: (target * totalMs).round()));
                                  }
                                },
                                onHorizontalDragCancel: () {
                                  if (_scrub != null) {
                                    setState(() => _scrub = null);
                                    widget.onScrubbingChanged(false);
                                  }
                                },
                                onTapUp: (d) {
                                  if (!_isNearCurve(d.localPosition, w)) return;
                                  if (!visible) {
                                    widget.onReveal();
                                    return;
                                  }
                                  widget.onReveal();
                                  if (totalMs <= 0) return;
                                  final f = _fractionFor(d.localPosition, w);
                                  c.seek(Duration(milliseconds: (f * totalMs).round()));
                                },
                                child: CustomPaint(
                                  painter: _ArcTrackPainter(
                                    trackPath: arc.trackPath,
                                    metric: arc.metric,
                                    startLen: arc.startLen,
                                    span: arc.span,
                                    progress: progress,
                                    scrubbing: _scrub != null,
                                    shown: t.clamp(0.0, 1.0),
                                  ),
                                ),
                              ),
                            ),
                            // Left elapsed timestamp sitting along the curve continuation & tilted to match the arc tangent.
                            Positioned(
                              left: arc.leftPt.dx - 24,
                              top: arc.leftPt.dy - 10,
                              width: 48,
                              height: 20,
                              child: IgnorePointer(
                                child: Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.rotate(
                                    angle: arc.leftAngle,
                                    child: Center(
                                      child: Text(
                                        _fmt(shownPos),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.0,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white.withValues(alpha: 0.92),
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Right total duration timestamp sitting along the curve continuation & tilted to match the arc tangent.
                            Positioned(
                              left: arc.rightPt.dx - 24,
                              top: arc.rightPt.dy - 10,
                              width: 48,
                              height: 20,
                              child: IgnorePointer(
                                child: Opacity(
                                  opacity: t.clamp(0.0, 1.0),
                                  child: Transform.rotate(
                                    angle: arc.rightAngle,
                                    child: Center(
                                      child: Text(
                                        _fmt(dur),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.0,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white.withValues(alpha: 0.90),
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ArcTrackPainter extends CustomPainter {
  const _ArcTrackPainter({
    required this.trackPath,
    required this.metric,
    required this.startLen,
    required this.span,
    required this.progress,
    required this.scrubbing,
    this.shown = 1,
  });

  final Path trackPath;
  final PathMetric? metric;
  final double startLen;
  final double span;
  final double progress;
  final bool scrubbing;

  /// 0 for the thin idle ghost, 1 for the full bar.
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = scrubbing ? 7.0 : 2.4 + 2.8 * shown
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(trackPath, trackPaint);

    final metric = this.metric;
    if (progress <= 0.002 || metric == null) return;
    final activeEnd = startLen + span * progress.clamp(0.0, 1.0);
    final activePath = metric.extractPath(startLen, activeEnd);

    final activePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = scrubbing ? 7.4 : 2.6 + 3.0 * shown
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(activePath, activePaint);

    if (scrubbing) {
      final tangent = metric.getTangentForOffset(activeEnd);
      if (tangent != null) {
        canvas.drawCircle(tangent.position, 6.5, Paint()..color = Colors.white);
      }
    }
  }

  @override
  // Over the cover now: only its own gesture detector takes touches, so taps reach the cover under it.
  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_ArcTrackPainter old) =>
      old.progress != progress ||
      old.scrubbing != scrubbing ||
      old.shown != shown ||
      old.trackPath != trackPath ||
      old.metric != metric;
}

class _ArcLiveLyrics extends StatefulWidget {
  const _ArcLiveLyrics({required this.track});

  final Track track;

  @override
  State<_ArcLiveLyrics> createState() => _ArcLiveLyricsState();
}

class _ArcLiveLyricsState extends State<_ArcLiveLyrics> {
  List<LyricLine> _lines = const [];
  List<LineExtras>? _extras;
  bool _asked = false;
  int _gen = 0;
  int _index = -1;
  StreamSubscription<Duration>? _ticks;
  String? _for;

  @override
  void initState() {
    super.initState();
    LyricsTranslation.romanize.addListener(_onRomanizeChanged);
  }

  void _onRomanizeChanged() {
    if (!mounted) return;
    setState(() {});
    _loadExtras();
  }

  void _loadExtras() {
    if (_asked || _lines.isEmpty || !_lines.any((l) => LyricsTranslation.hasNonLatin(l.text))) return;
    _asked = true;
    final gen = _gen;
    LyricsTranslation.of(_lines.map((l) => l.text).toList()).then(
      (extras) {
        if (mounted && gen == _gen) setState(() => _extras = extras);
      },
      onError: (_) {
        if (mounted && gen == _gen) _asked = false;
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
  void didUpdateWidget(_ArcLiveLyrics old) {
    super.didUpdateWidget(old);
    _load();
  }

  void _load() {
    final track = widget.track;
    if (track.id == _for) return;
    _for = track.id;
    _gen++;
    _asked = false;
    _extras = null;
    _lines = LyricsService.loaded(track)?.lines ?? const [];
    _index = -1;
    _at(PlayerScope.read(context).position);
    _loadExtras();
    LyricsService.forPlayback(track, null).then((l) {
      if (!mounted || _for != track.id) return;
      setState(() => _lines = l.lines);
      _at(PlayerScope.read(context).position);
      _loadExtras();
    }, onError: (_) {});
  }

  void _at(Duration pos) {
    var i = -1;
    for (var n = 0; n < _lines.length && _lines[n].time <= pos; n++) {
      i = n;
    }
    if (i != _index) setState(() => _index = i);
  }

  @override
  void dispose() {
    LyricsTranslation.romanize.removeListener(_onRomanizeChanged);
    _ticks?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_lines.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            tr.lyrics,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.32)),
          ),
        ),
      );
    }

    final idx = _index < 0 ? 0 : _index;
    final currentLine = _lines[idx];
    final current = currentLine.text.trim();
    final next1 = idx + 1 < _lines.length ? _lines[idx + 1].text.trim() : '';
    final next2 = idx + 2 < _lines.length ? _lines[idx + 2].text.trim() : '';
    final rom = (idx >= 0 && idx < (_extras?.length ?? 0)) ? _extras![idx].romanized?.trim() : null;
    final c = PlayerScope.read(context);
    final lineStartMs = currentLine.time.inMilliseconds;
    final lineEndMs =
        currentLine.end?.inMilliseconds ??
        (idx + 1 < _lines.length ? _lines[idx + 1].time.inMilliseconds : lineStartMs + 4000);
    final lineSpanMs = math.max(400, lineEndMs - lineStartMs);

    Widget glideLine({
      required String keyId,
      required Widget child,
      Duration duration = const Duration(milliseconds: 220),
    }) => ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: const Interval(0.35, 1.0, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(0.55, 1.0, curve: Curves.easeInCubic),
        layoutBuilder: (currentChild, previousChildren) =>
            Stack(alignment: Alignment.topLeft, children: [...previousChildren, ?currentChild]),
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey(keyId);
          final offset = Tween<Offset>(
            begin: isIncoming ? const Offset(0, 0.22) : const Offset(0, -0.18),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: KeyedSubtree(key: ValueKey(keyId), child: child),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (current.isNotEmpty)
          glideLine(
            keyId: 'arc-cur-$idx',
            child: StreamBuilder<Duration>(
              stream: c.smoothPosition(),
              initialData: c.position,
              builder: (context, snap) {
                final posMs = (snap.data ?? c.position).inMilliseconds;
                final sweep = ((posMs - lineStartMs) / lineSpanMs).clamp(0.0, 1.0);
                final lead = (sweep + 0.14).clamp(0.0, 1.0);
                return ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [
                      Colors.white,
                      Colors.white,
                      Colors.white.withValues(alpha: 0.56),
                      Colors.white.withValues(alpha: 0.56),
                    ],
                    stops: [0.0, sweep, lead, 1.0],
                  ).createShader(bounds),
                  child: Text(
                    current,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 27,
                      height: 1.22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.45,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.white.withValues(alpha: 0.24), blurRadius: 16)],
                    ),
                  ),
                );
              },
            ),
          ),
        if (next1.isNotEmpty) ...[
          const SizedBox(height: 10),
          glideLine(
            keyId: 'arc-next1-$idx',
            duration: const Duration(milliseconds: 460),
            child: Text(
              next1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.42),
              ),
            ),
          ),
        ],
        if (next2.isNotEmpty) ...[
          const SizedBox(height: 4),
          glideLine(
            keyId: 'arc-next2-$idx',
            duration: const Duration(milliseconds: 500),
            child: Text(
              next2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.26),
              ),
            ),
          ),
        ],
        if (rom != null && rom.isNotEmpty) ...[
          const SizedBox(height: 10),
          glideLine(
            keyId: 'arc-rom-$idx',
            duration: const Duration(milliseconds: 380),
            child: Text(
              rom,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CrescentFullscreenButton extends StatelessWidget {
  const _CrescentFullscreenButton({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final mode = VideoMode.instance..follow(PlayerScope.read(context));
    if (!LayoutPrefs.lightweight) mode.lookUp(track);
    return ListenableBuilder(
      listenable: Listenable.merge([mode, LayoutPrefs.instance]),
      builder: (context, _) {
        final hasVideo = !LayoutPrefs.lightweight && mode.on && mode.videoOf(track) != null;
        return IconButton(
          key: const ValueKey('crescent-fullscreen'),
          tooltip: hasVideo ? tr.watchVideo : tr.fullScreen,
          onPressed: () => openVideoFullView(context, lockLandscape: hasVideo ? null : false),
          icon: const AppIcon(Icons.fullscreen_rounded),
          iconSize: 20,
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: 0.42),
            foregroundColor: Colors.white,
            fixedSize: const Size.square(38),
            minimumSize: const Size.square(38),
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
          ),
        );
      },
    );
  }
}

class _VerticalTransportPills extends StatelessWidget {
  const _VerticalTransportPills({required this.track, required this.accent});

  final Track? track;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);

    return PlayerSelect<({bool playing, bool loading, bool canPlay, bool hasQueue, bool hasNext})>(
      select: (p) => (
        playing: p.isPlaying,
        loading: p.isBuffering && p.showsPlaying,
        canPlay: p.currentTrack != null,
        hasQueue: p.queue.isNotEmpty,
        hasNext: p.hasNext,
      ),
      builder: (context, t, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (buttonContext) => _ArcPillButton(
              key: const ValueKey('crescent-quick-more'),
              icon: Icons.more_vert_rounded,
              tooltip: tr.more,
              onTap: () => _showCrescentQuickControls(buttonContext, context, track, accent),
            ),
          ),
          const SizedBox(height: 10),
          _ArcPillButton(icon: Icons.fast_rewind_rounded, tooltip: tr.previous, onTap: t.hasQueue ? c.previous : null),
          const SizedBox(height: 10),
          _ArcPillButton(
            icon: t.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            tooltip: t.playing ? tr.pause : tr.play,
            loading: t.loading,
            highlighted: t.playing,
            iconSize: 26,
            onTap: t.canPlay ? c.togglePlay : null,
          ),
          const SizedBox(height: 10),
          _ArcPillButton(icon: Icons.fast_forward_rounded, tooltip: tr.next, onTap: t.hasNext ? c.next : null),
        ],
      ),
    );
  }
}

void _showCrescentQuickControls(BuildContext buttonContext, BuildContext playerContext, Track? track, Color accent) {
  final box = buttonContext.findRenderObject() as RenderBox?;
  final anchor = box != null && box.hasSize ? (box.localToGlobal(Offset.zero) & box.size) : null;
  Navigator.of(playerContext, rootNavigator: true).push(
    _CrescentQuickControlsRoute(
      anchor: anchor,
      playerContext: playerContext,
      track: track,
      accent: accent,
      barrierLabel: tr.close,
    ),
  );
}

class _CrescentQuickControlsRoute extends PopupRoute<void> {
  _CrescentQuickControlsRoute({
    required this.anchor,
    required this.playerContext,
    required this.track,
    required this.accent,
    required this.barrierLabel,
  });

  final Rect? anchor;
  final BuildContext playerContext;
  final Track? track;
  final Color accent;

  @override
  final String barrierLabel;

  @override
  Color get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => LayoutPrefs.dur(const Duration(milliseconds: 160));

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)),
        child: child,
      ),
    );
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final c = PlayerScope.read(playerContext);
    final shell = ShellScope.of(playerContext);
    final stageTone = Color.lerp(accent, const Color(0xFF120C10), 0.48)!;
    final pillBg = Color.lerp(stageTone, Colors.white, 0.16)!.withValues(alpha: 0.94);
    final activeBg = Color.lerp(stageTone, Colors.white, 0.28)!.withValues(alpha: 0.98);
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final a = anchor;
    // Stack directly above the ⋮ pill with identical alignment and spacing, no backdrop box.
    final right = a != null ? math.max(8.0, size.width - a.right) : 14.0;
    final bottom = a != null ? math.max(pad.bottom + 16.0, size.height - a.top + 10.0) : pad.bottom + 240.0;
    final maxHeight = math.max(120.0, size.height - bottom - pad.top - 12.0);

    void closeAnd(VoidCallback act) {
      Navigator.of(context).pop();
      if (playerContext.mounted) act();
    }

    return PlayerScope(
      controller: c,
      child: shell.wrap(
        Stack(
          children: [
            Positioned(
              right: right,
              bottom: bottom,
              child: Material(
                key: const ValueKey('crescent-quick-menu'),
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ArcPillButton(
                          key: const ValueKey('crescent-full-more'),
                          icon: Icons.more_horiz_rounded,
                          tooltip: tr.more,
                          background: pillBg,
                          onTap: track == null
                              ? null
                              : () => closeAnd(() => showPlayerMore(playerContext, closePlayer: true)),
                        ),
                        if (track != null && track!.isRemote && c.ytMusic.canEdit) ...[
                          const SizedBox(height: 10),
                          PlayerLike(
                            track: track!,
                            builder: (context, liked, toggle) => _ArcPillButton(
                              icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              tooltip: liked ? tr.removeFromLiked : tr.addToLiked,
                              highlighted: liked,
                              background: liked ? activeBg : pillBg,
                              onTap: toggle,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        PlayerSelect<({bool shuffle, bool hasQueue})>(
                          select: (p) => (shuffle: p.shuffle, hasQueue: p.queue.isNotEmpty),
                          builder: (context, s, _) => _ArcPillButton(
                            icon: Icons.shuffle_rounded,
                            tooltip: s.shuffle ? tr.disableShuffle : tr.enableShuffle,
                            highlighted: s.shuffle,
                            background: s.shuffle ? activeBg : pillBg,
                            onTap: s.hasQueue ? c.toggleShuffle : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PlayerSelect<({LoopMode loop, bool hasQueue})>(
                          select: (p) => (loop: p.loopMode, hasQueue: p.queue.isNotEmpty),
                          builder: (context, r, _) => _ArcPillButton(
                            icon: r.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                            tooltip: switch (r.loop) {
                              LoopMode.off => tr.enableRepeat,
                              LoopMode.all => tr.enableRepeatOne,
                              LoopMode.one => tr.disableRepeat,
                            },
                            highlighted: r.loop != LoopMode.off,
                            background: r.loop != LoopMode.off ? activeBg : pillBg,
                            onTap: r.hasQueue ? c.cycleLoopMode : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _ArcPillButton(
                          icon: Icons.queue_music_rounded,
                          tooltip: tr.queue,
                          background: pillBg,
                          onTap: () => closeAnd(shell.openQueue),
                        ),
                        const SizedBox(height: 10),
                        _ArcPillButton(
                          icon: Icons.volume_up_rounded,
                          tooltip: tr.volume,
                          background: pillBg,
                          onTap: () => closeAnd(() => showVolumePopup(playerContext)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArcPillButton extends StatefulWidget {
  const _ArcPillButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.loading = false,
    this.highlighted = false,
    this.background,
    this.iconSize = 22,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool loading;
  final bool highlighted;
  final Color? background;
  final double iconSize;

  @override
  State<_ArcPillButton> createState() => _ArcPillButtonState();
}

class _ArcPillButtonState extends State<_ArcPillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final bg = widget.background ?? Colors.white.withValues(alpha: widget.highlighted ? 0.28 : 0.16);
    return Tooltip(
      message: widget.tooltip,
      child: AnimatedScale(
        scale: _pressed ? 0.90 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: Material(
          color: bg,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: SizedBox(
              width: 54,
              height: 44,
              child: Center(
                child: widget.loading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : AppIcon(
                        widget.icon,
                        size: widget.iconSize,
                        color: Colors.white.withValues(alpha: enabled ? 0.96 : 0.38),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
