import 'dart:math' as math;

import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../platform/host.dart';

/// Mouse-wheel scrolling that glides instead of jumping a notch at a time.
///
/// Flutter applies each wheel tick instantly on desktop, which reads as stutter. Here a tick moves a target and the
/// list eases towards it every frame (as Lenis does on the web): ticks that arrive mid-glide only move the target, so
/// a fast spin stays one continuous motion instead of restarting at each notch. Touch, trackpad and scrollbar drags
/// are left alone.
class SmoothScrollController extends ScrollController {
  SmoothScrollController({super.initialScrollOffset, super.keepScrollOffset, super.debugLabel});

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _SmoothScrollPosition(
        physics: physics,
        context: context,
        initialPixels: initialScrollOffset,
        keepScrollOffset: keepScrollOffset,
        oldPosition: oldPosition,
        debugLabel: debugLabel,
      );
}

class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// The most one wheel event moves: mice with a free-spinning wheel, or Windows' wheel acceleration, send
  /// events many notches big that would otherwise leap a whole page.
  static const _maxStep = 160.0;

  /// How far the glide may run ahead of where the list is: a fast spin keeps scrolling briskly, but ticks can't
  /// pile up into a jump past a whole album.
  double get _maxLead => (viewportDimension * 0.6).clamp(240.0, 720.0);

  @override
  void pointerScroll(double delta) {
    if (delta == 0.0) return super.pointerScroll(delta);
    final step = delta.clamp(-_maxStep, _maxStep);
    final glide = activity is WheelGlide ? activity! as WheelGlide : null;
    // Turning the wheel the other way starts from where the list is, not from where it was headed.
    final from = glide != null && (glide.target - pixels) * step > 0 ? glide.target : pixels;
    final target = (from + step).clamp(pixels - _maxLead, pixels + _maxLead).clamp(minScrollExtent, maxScrollExtent);
    if (target == pixels && glide == null) return;
    if (glide != null) {
      glide.target = target;
      return;
    }
    updateUserScrollDirection(step > 0 ? ScrollDirection.reverse : ScrollDirection.forward);
    beginActivity(WheelGlide(this, vsync: context.vsync, target: target));
  }
}

/// The list easing towards [target] each frame: [ease] of the way per 1/60 s, whatever the refresh rate.
@visibleForTesting
class WheelGlide extends ScrollActivity {
  WheelGlide(super.delegate, {required TickerProvider vsync, required this.target}) {
    _ticker = vsync.createTicker(_tick)..start();
  }

  /// Where the list is headed; a wheel tick mid-glide moves it.
  double target;

  /// Lenis' feel: a tenth or so of the way each frame.
  static const ease = 0.14;

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _velocity = 0;

  /// How far a frame [elapsed] long moves from [from] to [to].
  static double step(double from, double to, Duration elapsed) {
    final frames = elapsed.inMicroseconds / Duration.microsecondsPerSecond * 60;
    return (to - from) * (1 - math.pow(1 - ease, frames));
  }

  ScrollPosition get _position => delegate as ScrollPosition;

  void _tick(Duration now) {
    final elapsed = now - _last;
    _last = now;
    final pixels = _position.pixels;
    final remaining = target - pixels;
    if (remaining.abs() < 0.5) {
      delegate.setPixels(target);
      delegate.goIdle();
      return;
    }
    final move = step(pixels, target, elapsed == Duration.zero ? const Duration(microseconds: 16667) : elapsed);
    _velocity = elapsed == Duration.zero ? 0 : move / (elapsed.inMicroseconds / Duration.microsecondsPerSecond);
    // Stopped by the list's end: no point easing into it.
    if (delegate.setPixels(pixels + move) != 0) delegate.goIdle();
  }

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => _velocity;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// Owns a [SmoothScrollController] for stateless widgets that build a scroll view.
class SmoothScroll extends StatefulWidget {
  const SmoothScroll({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  State<SmoothScroll> createState() => _SmoothScrollState();
}

class _SmoothScrollState extends State<SmoothScroll> {
  final _controller = SmoothScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// The gliding wheel for a list that needs no controller of its own (dialogs, menus, panels). Computers only: on a
/// phone [builder] gets null and the list keeps the page's own controller.
class SmoothWheel extends StatelessWidget {
  const SmoothWheel({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController? controller) builder;

  @override
  Widget build(BuildContext context) =>
      Host.isAndroid || Host.isIOS ? builder(context, null) : SmoothScroll(builder: builder);
}

/// A row that scrolls sideways ([controller]'s) also follows a plain up/down mouse wheel, gliding like the lists.
/// Once the row can go no further that way, the wheel scrolls the page around it again.
class SidewaysWheel extends StatelessWidget {
  const SidewaysWheel({super.key, required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (e) {
      if (e is! PointerScrollEvent || e.scrollDelta.dx != 0 || e.scrollDelta.dy == 0 || !controller.hasClients) return;
      final p = controller.position;
      final dy = e.scrollDelta.dy;
      if (dy > 0 ? p.pixels >= p.maxScrollExtent : p.pixels <= p.minScrollExtent) return;
      GestureBinding.instance.pointerSignalResolver.register(e, (_) => p.pointerScroll(dy));
    },
    child: child,
  );
}

/// Fades (and lifts slightly) its child in the first time it is built: for
/// content that arrives after a load, so it doesn't just pop into place.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child, this.delay = Duration.zero, this.offset = 12});

  final Widget child;
  final Duration delay;

  /// Starting distance below the final position, in pixels.
  final double offset;

  @override
  Widget build(BuildContext context) {
    final total = const Duration(milliseconds: 320) + delay;
    final start = delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * offset), child: child),
      ),
      child: child,
    );
  }
}
