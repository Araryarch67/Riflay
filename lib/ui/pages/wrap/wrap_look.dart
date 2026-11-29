import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/color_tools.dart';
import '../../../services/cover_palette.dart';
import '../../../services/wrap_theme.dart';

/// How a card's words come in when it is first shown.
enum WrapMotion { rise, slide, flicker, pop, fade }

/// How the rows of a top-five list sit on the card.
enum WrapTiles { glass, outline, solid, rule }

/// How a cover is set on the card.
enum WrapFrame { glow, flat, polaroid, soft, plain }

const _serif = ['Georgia', 'Times New Roman', 'Noto Serif', 'serif'];
const _mono = ['Consolas', 'Menlo', 'Courier New', 'monospace', 'Courier'];
const _grotesk = ['Space Grotesk'];
const _figtree = ['Figtree'];

/// One [WrapTheme] worked out for a card: its colours (text checked to read on every colour it can sit on), type,
/// list and cover styles, and motion. Shared by every card of a Wrap and anything else drawn the same way.
@immutable
class WrapLook {
  WrapLook._({
    required this.theme,
    required this.colors,
    required List<Color> surfaces,
    required Color ink,
    required Color muted,
    required Color accent,
    this.tileFill,
    this.display,
    this.body,
    this.weight = FontWeight.w900,
    this.italic = false,
    this.upper = false,
    this.tracking = -1.2,
    this.height = 1.02,
    this.scale = 1,
    this.start = false,
    this.gradient = false,
    this.shadows = const [],
    this.kickerUpper = false,
    this.tiles = WrapTiles.glass,
    this.frame = WrapFrame.glow,
    this.art,
    this.motion = WrapMotion.rise,
    this.coverWash = false,
    this.footShade = 0,
  }) : surfaces = [...surfaces, if (tileFill != null) Color.alphaBlend(tileFill, surfaces.first)],
       ink = _readable(ink, [...surfaces, if (tileFill != null) Color.alphaBlend(tileFill, surfaces.first)]),
       muted = _readable(muted, [...surfaces, if (tileFill != null) Color.alphaBlend(tileFill, surfaces.first)]),
       accent = _readable(accent, [...surfaces, if (tileFill != null) Color.alphaBlend(tileFill, surfaces.first)]);

  final WrapTheme theme;

  /// The background's own colours, in the order its painter uses them.
  final List<Color> colors;

  /// Every colour text can land on: [ink], [muted] and [accent] read at 4.5:1 or better on each.
  final List<Color> surfaces;

  /// Headlines and titles; detail lines; the kicker, ranks and highlights.
  final Color ink, muted, accent;

  /// A list row's fill, for [WrapTiles.solid] and [WrapTiles.outline].
  final Color? tileFill;

  /// Font families (first, then fallbacks) for the headline and for everything else; null is the app's own.
  final List<String>? display, body;
  final FontWeight weight;
  final bool italic, upper;
  final double tracking, height;

  /// The headline's size against the app's display size.
  final double scale;

  /// Set left, like a page, rather than centred.
  final bool start;

  /// The headline runs from [ink] into [accent].
  final bool gradient;
  final List<Shadow> shadows;
  final bool kickerUpper;
  final WrapTiles tiles;
  final WrapFrame frame;

  /// Laid over every cover on the card (greyscale, a two-ink print).
  final ColorFilter? art;
  final WrapMotion motion;

  /// The top song's cover, soft and dim behind the card.
  final bool coverWash;

  /// How dark the foot of the card gets, so the footer reads.
  final double footShade;

  /// The headline style over [base] (the app's display style).
  TextStyle headline(TextStyle base) => _font(base, display).copyWith(
    color: ink,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    letterSpacing: tracking,
    height: height,
    fontSize: (base.fontSize ?? 36) * scale,
    shadows: shadows,
  );

  /// Any other text over [base].
  TextStyle text(TextStyle base) => _font(base, body);

  static TextStyle _font(TextStyle base, List<String>? family) =>
      family == null ? base : base.copyWith(fontFamily: family.first, fontFamilyFallback: family.sublist(1));

