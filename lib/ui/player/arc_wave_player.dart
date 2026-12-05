import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
/// - Top artwork: swipe left/right for next/previous track, double-tap for full-screen MV or play/pause.
/// - Bottom stage: swipe up or swipe left for Queue, swipe right or tap lyrics for Lyrics, tap title/artist for More sheet.
class ArcWavePlayer extends StatefulWidget {
  const ArcWavePlayer({super.key, required this.track, required this.accent});

  final Track? track;
  final Color accent;

  @override
  State<ArcWavePlayer> createState() => _ArcWavePlayerState();
}

class _ArcWavePlayerState extends State<ArcWavePlayer> {
  Offset? _bottomDownPos;
  DateTime? _bottomDownTime;
  bool _arcRevealed = true;
  bool _scrubbing = false;
  Timer? _arcHideTimer;

  @override
  void initState() {
    super.initState();
    _scheduleArcHide();
  }

  @override
  void dispose() {
    _arcHideTimer?.cancel();
    super.dispose();
  }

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

  void _onArtworkHorizontalEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 260) return;
    final c = PlayerScope.read(context);
    if (v < 0 && c.hasNext) {
      HapticFeedback.lightImpact();
      c.next();
    } else if (v > 0 && c.queue.isNotEmpty) {
      HapticFeedback.lightImpact();
      c.previous();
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

  void _onBottomHorizontalEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 260) return;
    final shell = ShellScope.of(context);
    HapticFeedback.selectionClick();
    if (v < 0) {
      shell.openQueue();
    } else {
      shell.openLyrics();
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

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final accent = widget.accent;
    final top = Color.lerp(accent, const Color(0xFF181116), 0.34)!;
    final mid = Color.lerp(accent, const Color(0xFF120C10), 0.48)!;
    final bot = Color.lerp(accent, const Color(0xFF0A0709), 0.62)!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final pad = MediaQuery.paddingOf(context);
        // Curve geometry shared between the artwork clip and the interactive arc seek bar.
        final startY = h * 0.525;
        final ctrlX = w * 0.58;
        final ctrlY = h * 0.545;
        final endY = h * 0.345;

        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [top, mid, bot],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Interactive curved arc seek bar placed UNDER the top artwork ClipPath so when idle
              // during playback it smoothly tucks away behind the curved cover edge.
              Positioned.fill(
                child: _CurvedArcSeekBar(
                  startY: startY + 22,
                  ctrlX: ctrlX,
                  ctrlY: ctrlY + 22,
                  endY: endY + 22,
                  revealed: _arcRevealed,
                  onReveal: _revealArc,
                  onScrubbingChanged: _onScrubbingChanged,
                ),
              ),

              // 2. Soft curved drop shadow cast by the diagonal artwork onto the stage below.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: h * 0.64,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _DiagonalArcShadowPainter(
                      startY: startY,
                      ctrlX: ctrlX,
                      ctrlY: ctrlY,
                      endY: endY,
                    ),
                  ),
                ),
              ),

              // 3. Edge-to-edge top artwork (or music video) clipped by the sweeping diagonal arc.
              // GestureDetector sits inside ClipPath so taps below the curve still reach the seek bar.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: h * 0.58,
                child: ClipPath(
                  clipper: _DiagonalArcClipper(
                    startY: startY,
                    ctrlX: ctrlX,
                    ctrlY: ctrlY,
                    endY: endY,
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _revealArc,
                    onHorizontalDragEnd: _onArtworkHorizontalEnd,
                    onDoubleTap: _onArtworkDoubleTap,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (track != null)
                          Artwork(track: track, size: math.max(w, h * 0.58), radius: 0)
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

              // 3. Bottom-left live synced lyrics + track title & artist.
              // Gestures: tap lyrics -> Lyrics, swipe right -> Lyrics, swipe left / swipe up -> Queue, tap title -> More sheet.
              Positioned(
                left: 24,
                right: 92,
                top: startY + 46,
                bottom: pad.bottom + 24,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _onBottomPointerDown,
                  onPointerUp: _onBottomPointerUp,
                  onPointerCancel: (_) {
                    _bottomDownPos = null;
                    _bottomDownTime = null;
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragEnd: _onBottomHorizontalEnd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => ShellScope.of(context).openLyrics(),
                            child: track != null
                                ? KineticLyricsMode(
                                    track: track,
                                    accent: accent,
                                    embedded: true,
                                    compact: true,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: track != null ? () => showPlayerMore(context, closePlayer: true) : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track?.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                              const SizedBox(height: 2),
                              MarqueeText(
                                track?.title ?? tr.nothingPlaying,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: Colors.white,
                                ),
                              ),
                              // Under the title, its inset pulled back so the codec lines up with the words above.
                              if (LayoutPrefs.instance.showQualityBadge)
                                Transform.translate(offset: const Offset(-6, 0), child: const QualityBadge(onDark: true)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 4. Bottom-right vertical stack of translucent Material You transport pills.
              Positioned(
                right: 18,
                bottom: pad.bottom + 22,
                child: _VerticalTransportPills(track: track),
              ),

              // 5. Top drag handle: it bends into a down arrow as the player is pulled down, and a tap closes it.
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
                        child: AnimatedBuilder(
                          animation: ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation,
                          builder: (context, _) => CustomPaint(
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
            ],
          ),
        );
      },
    );
  }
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
  const _DiagonalArcClipper({
    required this.startY,
    required this.ctrlX,
    required this.ctrlY,
    required this.endY,
  });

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

class _DiagonalArcShadowPainter extends CustomPainter {
  const _DiagonalArcShadowPainter({
    required this.startY,
    required this.ctrlX,
    required this.ctrlY,
    required this.endY,
  });

  final double startY;
  final double ctrlX;
  final double ctrlY;
  final double endY;

  @override
  void paint(Canvas canvas, Size size) {
    final curve = Path()
      ..moveTo(-12, startY + 5)
      ..quadraticBezierTo(ctrlX, ctrlY + 6, size.width + 12, endY + 5);

    // Wide ambient shadow beneath the curved cover edge.
    canvas.drawPath(
      curve,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    // Tighter contact shadow right along the arc rim for crisp depth.
    canvas.drawPath(
      curve,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(_DiagonalArcShadowPainter old) =>
      old.startY != startY || old.ctrlX != ctrlX || old.ctrlY != ctrlY || old.endY != endY;
}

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
        final fullPath = _fullArcPath(w);
        final metrics = fullPath.computeMetrics().toList();
        final metric = metrics.isNotEmpty ? metrics.first : null;
        final totalLen = metric?.length ?? 1.0;
        final leftCenterOff = math.max(24.0, totalLen * _trimStart - 25.0);
        final rightCenterOff = math.min(math.max(0.0, totalLen - 24.0), totalLen * _trimEnd + 25.0);
        final leftTangent = metric?.getTangentForOffset(leftCenterOff);
        final rightTangent = metric?.getTangentForOffset(rightCenterOff);
        final leftPt = leftTangent?.position ?? _pointAt(_trimStart, w);
        final rightPt = rightTangent?.position ?? _pointAt(_trimEnd, w);
        final leftAngle = leftTangent != null
            ? math.atan2(leftTangent.vector.dy, leftTangent.vector.dx)
            : 0.0;
        final rightAngle = rightTangent != null
            ? math.atan2(rightTangent.vector.dy, rightTangent.vector.dx)
            : 0.0;

        return PlayerSelect<bool>(
          select: (p) => p.isPlaying,
          builder: (context, playing, _) {
            // Tuck smoothly behind the cover when playing and idle; stay visible when revealed, scrubbing, or paused.
            final visible = widget.revealed || _scrub != null || !playing;
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: visible ? 1.0 : 0.0),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeInOutCubicEmphasized,
              builder: (context, t, child) => Transform.translate(
                // Slides -32px upward right behind the curved cover edge when tucked away.
                offset: Offset(0, (1.0 - t) * -32.0),
                child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
              ),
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
                              fullPath: fullPath,
                              trimStart: _trimStart,
                              trimEnd: _trimEnd,
                              progress: progress,
                              scrubbing: _scrub != null,
                            ),
                          ),
                        ),
                      ),
                        // Left elapsed timestamp sitting along the curve continuation & tilted to match the arc tangent.
                        Positioned(
                          left: leftPt.dx - 24,
                          top: leftPt.dy - 10,
                          width: 48,
                          height: 20,
                          child: IgnorePointer(
                            child: Transform.rotate(
                              angle: leftAngle,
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
                        // Right total duration timestamp sitting along the curve continuation & tilted to match the arc tangent.
                        Positioned(
                          left: rightPt.dx - 24,
                          top: rightPt.dy - 10,
                          width: 48,
                          height: 20,
                          child: IgnorePointer(
                            child: Transform.rotate(
                              angle: rightAngle,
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
                      ],
                    );
                  },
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
    required this.fullPath,
    required this.trimStart,
    required this.trimEnd,
    required this.progress,
    required this.scrubbing,
  });

  final Path fullPath;
  final double trimStart;
  final double trimEnd;
  final double progress;
  final bool scrubbing;

  @override
  void paint(Canvas canvas, Size size) {
    final metrics = fullPath.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final startLen = metric.length * trimStart;
    final endLen = metric.length * trimEnd;
    final span = math.max(1.0, endLen - startLen);

    final trackPath = metric.extractPath(startLen, endLen);
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = scrubbing ? 7.0 : 5.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(trackPath, trackPaint);

    if (progress <= 0.002) return;
    final activeEnd = startLen + span * progress.clamp(0.0, 1.0);
    final activePath = metric.extractPath(startLen, activeEnd);

    final activePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = scrubbing ? 7.4 : 5.6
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
  bool shouldRepaint(_ArcTrackPainter old) =>
      old.progress != progress || old.scrubbing != scrubbing || old.fullPath != fullPath;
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
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.32),
            ),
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
    final lineEndMs = currentLine.end?.inMilliseconds ??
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
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topLeft,
          children: [...previousChildren, ?currentChild],
        ),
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
                      shadows: [
                        Shadow(color: Colors.white.withValues(alpha: 0.24), blurRadius: 16),
                      ],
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

