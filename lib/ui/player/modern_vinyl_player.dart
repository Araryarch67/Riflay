import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../pages/lyrics_page.dart' show LyricsExtrasButtons, LyricsView;
import '../shell_scope.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/marquee_text.dart';
import '../widgets/signal_path.dart';
import 'expanded_modes.dart' show VinylDeck;
import 'more_sheet.dart';
import 'player_parts.dart';

/// Modern editorial full-screen Vinyl Now Playing layout:
/// an oversized glossy vinyl record bleeding off the top-left edge, a minimalist brushed-silver
/// straight tonearm anchored in the top-right corner, translucent vertical pill transport controls
/// along the right edge, bold title + codec badge at the bottom, and a live synced-lyrics bar.
class ModernVinylPlayer extends StatefulWidget {
  const ModernVinylPlayer({super.key, required this.track, required this.accent});

  final Track? track;
  final Color accent;

  @override
  State<ModernVinylPlayer> createState() => _ModernVinylPlayerState();
}

class _ModernVinylPlayerState extends State<ModernVinylPlayer> with TickerProviderStateMixin {
  /// 0.0 = half-peeking lyrics bar at bottom, 1.0 = full-screen scrollable Lyrics sheet.
  late final AnimationController _lyricsSheet = AnimationController(
    vsync: this,
    duration: LayoutPrefs.dur(const Duration(milliseconds: 440)),
    reverseDuration: LayoutPrefs.dur(const Duration(milliseconds: 340)),
  );
  static const _morphCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Horizontal drag offset on the vinyl disc for interactive swipe-to-skip.
  late final AnimationController _discSwipe = AnimationController.unbounded(vsync: this);
  bool _discPressed = false;

  @override
  void dispose() {
    _lyricsSheet.dispose();
    _discSwipe.dispose();
    super.dispose();
  }

  void _openLyricsSheet() {
    if (widget.track == null) return;
    HapticFeedback.selectionClick();
    _lyricsSheet.animateTo(1.0, curve: _morphCurve);
  }

  void _closeLyricsSheet() {
    HapticFeedback.selectionClick();
    _lyricsSheet.animateTo(0.0, curve: _morphCurve);
  }

  void _onLyricsDragUpdate(DragUpdateDetails d, double travel) {
    if (widget.track == null || travel <= 0) return;
    _lyricsSheet.value = (_lyricsSheet.value - d.delta.dy / travel).clamp(0.0, 1.0);
  }