  /// [theme] for card [index] of a Wrap whose top song has [accent] (its average colour) and [cover] (the colours
  /// it is known by, when worked out).
  factory WrapLook.of(WrapTheme theme, {required Color accent, CoverColors? cover, int index = 0}) {
    switch (theme) {
      case WrapTheme.cover:
        // A pale or bright cover (white, yellow) still gets a deep card, so white words read on its glows.
        final hsl = HSLColor.fromColor(shadeFor(accent, index));
        final own = _deep(hsl.withLightness(hsl.lightness.clamp(0.25, 0.5)), 0.2);
        final base = Color.lerp(own, const Color(0xFF0B0B10), 0.55)!;
        return WrapLook._(
          theme: theme,
          colors: [base, own],
          surfaces: [base, Color.lerp(base, own, 0.3)!, Color.lerp(base, Colors.black, 0.35)!],
          ink: Colors.white,
          muted: Color.lerp(Colors.white, base, 0.22)!,
          accent: Color.lerp(own, Colors.white, 0.45)!,
          gradient: true,
          coverWash: true,
          footShade: 0.35,
        );
      case WrapTheme.coverColors:
        final b = HSLColor.fromColor(cover?.base ?? accent);
        final a = HSLColor.fromColor(cover?.accent ?? shadeFor(accent, 7));
        final bg = b.withLightness(0.14).withSaturation(b.saturation.clamp(0.3, 0.7)).toColor();
        final blockA = _deep(a.withLightness(0.3).withSaturation(a.saturation.clamp(0.55, 0.9)), 0.12);
        final blockB = _deep(b.withLightness(0.24).withSaturation(b.saturation.clamp(0.35, 0.8)), 0.08);
        return WrapLook._(
          theme: theme,
          colors: [bg, blockA, blockB, a.withLightness(0.7).toColor()],
          surfaces: [bg, blockA, blockB],
          tileFill: bg.withValues(alpha: 0.72),
          ink: Colors.white,
          muted: Color.lerp(Colors.white, bg, 0.18)!,
          accent: a.withLightness(0.78).withSaturation(a.saturation.clamp(0.5, 1)).toColor(),
          display: _grotesk,
          body: _grotesk,
          weight: FontWeight.w700,
          tracking: -1.4,
          tiles: WrapTiles.solid,
          frame: WrapFrame.flat,
          motion: WrapMotion.slide,
        );
      case WrapTheme.neon:
        const bg1 = Color(0xFF07030F), bg2 = Color(0xFF170A2E), pink = Color(0xFFFF2BD6), cyan = Color(0xFF00E5FF);
        return WrapLook._(
          theme: theme,
          colors: const [bg1, bg2, pink, cyan],
          surfaces: [bg1, bg2, Color.lerp(bg2, pink, 0.16)!],
          ink: Colors.white,
          muted: const Color(0xFFD9C9FF),
          accent: cyan,
          display: _grotesk,
          body: _grotesk,
          weight: FontWeight.w700,
          upper: true,
          tracking: 1,
          height: 1.05,
          shadows: [
            Shadow(color: pink.withValues(alpha: 0.95), blurRadius: 18),
            Shadow(color: pink.withValues(alpha: 0.7), blurRadius: 4),
          ],
          kickerUpper: true,
          tileFill: bg1.withValues(alpha: 0.88),
          tiles: WrapTiles.outline,
          motion: WrapMotion.flicker,
        );
      case WrapTheme.vaporwave:
        const top = Color(0xFF1A0B3B), mid = Color(0xFF4B1670), low = Color(0xFF7E2482);
        const sunTop = Color(0xFFFF9A5B), sunLow = Color(0xFFD62A84), grid = Color(0xFFFF6AD5);
        return WrapLook._(
          theme: theme,
          colors: const [top, mid, low, sunTop, sunLow, grid],
          surfaces: [top, mid, low, Color.lerp(mid, sunTop, 0.5)!, Color.lerp(mid, sunLow, 0.5)!],
          tileFill: top.withValues(alpha: 0.6),
          ink: const Color(0xFFFFF5FB),
          muted: const Color(0xFFF7D2EE),
          accent: const Color(0xFF7DF9FF),
          display: _figtree,
          italic: true,
          tracking: -0.8,
          gradient: true,
          tiles: WrapTiles.solid,
          motion: WrapMotion.rise,
        );
      case WrapTheme.editorial:
        const paper = Color(0xFFF2EDE3);
        return WrapLook._(
          theme: theme,
          colors: const [paper, Color(0xFF111111), Color(0xFFB3122A)],
          surfaces: [paper, Color.lerp(paper, const Color(0xFF111111), 0.07)!],
          ink: const Color(0xFF111111),
          muted: const Color(0xFF4A443D),
          accent: const Color(0xFFB3122A),
          display: _serif,
          body: _serif,
          weight: FontWeight.w700,
          tracking: -1.4,
          height: 1,
          scale: 1.2,
          start: true,
          kickerUpper: true,
          tiles: WrapTiles.rule,
          frame: WrapFrame.plain,
          motion: WrapMotion.slide,
        );
      case WrapTheme.cassette:
        const cream = Color(0xFFF3E6C8), ink = Color(0xFF2A1A0F);
        return WrapLook._(
          theme: theme,
          colors: const [cream, ink, Color(0xFFF2B134), Color(0xFFE2711D), Color(0xFFC1440E), Color(0xFF7A3B1D)],
          surfaces: [cream, Color.lerp(cream, ink, 0.08)!],
          ink: ink,
          muted: const Color(0xFF5A4130),
          accent: const Color(0xFF9E330B),
          display: _figtree,
          body: _mono,
          tracking: -0.6,
          kickerUpper: true,
          tiles: WrapTiles.outline,
          frame: WrapFrame.polaroid,
          motion: WrapMotion.slide,
        );
      case WrapTheme.vinyl:
        const bg1 = Color(0xFF120E0C), bg2 = Color(0xFF1E1713), disc = Color(0xFF070606), gold = Color(0xFFC9974B);
        return WrapLook._(
          theme: theme,
          colors: const [bg1, bg2, disc, gold],
          surfaces: [bg1, bg2, disc, Color.lerp(disc, Colors.white, 0.08)!],
          ink: const Color(0xFFF6ECDD),
          muted: const Color(0xFFC2B29C),
          accent: const Color(0xFFE0B26A),
          display: _serif,
          weight: FontWeight.w700,
          italic: true,
          tracking: -0.8,
          scale: 1.1,
          tiles: WrapTiles.rule,
          frame: WrapFrame.soft,
          motion: WrapMotion.fade,
        );
      case WrapTheme.poster:
        const cream = Color(0xFFFFF4DC), teal = Color(0xFF00A99D);
        return WrapLook._(
          theme: theme,
          colors: const [cream, Color(0xFFE4007C), teal, Color(0xFFFFC20E), Color(0xFF4A90E2), Color(0xFF121212)],
          surfaces: const [cream],
          tileFill: Colors.white,
          ink: const Color(0xFF121212),
          muted: const Color(0xFF3B3B3B),
          accent: const Color(0xFFC2006A),
          display: _grotesk,
          body: _grotesk,
          weight: FontWeight.w700,
          upper: true,
          tracking: -0.5,
          height: 0.98,
          scale: 1.1,
          shadows: const [Shadow(color: teal, offset: Offset(3, 3))],
          kickerUpper: true,
          tiles: WrapTiles.solid,
          frame: WrapFrame.flat,
          motion: WrapMotion.pop,
        );
      case WrapTheme.mono:
        const black = Color(0xFF0B0B0B);
        return WrapLook._(
          theme: theme,
          colors: const [black, Colors.white],
          surfaces: const [black],
          ink: Colors.white,
          muted: const Color(0xFFA3A3A3),
          accent: const Color(0xFFE6E6E6),
          display: _figtree,
          body: _figtree,
          weight: FontWeight.w300,
          tracking: -1.5,
          height: 1.05,
          scale: 1.15,
          start: true,
          kickerUpper: true,
          tiles: WrapTiles.rule,
          frame: WrapFrame.plain,
          art: duotone(Colors.black, Colors.white),
          motion: WrapMotion.fade,
        );
      case WrapTheme.pastel:
        const bg = Color(0xFFFFF6EE);
        const blobs = [Color(0xFFFFC9B5), Color(0xFFDCCBFF), Color(0xFFC4F0DD), Color(0xFFFFEBA6)];
        return WrapLook._(
          theme: theme,
          colors: const [bg, ...blobs],
          surfaces: const [bg, ...blobs],
          tileFill: Colors.white.withValues(alpha: 0.65),
          ink: const Color(0xFF2D2142),
          muted: const Color(0xFF554A68),
          accent: const Color(0xFF6E35B8),
          display: _figtree,
          body: _figtree,
          weight: FontWeight.w800,
          tracking: -0.8,
          tiles: WrapTiles.solid,
          frame: WrapFrame.soft,
          motion: WrapMotion.pop,
        );
      case WrapTheme.galaxy:
        const core = Color(0xFF0A0F2C), edge = Color(0xFF020309);
        const violet = Color(0xFF6B2FD6), blue = Color(0xFF1E6BD6), rose = Color(0xFFD6338A);
        return WrapLook._(
          theme: theme,
          colors: const [core, edge, violet, blue, rose],
          surfaces: [core, edge, Color.lerp(core, violet, 0.4)!, Color.lerp(core, blue, 0.35)!],
          ink: Colors.white,
          muted: const Color(0xFFC9CEEA),
          accent: const Color(0xFFBBA8FF),
          display: _grotesk,
          body: _grotesk,
          weight: FontWeight.w700,
          tracking: -0.6,
          gradient: true,
          motion: WrapMotion.rise,
        );
      case WrapTheme.riso:
        const paper = Color(0xFFF3EEE2), pink = Color(0xFFFF48B0), blue = Color(0xFF0078BF);
        return WrapLook._(
          theme: theme,
          colors: const [paper, pink, blue],
          surfaces: [paper, Color.lerp(paper, pink, 0.3)!, Color.lerp(paper, blue, 0.25)!],
          ink: const Color(0xFF14307A),
          muted: const Color(0xFF3A4766),
          accent: const Color(0xFFC8106E),
          display: _grotesk,
          body: _mono,
          weight: FontWeight.w700,
          upper: true,
          tracking: -0.4,
          shadows: [Shadow(color: pink.withValues(alpha: 0.9), offset: const Offset(3, 2))],
          kickerUpper: true,
          tileFill: paper.withValues(alpha: 0.94),
          tiles: WrapTiles.outline,
          frame: WrapFrame.flat,
          art: duotone(const Color(0xFF14307A), paper),
          motion: WrapMotion.slide,
        );
      case WrapTheme.terminal:
        const bg = Color(0xFF030803), green = Color(0xFF33FF66);
        return WrapLook._(
          theme: theme,
          colors: const [bg, green],
          surfaces: [bg, Color.lerp(bg, green, 0.08)!],
          ink: const Color(0xFF8CFF9E),
          muted: const Color(0xFF4FD46A),
          accent: const Color(0xFFD2FF7A),
          display: _mono,
          body: _mono,
          weight: FontWeight.w700,
          tracking: -0.5,
          height: 1.1,
          start: true,
          shadows: [Shadow(color: green.withValues(alpha: 0.6), blurRadius: 10)],
          kickerUpper: true,
          tiles: WrapTiles.rule,
          frame: WrapFrame.plain,
          art: duotone(bg, green),
          motion: WrapMotion.flicker,
        );
    }
  }

