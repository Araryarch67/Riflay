import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../services/layout_prefs.dart';

/// A card with real depth: [child] as the face, seen through [transform], with [thickness] of edge behind it as
/// stacked slices, so its side shows as it turns. [shadow] is cast by the farthest slice and turns with the card.
class Slab3D extends StatelessWidget {
  const Slab3D({
    super.key,
    required this.transform,
    required this.edge,
    required this.child,
    this.thickness = 4,
    this.radius = 30,
    this.rim = false,
    this.shadow,
  });

  final Matrix4 transform;
  final Color edge;
  final Widget child;

  /// How deep the card is, in the face's own units.
  final double thickness;
  final double radius;

  /// The edge drawn as an outline only (see-through cards: filled slices pile up into a grey sheet behind them).
  final bool rim;
  final BoxShadow? shadow;

  static const _slices = 10;

  @override
  Widget build(BuildContext context) {
    final face = Transform(alignment: Alignment.center, transform: transform, child: child);
    if (thickness <= 0) return face;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The farthest first; the face over them.
        for (var i = _slices; i >= 1; i--)
          Positioned.fill(
            child: IgnorePointer(
              child: Transform(
                alignment: Alignment.center,
                transform: transform * Matrix4.translationValues(0, 0, thickness * i / _slices),
                child: DecoratedBox(
                  decoration: rim
                      ? BoxDecoration(
                          border: Border.all(color: edge, width: 1.5),
                          borderRadius: BorderRadius.circular(radius),
                        )
                      : BoxDecoration(
                          // Darker towards the back.
                          color: Color.lerp(edge, Colors.black, i / _slices * 0.35),
                          borderRadius: BorderRadius.circular(radius),
                          boxShadow: i == _slices && shadow != null ? [shadow!] : null,
                        ),
                ),
              ),
            ),
          ),
        face,
      ],
    );
  }
}

/// Light on a glossy card: a soft glow where the light falls ([light], -1–1 across and down) and, while [band] is
/// given, a bright diagonal streak through that point across (-2.2 before the left edge, 2.2 past the right).
class CardGlare extends StatelessWidget {
  const CardGlare({super.key, required this.radius, this.light = const Offset(-0.6, -0.8), this.band});

  final double radius;
  final Offset light;
  final double? band;

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final b = band;
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(light.dx, light.dy),
                  radius: 0.95,
                  colors: [white.withValues(alpha: 0.24), white.withValues(alpha: 0)],
                ),
              ),
            ),
            if (b != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  backgroundBlendMode: BlendMode.plus,
                  gradient: LinearGradient(
                    begin: Alignment(b - 1, -1),
                    end: Alignment(b + 1, 1),
                    colors: [
                      white.withValues(alpha: 0),
                      white.withValues(alpha: 0.10),
                      white.withValues(alpha: 0.42),
                      white.withValues(alpha: 0.10),
                      white.withValues(alpha: 0),
                    ],
                    stops: const [0.38, 0.46, 0.5, 0.54, 0.62],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [child] as a thick 3D card that leans towards the pointer: the mouse over it on a computer, a finger on it on a
/// phone. It springs back when let go, and a streak of light runs across it each time it is reached. At rest, and
/// always with reduced motion, it holds the [rest] lean (pitch, yaw in radians) with a still glow and no streak.
class TiltCard extends StatefulWidget {
  const TiltCard({
    super.key,
    required this.child,
    required this.edge,
    this.radius = 24,
    this.thickness = 8,
    this.rest = const Offset(0.05, -0.08),
    this.interactive = true,
    this.shadowOpacity = 0.5,
    this.base,
  });

  final Widget child;
  final Color edge;
  final double radius;
  final double thickness;
  final Offset rest;

  /// Leans and shines; off for cards in the background.
  final bool interactive;
  final double shadowOpacity;

  /// Where the card already stands (with its perspective), applied before the lean: one matrix per slice rather than
  /// a 3D transform around this one, which a renderer may flatten (see [Slab3D]).
  final Matrix4? base;

  /// The furthest it leans from [rest], radians.
  static const maxLean = 0.32;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> with TickerProviderStateMixin {
  /// Where the pointer is over the card, -1–1 across and down; zero when away.
  final _pointer = ValueNotifier(Offset.zero);
  late final _spring = AnimationController.unbounded(vsync: this)..addListener(_springStep);
  late final _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  Offset _from = Offset.zero;

  bool get _moves => LayoutPrefs.moves && !MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    if (widget.interactive) WidgetsBinding.instance.addPostFrameCallback((_) => _shine());
  }

  @override
  void didUpdateWidget(TiltCard old) {
    super.didUpdateWidget(old);
    if (widget.interactive && !old.interactive) _shine();
    if (!widget.interactive && old.interactive) _release();
  }

  @override
  void dispose() {
    _spring.dispose();
    _sweep.dispose();
    _pointer.dispose();
    super.dispose();
  }

  void _springStep() => _pointer.value = _from * _spring.value;

  void _shine() {
    if (!mounted || !_moves || _sweep.isAnimating) return;
    _sweep.forward(from: 0);
  }

  void _lean(Offset local) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) return;
    _spring.stop();
    _pointer.value = Offset(
      (local.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
      (local.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0),
    );
  }

  void _release() {
    if (_pointer.value == Offset.zero) return;
    _from = _pointer.value;
    _spring.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 170, damping: 11), 1, 0, 0));
  }

  @override
  Widget build(BuildContext context) {
    final moves = _moves;
    final live = moves && widget.interactive;
    Widget card = AnimatedBuilder(
      animation: Listenable.merge([_pointer, _sweep]),
      child: widget.child,
      builder: (context, child) {
        final p = live ? _pointer.value : Offset.zero;
        // Leaning towards the pointer: the side under it goes down, away from the eye.
        final pitch = widget.rest.dx + p.dy * TiltCard.maxLean;
        final yaw = widget.rest.dy - p.dx * TiltCard.maxLean;
        final running = live && _sweep.isAnimating;
        return Slab3D(
          transform: (widget.base?.clone() ?? (Matrix4.identity()..setEntry(3, 2, 0.0015)))
            ..rotateX(pitch)
            ..rotateY(yaw),
          edge: widget.edge,
          thickness: widget.thickness,
          radius: widget.radius,
          // Cast away from the side nearest the eye, longer the more it leans.
          shadow: BoxShadow(
            color: Colors.black.withValues(alpha: widget.shadowOpacity),
            blurRadius: 26 + 30 * (pitch.abs() + yaw.abs()),
            offset: Offset(yaw * 70, 16 + pitch * 50),
          ),
          child: Stack(
            children: [
              child!,
              Positioned.fill(
                child: CardGlare(
                  radius: widget.radius,
                  light: p == Offset.zero ? const Offset(-0.6, -0.8) : p,
                  band: running ? -2.2 + 4.4 * Curves.easeInOut.transform(_sweep.value) + p.dx * 0.4 : null,
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!live) return card;
    card = MouseRegion(
      onEnter: (_) => _shine(),
      onHover: (e) => _lean(e.localPosition),
      onExit: (_) => _release(),
      child: card,
    );
    // A finger leans it while down; a mouse keeps leaning while over it (MouseRegion above).
    return Listener(
      onPointerDown: (e) {
        if (e.kind == PointerDeviceKind.mouse) return;
        _shine();
        _lean(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.kind != PointerDeviceKind.mouse) _lean(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.kind != PointerDeviceKind.mouse) _release();
      },
      onPointerCancel: (_) => _release(),
      child: card,
    );
  }
}