  void _onLyricsDragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v < -240 || (_lyricsSheet.value > 0.22 && v <= 240)) {
      _lyricsSheet.animateTo(1.0, curve: _morphCurve);
    } else {
      _lyricsSheet.animateTo(0.0, curve: _morphCurve);
    }
  }

  void _onLyricsDragCancel() {
    if (_lyricsSheet.value > 0.25) {
      _lyricsSheet.animateTo(1.0, curve: _morphCurve);
    } else {
      _lyricsSheet.animateTo(0.0, curve: _morphCurve);
    }
  }

  void _onDiscDragUpdate(DragUpdateDetails d) {
    if (widget.track == null) return;
    _discSwipe.value = (_discSwipe.value + d.delta.dx * 0.55).clamp(-120.0, 120.0);
  }

  void _onDiscDragEnd(DragEndDetails d) {
    final c = PlayerScope.read(context);
    final v = d.primaryVelocity ?? 0;
    final dx = _discSwipe.value;
    if (dx < -54 || v < -420) {
      HapticFeedback.lightImpact();
      c.next();
    } else if (dx > 54 || v > 420) {
      HapticFeedback.lightImpact();
      c.previous();
    }
    _discSwipe.animateTo(0.0, duration: LayoutPrefs.dur(const Duration(milliseconds: 280)), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final accent = widget.accent;
    final pad = MediaQuery.paddingOf(context);

    // Deep ambient charcoal-tinted backdrop derived from the cover's accent color.
    final topTint = Color.lerp(accent, const Color(0xFF16131C), 0.78)!;
    final midTint = Color.lerp(accent, const Color(0xFF1B1622), 0.72)!;
    final bottomTint = Color.lerp(accent, const Color(0xFF111015), 0.86)!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // Oversized vinyl disc bleeding past the top and left edges of the viewport.
        final discSize = math.min(w * 1.34, h * 0.68);
        final discLeft = -discSize * 0.34;
        final discTop = pad.top - discSize * 0.08;
        final collapsedLyricsH = pad.bottom + 52.0;
        final travel = math.max(120.0, h - collapsedLyricsH);

        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [topTint, midTint, bottomTint],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Main vinyl player stage — vinyl glides up & scales back cleanly as the lyrics sheet morphs open.
              AnimatedBuilder(
                animation: _lyricsSheet,
                builder: (context, child) {
                  final t = _lyricsSheet.value;
                  return Transform.translate(
                    offset: Offset(0, -t * 32),
                    child: Transform.scale(
                      scale: 1.0 - t * 0.08,
                      child: Opacity(opacity: (1.0 - t * 0.72).clamp(0.0, 1.0), child: child),
                    ),
                  );
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Oversized off-center spinning vinyl disc: tap to play/pause, swipe horizontally to skip tracks.
                    Positioned(
                      left: discLeft,
                      top: discTop,
                      width: discSize,
                      height: discSize,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapDown: (_) => setState(() => _discPressed = true),
                        onTapUp: (_) => setState(() => _discPressed = false),
                        onTapCancel: () => setState(() => _discPressed = false),
                        onTap: track == null
                            ? null
                            : () {
                                HapticFeedback.mediumImpact();
                                PlayerScope.read(context).togglePlay();
                              },
                        onHorizontalDragUpdate: _onDiscDragUpdate,
                        onHorizontalDragEnd: _onDiscDragEnd,
                        onHorizontalDragCancel: () => _discSwipe.animateTo(
                          0.0,
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 240)),
                          curve: Curves.easeOutCubic,
                        ),
                        child: AnimatedScale(
                          scale: _discPressed ? 0.975 : 1.0,
                          duration: LayoutPrefs.dur(const Duration(milliseconds: 140)),
                          curve: Curves.easeOutCubic,
                          child: AnimatedBuilder(
                            animation: _discSwipe,
                            builder: (context, child) {
                              final dx = _discSwipe.value;
                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: Transform.rotate(angle: dx * 0.0018, child: child),
                              );
                            },
                            child: VinylDeck(track: track, size: discSize, modern: true),
                          ),
                        ),
                      ),
                    ),

                    // Modern minimalist tonearm in the top-right corner reaching onto the outer vinyl groove.
                    Positioned(
                      right: 4,
                      top: pad.top - 4,
                      width: math.min(w * 0.38, 168),
                      height: math.min(h * 0.52, discSize * 0.84),
                      child: const _ModernTonearm(),
                    ),

                    // Top-center drag handle.
                    Positioned(
                      top: pad.top + 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).maybePop(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                            child: Semantics(
                              button: true,
                              label: tr.close,
                              child: Container(
                                width: 108,
                                height: 4.5,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Right-edge controls & bottom metadata fade out early so they never bleed behind the rising sheet.
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _lyricsSheet,
                        builder: (context, child) => IgnorePointer(
                          ignoring: _lyricsSheet.value > 0.05,
                          child: Opacity(opacity: (1.0 - _lyricsSheet.value * 5.0).clamp(0.0, 1.0), child: child),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              right: 16,
                              bottom: pad.bottom + 188,
                              child: _VinylRightControls(track: track, accent: accent),
                            ),
                            Positioned(
                              left: 16,
                              right: 16,
                              bottom: pad.bottom + 62,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _VinylTrackFooter(track: track),
                                  const SizedBox(height: 6),
                                  const SeekBar(phonePlayer: true),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Morphing lyrics sheet: half-peeking bar at rest (t=0), drag up or tap to morph into an opaque full-screen drawer (t=1).
              AnimatedBuilder(
                animation: _lyricsSheet,
                builder: (context, _) {
                  final t = _lyricsSheet.value;
                  final inset = 16.0 * (1.0 - t);
                  final sheetHeight = collapsedLyricsH + (h - collapsedLyricsH) * t;
                  final topRadius = 22.0 * (1.0 - t);
                  final solidSurface = Color.lerp(midTint, const Color(0xFF0E0D12), 0.32)!;
                  // Quickly turn opaque as soon as dragging starts so nothing behind the card ever bleeds through.
                  final fillT = (t / 0.14).clamp(0.0, 1.0);
                  final bgColor = Color.lerp(
                    Colors.white.withValues(alpha: 0.08),
                    solidSurface,
                    Curves.easeOut.transform(fillT),
                  )!;
                  final borderAlpha = (0.08 * (1.0 - t)).clamp(0.0, 0.08);
                  final lift = math.sin(t * math.pi);
                  return Positioned(
                    left: inset,
                    right: inset,
                    bottom: 0,
                    height: sheetHeight,
                    child: GestureDetector(
                      // Persistent drag recognizer outside conditional children so it is never unmounted mid-drag.
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragUpdate: t < 0.98 ? (d) => _onLyricsDragUpdate(d, travel) : null,
                      onVerticalDragEnd: t < 0.98 ? _onLyricsDragEnd : null,
                      onVerticalDragCancel: t < 0.98 ? _onLyricsDragCancel : null,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
                          boxShadow: lift > 0.01
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.50 * lift),
                                    blurRadius: 32 * lift,
                                    offset: Offset(0, -8 * lift),
                                  ),
                                ]
                              : null,
                        ),
                        child: Material(
                          color: bgColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(topRadius)),
                            side: borderAlpha > 0.002
                                ? BorderSide(color: Colors.white.withValues(alpha: borderAlpha))
                                : BorderSide.none,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Collapsed single-line preview bar (visible when t < 0.18).
                              if (t < 0.18)
                                Opacity(
                                  opacity: (1.0 - t / 0.18).clamp(0.0, 1.0),
                                  child: _VinylLyricsBar(track: track, onTap: _openLyricsSheet),
                                ),
                              // Expanded full-screen scrollable Lyrics view (mounted only while opening/open).
                              if (t > 0.04 && track != null)
                                Opacity(
                                  opacity: ((t - 0.12) / 0.35).clamp(0.0, 1.0),
                                  child: Column(
                                    children: [
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onVerticalDragUpdate: (d) => _onLyricsDragUpdate(d, travel),
                                        onVerticalDragEnd: _onLyricsDragEnd,
                                        onVerticalDragCancel: _onLyricsDragCancel,
                                        child: Padding(
                                          padding: EdgeInsets.fromLTRB(12, pad.top + 8, 12, 6),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 40,
                                                height: 4,
                                                margin: const EdgeInsets.only(bottom: 8),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withValues(alpha: 0.35),
                                                  borderRadius: BorderRadius.circular(2),
                                                ),
                                              ),
                                              Row(
                                                children: [
                                                  IconButton(
                                                    tooltip: tr.close,
                                                    color: Colors.white,
                                                    onPressed: _closeLyricsSheet,
                                                    icon: const AppIcon(Icons.keyboard_arrow_down_rounded),
                                                  ),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          track.title,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                                            color: Colors.white,
                                                            fontWeight: FontWeight.w800,
                                                          ),
                                                        ),
                                                        if (track.artist.isNotEmpty)
                                                          Text(
                                                            track.artist,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: Theme.of(context).textTheme.bodySmall
                                                                ?.copyWith(color: Colors.white.withValues(alpha: 0.68)),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  LyricsExtrasButtons(key: ValueKey(track.id), track: track),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Expanded(child: LyricsView(track: track)),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Top-right minimalist vertical capsule plinth with a straight brushed-silver tonearm,
/// dark matte rectangular headshell, and silver stylus tip. Rotates onto the outer groove
/// when playing and rests slightly outward when paused.
class _ModernTonearm extends StatelessWidget {
  const _ModernTonearm();

  @override
  Widget build(BuildContext context) => PlayerSelect<bool>(
    select: (c) => c.showsPlaying,
    builder: (context, playing, _) => LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final plinthW = (w * 0.46).clamp(56.0, 78.0);
        final plinthH = (plinthW * 1.95).clamp(108.0, 152.0);
        final pivotX = w - plinthW * 0.52;
        final pivotY = plinthW * 0.46;
        final pivotAlign = Alignment((pivotX / w) * 2 - 1, (pivotY / h) * 2 - 1);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Matte dark rounded-capsule base plinth.
            Positioned(
              right: 2,
              top: 0,
              width: plinthW,
              height: plinthH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0D11),
                  borderRadius: BorderRadius.circular(plinthW * 0.5),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 20, offset: const Offset(0, 8)),
                  ],
                ),
              ),
            ),
            // Pivoting straight metallic tonearm + dark rectangular headshell.
            Positioned.fill(
              child: RepaintBoundary(
                child: AnimatedRotation(
                  turns: playing ? 0.0 : -0.028,
                  alignment: pivotAlign,
                  duration: LayoutPrefs.dur(const Duration(milliseconds: 520)),
                  curve: Curves.easeInOutCubic,
                  child: CustomPaint(painter: _ModernTonearmPainter(pivot: Offset(pivotX, pivotY))),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _ModernTonearmPainter extends CustomPainter {
  const _ModernTonearmPainter({required this.pivot});

  final Offset pivot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final armEnd = Offset(w * 0.48, h * 0.78);
    final headDir = (armEnd - pivot).direction;

    // 1. Soft cast shadow below the arm and headshell.
    canvas.save();
    canvas.translate(5, 8);
    canvas.drawLine(
      pivot,
      armEnd,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.restore();

    // 2. Straight brushed-silver cylindrical arm tube.
    final tubeRect = Rect.fromPoints(pivot, armEnd).inflate(8);
    canvas.drawLine(
      pivot,
      armEnd,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF8C929C), Color(0xFFE7EAEE), Color(0xFFB4BAC4), Color(0xFF6B7079)],
          stops: [0.0, 0.35, 0.72, 1.0],
        ).createShader(tubeRect)
        ..strokeWidth = 8.2
        ..strokeCap = StrokeCap.round,
    );

    // 3. Dark matte top gimbal collar + square housing over the pivot.
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(headDir - math.pi / 2);
    final housing = RRect.fromRectAndRadius(const Rect.fromLTWH(-22, -16, 44, 24), const Radius.circular(6));
    canvas.drawRRect(
      housing,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF282930), Color(0xFF14151A)],
        ).createShader(housing.outerRect),
    );
    canvas.drawRRect(
      housing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.1),
    );
    // Small neck sleeve where the tube leaves the gimbal.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-7, 6, 14, 14), const Radius.circular(3)),
      Paint()..color = const Color(0xFF18191F),
    );
    canvas.restore();

    // 4. Minimalist dark rectangular headshell + silver stylus needle.
    canvas.save();
    canvas.translate(armEnd.dx, armEnd.dy);
    canvas.rotate(headDir - math.pi / 2 + 0.36);

    // Headshell cast shadow.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -1, 28, 56), const Radius.circular(5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // Silver stylus tip protruding from the front-right corner.
    canvas.drawLine(
      const Offset(8, 44),
      const Offset(18, 56),
      Paint()
        ..color = const Color(0xFFDCE1E8)
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );

    // Matte charcoal rectangular headshell body.
    final head = RRect.fromRectAndRadius(const Rect.fromLTWH(-13, -4, 26, 52), const Radius.circular(5));
    canvas.drawRRect(
      head,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF27282F), Color(0xFF131418)],
        ).createShader(head.outerRect),
    );
    canvas.drawRRect(
      head,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.1),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ModernTonearmPainter old) => old.pivot != pivot;
}