  /// How far each card turns the cover's hue, in degrees: neighbours differ, and the story comes back to it.
  static const _turns = [0.0, 28, -24, 46, -40, 16, -12, 58, -52, 34, -30, 8];

  /// The cover's colour for card [i], turned around the colour wheel and a touch more saturated.
  static Color shadeFor(Color accent, int i) {
    final hsl = HSLColor.fromColor(accent);
    return hsl
        .withHue((hsl.hue + _turns[i % _turns.length] + 360) % 360)
        .withSaturation((hsl.saturation * 1.15).clamp(0.35, 0.9))
        .toColor();
  }

  /// [c] darkened until its luminance is at most [max]: a bright hue (yellow, green) needs to go further than a
  /// dark one (blue) before white reads on it.
  static Color _deep(HSLColor c, double max) {
    while (c.lightness > 0 && c.toColor().computeLuminance() > max) {
      c = c.withLightness((c.lightness - 0.02).clamp(0.0, 1.0));
    }
    return c.toColor();
  }

  /// A picture printed in two inks: [dark] where it is dark, [light] where it is light.
  static ColorFilter duotone(Color dark, Color light) {
    List<double> row(double d, double l) => [(l - d) * 0.2126, (l - d) * 0.7152, (l - d) * 0.0722, 0, d * 255];
    return ColorFilter.matrix([
      ...row(dark.r, light.r),
      ...row(dark.g, light.g),
      ...row(dark.b, light.b),
      0, 0, 0, 1, 0, //
    ]);
  }

