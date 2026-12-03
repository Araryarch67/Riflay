import 'dart:math' as math;
import 'dart:ui' as ui;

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
    this.tracking = -1.2,
    this.height = 1.02,
    this.scale = 1,
    this.start = false,
    this.kickerUpper = false,
    this.tiles = WrapTiles.glass,
    this.frame = WrapFrame.glow,
    this.art,
    this.motion = WrapMotion.rise,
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
  final bool italic;
  final bool upper = false;
  final double tracking, height;

  /// The headline's size against the app's display size.
  final double scale;

  /// Set left, like a page, rather than centred.
  final bool start;

  /// The headline runs from [ink] into [accent].
  final bool gradient = false;
  final List<Shadow> shadows = const [];
  final bool kickerUpper;
  final WrapTiles tiles;
  final WrapFrame frame;

  /// Laid over every cover on the card (greyscale, a two-ink print).
  final ColorFilter? art;
  final WrapMotion motion;

  /// The top song's cover, soft and dim behind the card.
  final bool coverWash = false;

  /// How dark the foot of the card gets, so the footer reads.
  final double footShade = 0;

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
      case WrapTheme.aurora:
        // Every word on a card in one pastel; the next card takes the next one.
        const bg = Color(0xFF141414);
        const tints = [Color(0xFFF2A69B), Color(0xFFB4AEFF), Color(0xFF9FEDEA), Color(0xFFD3F07E)];
        final tint = tints[index % tints.length];
        return WrapLook._(
          theme: theme,
          colors: [bg, tint],
          surfaces: const [bg],
          ink: tint,
          muted: tint,
          accent: tint,
          display: _figtree,
          body: _figtree,
          weight: FontWeight.w800,
          tracking: -1.5,
          scale: 1.25,
          tiles: WrapTiles.rule,
          frame: WrapFrame.plain,
          motion: WrapMotion.fade,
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

/// A card's words coming in, each time [active] turns true, in the look's [WrapMotion].
class WrapEntrance extends StatefulWidget {
  const WrapEntrance({super.key, required this.active, required this.builder});

  final bool active;

  /// Builds the card for the motion's progress (0 to 1); the background takes it too.
  final Widget Function(BuildContext context, double t) builder;

  /// Long enough for a card's parts to come in one after another, story style.
  static const duration = Duration(milliseconds: 2600);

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
    // Coming back to a card tells it again, like a story.
    if (widget.active && !old.active) _run.forward(from: 0);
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
  const WrapBackdrop(this.look, {this.seed = 0, this.t = 1, this.drift = 0});

  /// How far the card's time on screen has run (0 to 1), for a background that keeps moving.
  final double drift;

  final WrapLook look;
  final int seed;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, rect = Offset.zero & size, c = look.colors;
    final e = Curves.easeOutCubic.transform(t.clamp(0, 1));
    switch (look.theme) {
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
      case WrapTheme.mono:
        canvas.drawRect(rect, Paint()..color = c[0]);
        final hair = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = c[1].withValues(alpha: 0.16 * e);
        canvas.drawRect(rect.deflate(14), hair);
        canvas.drawCircle(Offset(w - 30, h * 0.12), 4, Paint()..color = c[1].withValues(alpha: e));
      case WrapTheme.aurora:
        canvas.drawRect(rect, Paint()..color = c[0]);
        _aurora(canvas, size, seed, e, drift);
    }
    // One grain over every look, so all of them share the same film.
    _filmGrain(canvas, size, seed);
  }

  /// Blurred bands of light coming in from the top and bottom edges, the middle left dark for the words. [seed]
  /// picks ripples, ribbons or rings; [drift] (0 to 1 over a card) moves them slowly while it is shown.
  static void _aurora(Canvas canvas, Size size, int seed, double e, double drift) {
    final w = size.width, h = size.height;
    const rainbow = [Color(0xFFFF5A4E), Color(0xFF39D96B), Color(0xFF4D7CFF), Color(0xFF9BF2FF)];
    const violet = [Color(0xFF6A4DFF), Color(0xFF9DE05A), Color(0xFF6FB7FF), Color(0xFFB9A8FF)];
    final colors = seed.isEven ? violet : rainbow;
    final band = w * 0.06;
    Paint stroke(Color c, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = c.withValues(alpha: 0.85 * e)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.035);
    final out = (1 - e) * h * 0.18; // pushed off the edge, then in
    switch (seed % 3) {
      case 0:
        // Flat glowing ripples stacked in from the top and bottom edges, smaller towards the middle.
        for (final (edge, dir) in [(-out, 1.0), (h + out, -1.0)]) {
          for (var k = 0; k < 6; k++) {
            final y = edge + dir * (k * band * 1.25 + drift * band * 0.8);
            final width = w * (1.15 - k * 0.15);
            canvas.drawOval(
              Rect.fromCenter(center: Offset(w / 2, y), width: width, height: band * (1.4 - k * 0.12)),
              Paint()
                ..color = colors[k % colors.length].withValues(alpha: 0.8 * e)
                ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.03),
            );
          }
        }
      case 1:
        // Ribbons sweeping across a top and a bottom corner.
        for (final (y0, y1, flip) in [(h * 0.05 - out, h * 0.32 - out, false), (h * 0.95 + out, h * 0.7 + out, true)]) {
          for (var k = 0; k < colors.length; k++) {
            final o = (k - 1.5) * band * 0.8 * (flip ? -1 : 1);
            final x = drift * w * 0.08 * (flip ? -1 : 1);
            canvas.drawPath(
              Path()
                ..moveTo(-w * 0.2 + x, y0 + o)
                ..cubicTo(w * 0.3 + x, y1 + o + h * 0.1, w * 0.7 + x, y0 + o - h * 0.05, w * 1.2 + x, y1 + o),
              stroke(colors[k], band * 0.9),
            );
          }
        }
      default:
        // Soft rings in two opposite corners.
        for (final (cx, cy) in [(w * 0.12, h * 0.06 - out), (w * 0.9, h * 0.94 + out)]) {
          for (var k = 0; k < colors.length; k++) {
            final r = w * (0.12 + 0.07 * k) + drift * band;
            canvas.drawOval(
              Rect.fromCenter(center: Offset(cx, cy), width: r * 2.6, height: r * 1.6),
              stroke(colors[k], band * 0.8),
            );
          }
        }
    }
  }

  /// Film grain over the whole card, the same for a card each time it is drawn.
  static void _filmGrain(Canvas canvas, Size size, int seed) {
    final rnd = math.Random(seed * 7919 + 13);
    final n = (size.width * size.height / 60).round();
    final light = <Offset>[], dark = <Offset>[];
    for (var k = 0; k < n; k++) {
      (k.isEven ? light : dark).add(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height));
    }
    canvas.drawPoints(
      ui.PointMode.points,
      light,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.06)
        ..strokeWidth = 1,
    );
    canvas.drawPoints(
      ui.PointMode.points,
      dark,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(WrapBackdrop old) => old.look != look || old.seed != seed || old.t != t || old.drift != drift;
}