class _VinylRightControls extends StatefulWidget {
  const _VinylRightControls({required this.track, required this.accent});

  final Track? track;
  final Color accent;

  @override
  State<_VinylRightControls> createState() => _VinylRightControlsState();
}

class _VinylRightControlsState extends State<_VinylRightControls> {
  final _moreKey = GlobalKey();

  void _openQuickControls() {
    HapticFeedback.lightImpact();
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    final anchor = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;
    Navigator.of(context).push(
      _VinylQuickControlsRoute(playerContext: context, track: widget.track, accent: widget.accent, anchor: anchor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final track = widget.track;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: _moreKey,
          child: _VinylPillButton(
            key: const ValueKey('vinyl-quick-more'),
            icon: Icons.more_vert_rounded,
            tooltip: tr.more,
            onTap: _openQuickControls,
          ),
        ),
        const SizedBox(height: 10),
        _VinylPillButton(
          key: const ValueKey('vinyl-prev'),
          icon: Icons.fast_rewind_rounded,
          tooltip: tr.previous,
          onTap: track == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  c.previous();
                },
        ),
        const SizedBox(height: 10),
        PlayerSelect<bool>(
          select: (c) => c.showsPlaying,
          builder: (context, playing, _) => _VinylPillButton(
            key: const ValueKey('vinyl-play-pause'),
            icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            tooltip: playing ? tr.pause : tr.play,
            onTap: track == null
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    c.togglePlay();
                  },
          ),
        ),
        const SizedBox(height: 10),
        _VinylPillButton(
          key: const ValueKey('vinyl-next'),
          icon: Icons.fast_forward_rounded,
          tooltip: tr.next,
          onTap: track == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  c.next();
                },
        ),
      ],
    );
  }
}