  /// [fg] moved until it reads at [min]:1 on every one of [on].
  static Color _readable(Color fg, List<Color> on, [double min = 4.5]) {
    // One way for every surface (lighter on a dark card, darker on a light one), so a pass never undoes another.
    final lighter = contrastRatio(Colors.white, on.first) >= contrastRatio(Colors.black, on.first);
    var c = fg;
    for (var pass = 0; pass < 4; pass++) {
      final worst = on.reduce((a, b) => contrastRatio(c, a) <= contrastRatio(c, b) ? a : b);
      if (contrastRatio(c, worst) >= min) break;
      c = ensureContrast(c, worst, min, lighter);
    }
    return c;
  }

  /// The look of [theme] for the theme in force under [context], or null outside a Wrap card.
  static WrapLook? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WrapLookScope>()?.look;
}

/// Puts a [WrapLook] in force for a card.
class WrapLookScope extends InheritedWidget {
  const WrapLookScope({super.key, required this.look, required super.child});

  final WrapLook look;

  @override
  bool updateShouldNotify(WrapLookScope old) => old.look != look;
}

/// A card's words coming in: once, when [active] first turns true, in the look's [WrapMotion].
class WrapEntrance extends StatefulWidget {
  const WrapEntrance({super.key, required this.active, required this.builder});

  final bool active;

  /// Builds the card for the motion's progress (0 to 1); the background takes it too.
  final Widget Function(BuildContext context, double t) builder;

  static const duration = Duration(milliseconds: 750);

  @override
  State<WrapEntrance> createState() => _WrapEntranceState();
}

class _WrapEntranceState extends State<WrapEntrance> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: WrapEntrance.duration);

  @override
  void initState() {
    super.initState();
    if (widget.active) _run.forward();
  }

  @override
  void didUpdateWidget(WrapEntrance old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && _run.value == 0) _run.forward();
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _run, builder: (context, _) => widget.builder(context, _run.value));
}

/// [child] placed for [motion] at progress [t] (0 to 1).
Widget wrapMotion(WrapMotion motion, double t, Widget child) {
  if (t >= 1) return child;
  switch (motion) {
    case WrapMotion.rise:
      final e = Curves.easeOutCubic.transform(t);
      return Opacity(
        opacity: e,
        child: Transform.translate(offset: Offset(0, 28 * (1 - e)), child: child),
      );
    case WrapMotion.slide:
      final e = Curves.easeOutQuart.transform(t);
      return Opacity(
        opacity: e,
        child: Transform.translate(offset: Offset(-36 * (1 - e), 0), child: child),
      );
    case WrapMotion.flicker:
      // A tube catching: on, off, on, dim, on.
      const steps = [(0.12, 0.0), (0.2, 0.85), (0.3, 0.1), (0.42, 1.0), (0.5, 0.35), (0.58, 1.0)];
      final o = steps.firstWhere((s) => t < s.$1, orElse: () => (1, 1)).$2;
      return Opacity(opacity: o.toDouble(), child: child);
    case WrapMotion.pop:
      final e = Curves.easeOutBack.transform(t);
      return Opacity(
        opacity: t.clamp(0, 1) < 0.4 ? t / 0.4 : 1,
        child: Transform.scale(scale: 0.86 + 0.14 * e, child: child),
      );
    case WrapMotion.fade:
      return Opacity(opacity: Curves.easeInOut.transform(t), child: child);
  }
}