class _VerticalTransportPills extends StatelessWidget {
  const _VerticalTransportPills({required this.track});

  final Track? track;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final shell = ShellScope.of(context);

    return PlayerSelect<({bool playing, bool loading, bool canPlay, bool hasQueue, bool hasNext})>(
      select: (p) => (
        playing: p.isPlaying,
        loading: p.isBuffering && p.showsPlaying,
        canPlay: p.currentTrack != null,
        hasQueue: p.queue.isNotEmpty,
        hasNext: p.hasNext,
      ),
      builder: (context, t, _) {
        final topButton = track != null && track!.isRemote && c.ytMusic.canEdit
            ? PlayerLike(
                track: track!,
                builder: (context, liked, toggle) => _ArcPillButton(
                  icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  tooltip: liked ? tr.removeFromLiked : tr.addToLiked,
                  highlighted: liked,
                  onTap: toggle,
                ),
              )
            : _ArcPillButton(
                icon: Icons.queue_music_rounded,
                tooltip: tr.queue,
                onTap: shell.openQueue,
              );

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ArcPillButton(
              icon: Icons.more_vert_rounded,
              tooltip: tr.more,
              onTap: () => showPlayerMore(context, closePlayer: true),
            ),
            const SizedBox(height: 10),
            _ArcPillButton(
              icon: Icons.volume_up_rounded,
              tooltip: tr.volume,
              onTap: () => showVolumePopup(context),
            ),
            const SizedBox(height: 10),
            topButton,
            const SizedBox(height: 10),
            _ArcPillButton(
              icon: Icons.fast_rewind_rounded,
              tooltip: tr.previous,
              onTap: t.hasQueue ? c.previous : null,
            ),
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
            _ArcPillButton(
              icon: Icons.fast_forward_rounded,
              tooltip: tr.next,
              onTap: t.hasNext ? c.next : null,
            ),
          ],
        );
      },
    );
  }
}

class _ArcPillButton extends StatefulWidget {
  const _ArcPillButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.loading = false,
    this.highlighted = false,
    this.iconSize = 22,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool loading;
  final bool highlighted;
  final double iconSize;

  @override
  State<_ArcPillButton> createState() => _ArcPillButtonState();
}

class _ArcPillButtonState extends State<_ArcPillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final bg = Colors.white.withValues(alpha: widget.highlighted ? 0.28 : 0.16);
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