/// First-stage More popup for Modern Vinyl: stacks Volume, Queue, Repeat, Shuffle, Like,
/// and the second-stage More pill vertically upward right above the ⋮ button.
class _VinylQuickControlsRoute extends PopupRoute<void> {
  _VinylQuickControlsRoute({
    required this.playerContext,
    required this.track,
    required this.accent,
    required this.anchor,
  });

  final BuildContext playerContext;
  final Track? track;
  final Color accent;
  final Rect? anchor;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => tr.close;

  @override
  Duration get transitionDuration => LayoutPrefs.dur(const Duration(milliseconds: 180));

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;

  /// Staggered bottom-to-top bloom morph for item [step] (0 = closest to ⋮, [total]-1 = top).
  static Widget _morphItem(Animation<double> animation, int step, int total, Widget child) {
    final start = (step / math.max(1, total) * 0.35).clamp(0.0, 0.5);
    final end = (start + 0.65).clamp(start + 0.1, 1.0);
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(start, end, curve: Easing.emphasizedDecelerate),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero)),
        child: ScaleTransition(scale: curved.drive(Tween<double>(begin: 0.72, end: 1.0)), child: child),
      ),
    );
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final c = PlayerScope.read(playerContext);
    final shell = ShellScope.of(playerContext);
    final stageTone = Color.lerp(accent, const Color(0xFF141318), 0.78)!;
    final pillBg = Color.lerp(stageTone, Colors.white, 0.14)!.withValues(alpha: 0.90);
    final activeBg = Color.lerp(stageTone, Colors.white, 0.26)!.withValues(alpha: 0.95);
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final a = anchor;
    // Stack directly above the ⋮ pill with identical alignment and spacing, no backdrop box.
    final right = a != null ? math.max(8.0, size.width - a.right) : 16.0;
    final bottom = a != null ? math.max(pad.bottom + 16.0, size.height - a.top + 10.0) : pad.bottom + 240.0;
    final maxHeight = math.max(120.0, size.height - bottom - pad.top - 12.0);

    void closeAnd(VoidCallback act) {
      Navigator.of(context).pop();
      if (playerContext.mounted) act();
    }

    final items = <Widget>[
      _VinylPillButton(
        key: const ValueKey('vinyl-full-more'),
        icon: Icons.more_horiz_rounded,
        tooltip: tr.more,
        background: pillBg,
        onTap: track == null ? null : () => closeAnd(() => showPlayerMore(playerContext, closePlayer: true)),
      ),
      if (track != null && track!.isRemote && c.ytMusic.canEdit)
        PlayerLike(
          track: track!,
          builder: (context, liked, toggle) => _VinylPillButton(
            key: const ValueKey('vinyl-like'),
            icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            tooltip: liked ? tr.removeFromLiked : tr.addToLiked,
            active: liked,
            background: liked ? activeBg : pillBg,
            onTap: toggle,
          ),
        ),
      PlayerSelect<({bool shuffle, bool hasQueue})>(
        select: (p) => (shuffle: p.shuffle, hasQueue: p.queue.isNotEmpty),
        builder: (context, s, _) => _VinylPillButton(
          icon: Icons.shuffle_rounded,
          tooltip: s.shuffle ? tr.disableShuffle : tr.enableShuffle,
          active: s.shuffle,
          background: s.shuffle ? activeBg : pillBg,
          onTap: s.hasQueue ? c.toggleShuffle : null,
        ),
      ),
      PlayerSelect<({LoopMode loop, bool hasQueue})>(
        select: (p) => (loop: p.loopMode, hasQueue: p.queue.isNotEmpty),
        builder: (context, r, _) => _VinylPillButton(
          icon: r.loop == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
          tooltip: switch (r.loop) {
            LoopMode.off => tr.enableRepeat,
            LoopMode.all => tr.enableRepeatOne,
            LoopMode.one => tr.disableRepeat,
          },
          active: r.loop != LoopMode.off,
          background: r.loop != LoopMode.off ? activeBg : pillBg,
          onTap: r.hasQueue ? c.cycleLoopMode : null,
        ),
      ),
      _VinylPillButton(
        icon: Icons.queue_music_rounded,
        tooltip: tr.queue,
        background: pillBg,
        onTap: () => closeAnd(shell.openQueue),
      ),
      _VinylPillButton(
        icon: Icons.volume_up_rounded,
        tooltip: tr.volume,
        background: pillBg,
        onTap: () => closeAnd(() => showVolumePopup(playerContext)),
      ),
    ];

    return PlayerScope(
      controller: c,
      child: shell.wrap(
        Stack(
          children: [
            Positioned(
              right: right,
              bottom: bottom,
              child: Material(
                key: const ValueKey('vinyl-quick-menu'),
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _morphItem(animation, items.length - 1 - i, items.length, items[i]),
                        ],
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

class _VinylPillButton extends StatelessWidget {
  const _VinylPillButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final radius = BorderRadius.circular(active ? 15 : 23);
    return Tooltip(
      message: tooltip,
      child: AnimatedContainer(
        duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
        curve: Curves.easeOutCubic,
        width: 60,
        height: 46,
        decoration: BoxDecoration(
          color: background ?? Colors.white.withValues(alpha: active ? 0.22 : 0.12),
          borderRadius: radius,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: AppIcon(icon, size: 24, color: Colors.white.withValues(alpha: enabled ? 0.94 : 0.35)),
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylTrackFooter extends StatelessWidget {
  const _VinylTrackFooter({required this.track});

  final Track? track;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Tooltip(
          message: tr.more,
          child: Material(
            color: Colors.white.withValues(alpha: 0.12),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('vinyl-more'),
              onTap: track != null ? () => showPlayerMore(context, closePlayer: true) : null,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Center(child: AppIcon(Icons.keyboard_arrow_up_rounded, size: 22, color: Colors.white)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: track != null ? () => showPlayerMore(context, closePlayer: true) : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: MarqueeText(
                        track?.title ?? tr.nothingPlaying,
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                    if (track != null && LayoutPrefs.instance.showQualityBadge) ...[
                      const SizedBox(width: 8),
                      const QualityBadge(onDark: true, alignment: Alignment.centerLeft),
                    ],
                  ],
                ),
                if (track != null && track!.artist.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    track!.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.68),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom single-line synced lyric preview inside the morphing lyrics sheet.
class _VinylLyricsBar extends StatefulWidget {
  const _VinylLyricsBar({required this.track, required this.onTap});

  final Track? track;
  final VoidCallback onTap;

  @override
  State<_VinylLyricsBar> createState() => _VinylLyricsBarState();
}

class _VinylLyricsBarState extends State<_VinylLyricsBar> {
  List<LyricLine> _lines = const [];
  String? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_VinylLyricsBar old) {
    super.didUpdateWidget(old);
    if (old.track?.id != widget.track?.id) _load();
  }

  void _load() {
    final track = widget.track;
    _loadedFor = track?.id;
    if (track == null) {
      _lines = const [];
      return;
    }
    _lines = LyricsService.loaded(track)?.lines ?? const [];
    if (_lines.isNotEmpty) return;
    unawaited(
      LyricsService.forPlayback(track, null).then((l) {
        if (!mounted || _loadedFor != track.id) return;
        final lines = l.lines;
        if (lines.isNotEmpty) setState(() => _lines = lines);
      }),
    );
  }

  String? _lineAt(Duration pos) {
    if (_lines.isEmpty) return null;
    final ms = pos.inMilliseconds;
    String? current;
    for (final line in _lines) {
      if (line.time.inMilliseconds <= ms) {
        if (line.text.trim().isNotEmpty) current = line.text.trim();
      } else {
        break;
      }
    }
    return current ?? _lines.firstWhere((l) => l.text.trim().isNotEmpty, orElse: () => _lines.first).text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return InkWell(
      key: const ValueKey('vinyl-lyrics-bar'),
      onTap: widget.track != null ? widget.onTap : null,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 12, 18, bottomPad + 6),
        child: StreamBuilder<Duration>(
          stream: c.lyricsPosition(),
          initialData: c.player.position,
          builder: (context, snap) {
            final line = _lineAt(snap.data ?? Duration.zero);
            return Text(
              line != null && line.isNotEmpty ? line : tr.lyrics,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium?.copyWith(
                color: Colors.white.withValues(alpha: line != null && line.isNotEmpty ? 0.92 : 0.5),
                fontWeight: FontWeight.w700,
              ),
            );
          },
        ),
      ),
    );
  }
}