/// The original card background: a diagonal wash of [base] into [glow], soft glows placed by [seed] and thin
/// rings in a corner.
void paintCoverGlow(Canvas canvas, Size size, Color base, Color glow, int seed) {
  const spotSets = [
    [Offset(0.15, 0.1), Offset(0.95, 0.55), Offset(0.3, 0.95)],
    [Offset(0.9, 0.12), Offset(0.05, 0.6), Offset(0.7, 0.9)],
    [Offset(0.5, 0.0), Offset(0.0, 0.85), Offset(1.0, 0.75)],
    [Offset(0.05, 0.35), Offset(0.85, 0.05), Offset(0.6, 1.0)],
  ];
  final rect = Offset.zero & size;
  final hsl = HSLColor.fromColor(glow);
  final second = hsl.withHue((hsl.hue + 40) % 360).toColor();
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(base, glow, 0.35)!, base, Color.lerp(base, Colors.black, 0.35)!],
        stops: const [0, 0.55, 1],
      ).createShader(rect),
  );
  final spots = spotSets[seed % spotSets.length];
  final colors = [glow.withValues(alpha: 0.55), second.withValues(alpha: 0.4), Colors.white.withValues(alpha: 0.1)];
  const radii = [0.75, 0.6, 0.5];
  for (var k = 0; k < spots.length; k++) {
    _glow(canvas, Offset(spots[k].dx * size.width, spots[k].dy * size.height), size.width * radii[k], colors[k]);
  }
  final corner = Offset(
    spots[0].dx < 0.5 ? size.width : 0,
    spots[0].dy < 0.5 ? size.height * 0.82 : size.height * 0.18,
  );
  final ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..color = Colors.white.withValues(alpha: 0.07);
  for (var k = 1; k <= 4; k++) {
    canvas.drawCircle(corner, size.width * 0.14 * k, ring);
  }
}

void _glow(Canvas canvas, Offset center, double r, Color color) => canvas.drawCircle(
  center,
  r,
  Paint()
    ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
        .createShader(Rect.fromCircle(center: center, radius: r)),
);

/// A card's background in its [WrapLook]: [seed] moves things about from card to card, [t] is the entrance
/// (0 to 1) for the parts that move in. Drawn once per frame of the entrance, then not again.
class WrapBackdrop extends CustomPainter {
  const WrapBackdrop(this.look, {this.seed = 0, this.t = 1});

  final WrapLook look;
  final int seed;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, rect = Offset.zero & size, c = look.colors;
    final e = Curves.easeOutCubic.transform(t.clamp(0, 1));
    switch (look.theme) {
      case WrapTheme.cover:
        paintCoverGlow(canvas, size, c[0], c[1], seed);
      case WrapTheme.coverColors:
        canvas.drawRect(rect, Paint()..color = c[0]);
        final flip = seed.isOdd;
        // Colour blocks sliding in from the edges: a big disc, a slanted band, a ring.
        canvas.drawCircle(
          Offset(flip ? w * (0.05 - 0.3 * (1 - e)) : w * (0.95 + 0.3 * (1 - e)), h * 0.16),
          w * 0.5,
          Paint()..color = c[1],
        );
        final band = Path()
          ..moveTo(0, h * (0.78 + 0.25 * (1 - e)))
          ..lineTo(w, h * (0.66 + 0.25 * (1 - e)))
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(band, Paint()..color = c[2]);
        canvas.drawCircle(
          Offset(flip ? w * 0.86 : w * 0.14, h * 0.6),
          w * 0.12,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.035
            ..color = c[3].withValues(alpha: 0.35 * e),
        );
      case WrapTheme.neon:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c[0], c[1]],
            ).createShader(rect),
        );
        _floorGrid(canvas, size, horizon: 0.8, color: c[3].withValues(alpha: 0.35 * e), lines: 7);
        _glow(canvas, Offset(w * 0.5, h * 0.8), w * 0.7, c[2].withValues(alpha: 0.18 * e));
        final ring = Offset(seed.isOdd ? w * 0.16 : w * 0.84, h * 0.2);
        final glowLine = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9)
          ..color = c[2].withValues(alpha: 0.6 * e);
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = c[2].withValues(alpha: 0.9 * e);
        canvas.drawCircle(ring, w * 0.13, glowLine);
        canvas.drawCircle(ring, w * 0.13, line);
        final tri = Path()
          ..moveTo(seed.isOdd ? w * 0.86 : w * 0.1, h * 0.66)
          ..relativeLineTo(w * 0.1, -w * 0.17)
          ..relativeLineTo(w * 0.1, w * 0.17)
          ..close();
        canvas.drawPath(tri, glowLine..color = c[3].withValues(alpha: 0.5 * e));
        canvas.drawPath(tri, line..color = c[3].withValues(alpha: 0.85 * e));
      case WrapTheme.vaporwave:
        const horizon = 0.8;
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c[0], c[1], c[2]],
              stops: const [0, 0.55, horizon],
            ).createShader(rect),
        );
        final rnd = math.Random(seed * 31 + 5);
        for (var k = 0; k < 40; k++) {
          canvas.drawCircle(
            Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.5),
            rnd.nextDouble() * 1.1 + 0.3,
            Paint()..color = Colors.white.withValues(alpha: 0.5 * e * rnd.nextDouble()),
          );
        }
        // The sun rises to the horizon, cut by the bands of a sunset.
        final r = w * 0.3;
        final sun = Offset(w / 2, h * horizon - r * 0.2 + r * 0.7 * (1 - e));
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(0, 0, w, h * horizon));
        canvas.saveLayer(rect, Paint());
        canvas.drawCircle(
          sun,
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c[3].withValues(alpha: 0.5), c[4].withValues(alpha: 0.5)],
            ).createShader(Rect.fromCircle(center: sun, radius: r)),
        );
        for (var k = 0; k < 6; k++) {
          final y = sun.dy + r * (0.05 + k * 0.16);
          canvas.drawRect(Rect.fromLTRB(0, y, w, y + 2.0 + k * 1.6), Paint()..blendMode = BlendMode.clear);
        }
        canvas.restore();
        canvas.restore();
        canvas.drawRect(Rect.fromLTRB(0, h * horizon, w, h), Paint()..color = c[0]);
        _floorGrid(canvas, size, horizon: horizon, color: c[5].withValues(alpha: 0.5), lines: 8);
      case WrapTheme.editorial:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _grain(canvas, size, c[1], 0.035, 900);
        final numeral = TextPainter(
          text: TextSpan(
            text: (seed + 1).toString().padLeft(2, '0'),
            style: TextStyle(
              fontFamily: _serif.first,
              fontFamilyFallback: _serif.sublist(1),
              fontSize: w * 0.62,
              fontWeight: FontWeight.w700,
              height: 1,
              color: c[1].withValues(alpha: 0.06),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        numeral.paint(canvas, Offset(w - numeral.width + w * 0.04, h * 0.1));
        final rule = Paint()..color = c[1];
        canvas.drawRect(Rect.fromLTWH(w * 0.066, h * 0.082, w * 0.868 * e, 3), rule);
        canvas.drawRect(Rect.fromLTWH(w * 0.066, h * 0.082 + 6, w * 0.868 * e, 1), rule);
        canvas.drawRect(Rect.fromLTWH(w * 0.066, h * 0.935, w * 0.868 * e, 1), rule);
        canvas.drawRect(Rect.fromLTWH(w * 0.066, h * 0.105, 26 * e, 5), Paint()..color = c[2]);
      case WrapTheme.cassette:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _grain(canvas, size, c[1], 0.04, 700);
        // A tape shell, faint behind the words, its reels turning as the card comes in.
        final shell = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = c[1].withValues(alpha: 0.08);
        canvas.drawRRect(RRect.fromLTRBR(w * 0.06, h * 0.2, w * 0.94, h * 0.7, const Radius.circular(22)), shell);
        canvas.drawRRect(RRect.fromLTRBR(w * 0.22, h * 0.36, w * 0.78, h * 0.5, const Radius.circular(12)), shell);
        for (final x in [0.34, 0.66]) {
          final at = Offset(w * x, h * 0.43);
          canvas.drawCircle(at, w * 0.075, shell);
          for (var k = 0; k < 6; k++) {
            final a = k * math.pi / 3 + e * math.pi * 1.5 + seed;
            canvas.drawLine(at, at + Offset(math.cos(a), math.sin(a)) * w * 0.06, shell);
          }
        }
        // The label's stripes, running across before the footer.
        for (var k = 0; k < 4; k++) {
          final y = h * 0.872 + k * h * 0.011;
          canvas.drawRect(Rect.fromLTWH(0, y, w * e, h * 0.009), Paint()..color = c[2 + k]);
        }
      case WrapTheme.vinyl:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.6, -0.7),
              radius: 1.3,
              colors: [c[1], c[0]],
            ).createShader(rect),
        );
        final center = Offset(w * 0.96, h * 0.86);
        final r = w * 0.62;
        canvas.drawCircle(center, r, Paint()..color = c[2]);
        final groove = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.white.withValues(alpha: 0.045);
        for (var k = 0; k < 34; k++) {
          canvas.drawCircle(center, r * (0.36 + k * 0.0185), groove);
        }
        // The light on the grooves turns with the record.
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..shader = SweepGradient(
              transform: GradientRotation(seed * 0.7 + e * math.pi * 0.9),
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.06),
                Colors.white.withValues(alpha: 0),
              ],
              stops: const [0, 0.08, 0.18, 0.5, 0.58, 0.68],
            ).createShader(Rect.fromCircle(center: center, radius: r)),
        );
        canvas.drawCircle(center, r * 0.3, Paint()..color = c[3]);
        canvas.drawCircle(
          center,
          r * 0.22,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = c[2].withValues(alpha: 0.35),
        );
        canvas.drawCircle(center, r * 0.03, Paint()..color = c[0]);
      case WrapTheme.poster:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _grain(canvas, size, c[5], 0.03, 600);
        _memphis(canvas, size, seed, e);
      case WrapTheme.mono:
        canvas.drawRect(rect, Paint()..color = c[0]);
        final hair = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = c[1].withValues(alpha: 0.16 * e);
        canvas.drawRect(rect.deflate(14), hair);
        canvas.drawCircle(Offset(w - 30, h * 0.12), 4, Paint()..color = c[1].withValues(alpha: e));
      case WrapTheme.pastel:
        canvas.drawRect(rect, Paint()..color = c[0]);
        const spots = [Offset(0.1, 0.15), Offset(0.95, 0.35), Offset(0.15, 0.8), Offset(0.85, 0.95), Offset(0.6, 0.05)];
        for (var k = 0; k < 5; k++) {
          final at = spots[(k + seed) % spots.length];
          _glow(canvas, Offset(at.dx * w, at.dy * h), w * (0.55 + 0.12 * (k % 2)) * (0.82 + 0.18 * e), c[1 + k % 4]);
        }
      case WrapTheme.galaxy:
        canvas.drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(0, -0.2),
              radius: 1.1,
              colors: [c[0], c[1]],
            ).createShader(rect),
        );
        const spots = [Offset(0.2, 0.25), Offset(0.85, 0.55), Offset(0.35, 0.9)];
        for (var k = 0; k < 3; k++) {
          final at = spots[(k + seed) % 3];
          _glow(canvas, Offset(at.dx * w, at.dy * h), w * 0.6, c[2 + k].withValues(alpha: [0.4, 0.35, 0.22][k]));
        }
        final rnd = math.Random(seed * 13 + 1);
        for (var k = 0; k < 160; k++) {
          final at = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
          final lit = ((e * 1.6) - rnd.nextDouble() * 0.6).clamp(0.0, 1.0);
          canvas.drawCircle(
            at,
            rnd.nextDouble() * 1.2 + 0.3,
            Paint()..color = Colors.white.withValues(alpha: lit * (0.3 + rnd.nextDouble() * 0.6)),
          );
        }
        // A few bright four-point stars, kept to the sides so none lands on the words.
        for (var k = 0; k < 4; k++) {
          final side = rnd.nextDouble() * 0.08;
          final at = Offset(
            (k.isEven ? side + 0.03 : 0.97 - side) * w,
            (k < 2 ? 0.1 + rnd.nextDouble() * 0.06 : 0.84 + rnd.nextDouble() * 0.05) * h,
          );
          final s = w * (0.02 + rnd.nextDouble() * 0.02) * e;
          final star = Paint()..color = Colors.white.withValues(alpha: 0.8);
          canvas.drawPath(
            Path()
              ..moveTo(at.dx, at.dy - s * 2)
              ..quadraticBezierTo(at.dx, at.dy, at.dx + s * 2, at.dy)
              ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + s * 2)
              ..quadraticBezierTo(at.dx, at.dy, at.dx - s * 2, at.dy)
              ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - s * 2),
            star,
          );
        }
      case WrapTheme.riso:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _grain(canvas, size, Colors.black, 0.06, 2200);
        // Two inks, a little out of register: they settle in as the card comes in.
        final slip = Offset(4 + 14 * (1 - e), 3 + 8 * (1 - e));
        final a = seed.isOdd;
        // Dots off the sides, clear of the brand at the top and the footer at the foot.
        _halftone(canvas, size, Offset(a ? 0 : w, h * 0.36), w * 0.34, c[1]);
        _halftone(canvas, size, Offset(a ? w : 0, h * 0.72), w * 0.34, c[2]);
        final disc = Offset(w * 0.88, h * 0.2);
        canvas.drawCircle(
          disc,
          w * 0.1,
          Paint()
            ..color = c[2].withValues(alpha: 0.85)
            ..blendMode = BlendMode.multiply,
        );
        canvas.drawCircle(
          disc + slip,
          w * 0.1,
          Paint()
            ..color = c[1].withValues(alpha: 0.85)
            ..blendMode = BlendMode.multiply,
        );
      case WrapTheme.terminal:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _glow(canvas, Offset(w / 2, h * 0.45), w * 0.9, c[1].withValues(alpha: 0.07));
        final scan = Paint()..color = Colors.black.withValues(alpha: 0.35);
        for (var y = 0.0; y < h; y += 3) {
          canvas.drawRect(Rect.fromLTWH(0, y, w, 1), scan);
        }
        final bracket = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = c[1].withValues(alpha: 0.45 * e);
        const m = 12.0, l = 22.0;
        for (final (x, y, dx, dy) in [(m, m, 1, 1), (w - m, m, -1, 1), (m, h - m, 1, -1), (w - m, h - m, -1, -1)]) {
          canvas.drawPath(
            Path()
              ..moveTo(x, y + l * dy)
              ..lineTo(x, y)
              ..lineTo(x + l * dx, y),
            bracket,
          );
        }
        canvas.drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(
              radius: 0.95,
              colors: [Colors.transparent, Colors.black.withValues(alpha: 0.5)],
              stops: const [0.7, 1],
            ).createShader(rect),
        );
    }
  }

  /// A floor of lines running to the horizon.
  static void _floorGrid(
    Canvas canvas,
    Size size, {
    required double horizon,
    required Color color,
    required int lines,
  }) {
    final w = size.width, h = size.height, top = h * horizon;
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var k = -10; k <= 10; k++) {
      canvas.drawLine(Offset(w / 2 + k * w * 0.05, top), Offset(w / 2 + k * w * 0.42, h), p);
    }
    for (var j = 0; j <= lines; j++) {
      final y = top + (h - top) * math.pow(j / lines, 2);
      canvas.drawLine(Offset(0, y), Offset(w, y), p);
    }
  }

  /// Paper: tiny specks of [color].
  static void _grain(Canvas canvas, Size size, Color color, double alpha, int count) {
    final rnd = math.Random(7);
    final p = Paint()..color = color.withValues(alpha: alpha);
    for (var k = 0; k < count; k++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        rnd.nextDouble() * 0.9 + 0.2,
        p,
      );
    }
  }

  /// Dots of [color] round [center], biggest there and fading out to nothing at [reach].
  static void _halftone(Canvas canvas, Size size, Offset center, double reach, Color color) {
    const step = 8.0;
    final p = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..blendMode = BlendMode.multiply;
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = (y ~/ step).isOdd ? step / 2 : 0.0; x < size.width; x += step) {
        final d = (Offset(x, y) - center).distance / reach;
        if (d < 1) canvas.drawCircle(Offset(x, y), step * 0.45 * (1 - d), p);
      }
    }
  }

  /// 80s poster confetti round the edges: each shape pops in a moment after the one before.
  void _memphis(Canvas canvas, Size size, int seed, double e) {
    final w = size.width, h = size.height, c = look.colors;
    const slots = [
      Offset(0.08, 0.17),
      Offset(0.92, 0.15),
      Offset(0.06, 0.86),
      Offset(0.93, 0.84),
      Offset(0.0, 0.5),
      Offset(1.0, 0.45),
    ];
    for (var k = 0; k < slots.length; k++) {
      final at = Offset(slots[k].dx * w, slots[k].dy * h);
      final s = Curves.easeOutBack.transform(((t * 1.6) - k * 0.1).clamp(0.0, 1.0)) * w * 0.075;
      if (s <= 0) continue;
      final kind = (k + seed) % 6;
      final ink = Paint()..color = c[1 + kind % 4];
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = c[1 + (kind + 1) % 4];
      switch (kind) {
        case 0:
          canvas.drawCircle(at, s, ink);
          canvas.drawCircle(
            at + const Offset(4, 4),
            s,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = c[5],
          );
        case 1:
          canvas.drawPath(
            Path()
              ..moveTo(at.dx, at.dy - s)
              ..lineTo(at.dx + s, at.dy + s)
              ..lineTo(at.dx - s, at.dy + s)
              ..close(),
            ink,
          );
        case 2:
          final squiggle = Path()..moveTo(at.dx - s * 1.4, at.dy);
          for (var j = 0; j < 4; j++) {
            squiggle.relativeQuadraticBezierTo(s * 0.35, j.isEven ? -s * 0.7 : s * 0.7, s * 0.7, 0);
          }
          canvas.drawPath(squiggle, stroke);
        case 3:
          final dot = Paint()..color = c[5];
          for (var i = -2; i <= 2; i++) {
            for (var j = -2; j <= 2; j++) {
              canvas.drawCircle(at + Offset(i * s * 0.4, j * s * 0.4), 1.8, dot);
            }
          }
        case 4:
          final zig = Path()..moveTo(at.dx - s * 1.2, at.dy + s * 0.3);
          for (var j = 0; j < 5; j++) {
            zig.relativeLineTo(s * 0.48, j.isEven ? -s * 0.6 : s * 0.6);
          }
          canvas.drawPath(zig, stroke);
        default:
          canvas.drawRect(Rect.fromCenter(center: at, width: s * 1.5, height: s * 1.5), ink);
          canvas.drawRect(
            Rect.fromCenter(center: at + const Offset(5, 5), width: s * 1.5, height: s * 1.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = c[5],
          );
      }
    }
  }

  @override
  bool shouldRepaint(WrapBackdrop old) => old.look != look || old.seed != seed || old.t != t;
}
