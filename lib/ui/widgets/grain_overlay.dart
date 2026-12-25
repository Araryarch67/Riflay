import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:window_manager/window_manager.dart';

import '../theme.dart';
import 'startup_splash.dart';
import 'title_bar.dart' show hasNativeWindow;

import '../../services/appearance.dart';
import '../../services/layout_prefs.dart';
import '../../services/video_mode.dart';

/// A tile of white and black specks, repeated over the window from its top left corner in pixels of its own size; how
/// strong; and the white ones' colour.
typedef GrainLook = ({ui.Image tile, double strength, Color tint});

/// Smaller surfaces / compact windows automatically get softer, lower-intensity grain.
double _strengthOn(Size size, double opacity) =>
    (opacity * (size.shortestSide / 640.0).clamp(0.45, 1.0)).clamp(0.005, 0.08);

/// Subtle, cinema-grade film grain texture painted over solid & gradient surfaces.
///
/// Generates a single 128×128 tileable monochrome noise [ui.Image] once per app run
/// (~64 KB) and tiles it via GPU [ImageShader] inside a [RepaintBoundary] — zero CPU
/// cost during scrolling or playback. Disabled automatically in Lightweight mode.
class GrainOverlay extends StatefulWidget {
  const GrainOverlay({super.key, this.opacity});

  /// The grain over the window now, for a view that fills the window and draws it itself ([GrainFree] around it): laid
  /// over such a view afterwards it costs the graphics card a second pass over the whole window. Null without grain.
  static final ValueNotifier<GrainLook?> look = ValueNotifier(null);

  static GrainLook? _next;

  static void _tell(GrainLook? now) {
    if (now == _next) return;
    _next = now;
    // Known while the window is built: whoever listens is told right after.
    SchedulerBinding.instance.addPostFrameCallback((_) => look.value = _next);
  }

  /// Optional strength override (defaults to a subtle 0.048 on dark, 0.032 on light).
  final double? opacity;

  @override
  State<GrainOverlay> createState() => _GrainOverlayState();
}

class _GrainOverlayState extends State<GrainOverlay> with WindowListener {
  static ui.Image? _tile;
  static Future<ui.Image>? _building;

  static Future<ui.Image> _ensureTile() {
    if (_tile != null) return Future.value(_tile!);
    return _building ??= _generateTile().then((img) {
      _tile = img;
      return img;
    });
  }

  static Future<ui.Image> _generateTile() {
    const side = 128;
    final pixels = Uint8List(side * side * 4);
    // Deterministic fast xorshift32 PRNG for organic, non-banding fine film grain.
    var seed = 0x5A17C3E9;
    for (var i = 0; i < side * side; i++) {
      seed ^= (seed << 13) & 0xFFFFFFFF;
      seed ^= (seed >> 17) & 0xFFFFFFFF;
      seed ^= (seed << 5) & 0xFFFFFFFF;
      final v = seed & 0xFF;
      // Softly emphasize mid-to-high monochrome luminance speckles with natural alpha variance.
      final bright = v > 128 ? 255 : 0;
      final alpha = ((v - 128).abs() * 2).clamp(0, 255);
      final o = i * 4;
      pixels[o] = bright;
      pixels[o + 1] = bright;
      pixels[o + 2] = bright;
      pixels[o + 3] = alpha;
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, side, side, ui.PixelFormat.rgba8888, completer.complete);
    return completer.future;
  }

  /// A maximized window gets softer grain: spread over the whole screen it read as noise.
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (hasNativeWindow) {
      windowManager.addListener(this);
      _syncMaximized();
    }
    if (_tile == null) {
      _ensureTile().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    if (hasNativeWindow) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncMaximized() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (mounted && maximized != _maximized) setState(() => _maximized = maximized);
    } catch (_) {
      // No window plugin (e.g. widget tests).
    }
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  void onWindowResized() => _syncMaximized();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Appearance.instance,
        LayoutPrefs.instance,
        VideoMode.instance,
        StartupSplash.covering,
      ]),
      builder: (context, _) {
        if (!Appearance.instance.grain ||
            StartupSplash.covering.value ||
            LayoutPrefs.lightweight ||
            VideoMode.instance.showingPageBackground) {
          GrainOverlay._tell(null);
          return const SizedBox.shrink();
        }
        final tile = _tile;
        if (tile == null) return const SizedBox.shrink();
        final isLight = Theme.of(context).brightness == Brightness.light;
        final strength = (widget.opacity ?? (isLight ? 0.018 : 0.026)) * (_maximized ? 0.5 : 1);
        // A hint of the song's colour in the specks, so the film belongs to the page under it.
        final tint = Color.lerp(Colors.white, AppColors.accent, 0.35)!;
        GrainOverlay._tell((tile: tile, strength: _strengthOn(MediaQuery.sizeOf(context), strength), tint: tint));
        return IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GrainPainter(tile: tile, opacity: strength, tint: tint, holes: _GrainHoles.instance),
              size: Size.infinite,
            ),
          ),
        );
      },
    );
  }
}

/// [area] without [holes], as rectangles that don't overlap: bands between the holes' tops and bottoms, each split
/// at the holes in it. Bands with the same split are one.
@visibleForTesting
List<Rect> grainAround(Rect area, List<Rect> holes) {
  final cut = [
    for (final h in holes)
      if (h.overlaps(area)) h.intersect(area),
  ];
  final ys = {
    area.top,
    area.bottom,
    for (final h in cut) ...[h.top, h.bottom],
  }.toList()..sort();
  final out = <Rect>[];
  // The spans of the band above, and where it began.
  var open = <(double, double)>[];
  var from = area.top;
  void close(double to) {
    for (final (left, right) in open) {
      out.add(Rect.fromLTRB(left, from, right, to));
    }
  }

  for (var i = 0; i + 1 < ys.length; i++) {
    final inBand = [
      for (final h in cut)
        if (h.top < ys[i + 1] && h.bottom > ys[i]) h,
    ]..sort((a, b) => a.left.compareTo(b.left));
    final spans = <(double, double)>[];
    var x = area.left;
    for (final h in inBand) {
      if (h.left > x) spans.add((x, h.left));
      if (h.right > x) x = h.right;
    }
    if (x < area.right) spans.add((x, area.right));
    if (listEquals(spans, open)) continue;
    close(ys[i]);
    open = spans;
    from = ys[i];
  }
  close(area.bottom);
  return out;
}

class _GrainPainter extends CustomPainter {
  _GrainPainter({required this.tile, required this.opacity, required this.tint, required this.holes})
    : super(repaint: holes);

  final ui.Image tile;
  final double opacity;

  /// The specks' colour: the tile is white, so modulating by this tints it on the GPU.
  final Color tint;
  final _GrainHoles holes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = ImageShader(tile, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
      ..color = Color.fromRGBO(255, 255, 255, _strengthOn(size, opacity))
      ..colorFilter = ColorFilter.mode(tint, BlendMode.modulate)
      ..filterQuality = FilterQuality.none;
    final screen = Offset.zero & size;
    if (holes.rects.isEmpty) return canvas.drawRect(screen, paint);
    // Covers stay clean: the grain is drawn as the rectangles around them. Cutting each cover out of one full-window
    // rectangle instead made the graphics card build a mask as big as the window for every frame that scrolls:
    // ~15 ms on a laptop's Intel GPU, most of a frame's time. Hard edges, so neighbours meet without a seam.
    paint.isAntiAlias = false;
    for (final r in grainAround(screen, holes.rects)) {
      canvas.drawRect(r, paint);
    }
    // A cover under a curved clip (Crescent's arc) is cut to that curve too, so the page below the curve keeps its
    // grain: only that cover's own rectangle needs the mask.
    for (var i = 0; i < holes.rects.length; i++) {
      final shape = holes.shapeAt(i);
      if (shape == null) continue;
      final hole = holes.rects[i].intersect(screen);
      if (hole.isEmpty) continue;
      canvas.save();
      canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(hole), shape));
      for (final r in grainAround(hole, [
        for (var j = 0; j < holes.rects.length; j++)
          // Another cover over this one stays clean; one curve's leftover is drawn once.
          if (j != i && (j < i || holes.shapeAt(j) == null)) holes.rects[j],
      ])) {
        canvas.drawRect(r, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter oldDelegate) =>
      tile != oldDelegate.tile || opacity != oldDelegate.opacity || tint != oldDelegate.tint;
}

/// One [color] over all of its room with the film grain already in it: painted once, where the colour and the grain
/// over it fill it twice in every frame. For a view that fills the window and moves all the time; what lies on it gets
/// no grain, as covers don't.
class GrainedColor extends StatelessWidget {
  const GrainedColor({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: GrainOverlay.look,
    builder: (context, grain, _) => grain == null || color.a < 1
        ? ColoredBox(color: color, child: const SizedBox.expand())
        : GrainFree(
            // On its own layer: what moves above it would have it made again in every frame.
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _GrainedColorPainter(
                  color,
                  grain,
                  // The grain is laid over the window, outside the app's own zoom.
                  MediaQuery.devicePixelRatioOf(context) / View.of(context).devicePixelRatio,
                ),
              ),
            ),
          ),
  );
}

class _GrainedColorPainter extends CustomPainter {
  _GrainedColorPainter(this.color, this.grain, this.zoom);

  final Color color;
  final GrainLook grain;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final side = grain.tile.width;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(Offset.zero & Size.square(side.toDouble()), Paint()..color = color)
      ..drawImage(
        grain.tile,
        Offset.zero,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, grain.strength)
          ..colorFilter = ColorFilter.mode(grain.tint, BlendMode.modulate),
      );
    final picture = recorder.endRecording();
    final tile = picture.toImageSync(side, side);
    picture.dispose();
    final shader = ImageShader(
      tile,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(1 / zoom, 1 / zoom, 1).storage,
      filterQuality: FilterQuality.none,
    );
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    // The picture just recorded keeps what it needs of them.
    shader.dispose();
    tile.dispose();
  }

  @override
  bool shouldRepaint(_GrainedColorPainter old) => old.color != color || old.grain != grain || old.zoom != zoom;
}

/// A cover with no grain over it: [GrainOverlay] leaves its rectangle out.
class GrainFree extends SingleChildRenderObjectWidget {
  const GrainFree({super.key, super.child});

  /// The covers' rectangles on screen, and what tells they moved (kept up only while something listens).
  @visibleForTesting
  static List<Rect> get holes => _GrainHoles.instance.rects;

  /// Each hole's outline when a curved clip cuts it (null: just its rectangle in [holes]).
  @visibleForTesting
  static List<Path?> get holeShapes => [for (var i = 0; i < holes.length; i++) _GrainHoles.instance.shapeAt(i)];

  @visibleForTesting
  static Listenable get moved => _GrainHoles.instance;

  // A route under an opaque one is kept offstage with its tickers off: its covers aren't on screen.
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrainFree()..onstage = TickerMode.valuesOf(context).enabled;

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderGrainFree).onstage = TickerMode.valuesOf(context).enabled;
}

class _RenderGrainFree extends RenderProxyBox {
  bool onstage = true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _GrainHoles.instance.boxes.add(this);
  }

  @override
  void detach() {
    _GrainHoles.instance.boxes.remove(this);
    super.detach();
  }
}

/// Where the [GrainFree] covers are on screen, checked after every frame the app draws anyway (no extra frames):
/// a cover that moved repaints the grain once.
class _GrainHoles extends ChangeNotifier {
  _GrainHoles._() {
    SchedulerBinding.instance.addPersistentFrameCallback((_) => _check());
  }

  static final instance = _GrainHoles._();

  final boxes = <_RenderGrainFree>{};
  List<Rect> rects = const [];

  /// For each of [rects], the nearest curved clip ([ClipPath]) above that cover with its top-left on screen, or null.
  List<(RenderClipPath, Offset)?> shapes = const [];

  /// Hole [i] cut to its curved clip, on screen; null when it has none.
  Path? shapeAt(int i) {
    final (clip, origin) = shapes[i] ?? (null, Offset.zero);
    final curve = clip?.clipper?.getClip(clip.size).shift(origin);
    return curve == null ? null : Path.combine(PathOperation.intersect, Path()..addRect(rects[i]), curve);
  }

  void _check() {
    if (!hasListeners) return;
    final now = [
      for (final b in boxes)
        if (b.onstage && b.attached && b.hasSize && !b.size.isEmpty) ?_onScreen(b),
    ];
    final nowRects = [for (final h in now) h.$1];
    final nowShapes = [for (final h in now) h.$2];
    if (listEquals(nowRects, rects) && listEquals(nowShapes, shapes)) return;
    rects = nowRects;
    shapes = nowShapes;
    notifyListeners();
  }

  /// The part of [box] actually painted: null when an ancestor doesn't paint it (another tab of an
  /// IndexedStack, Offstage), else its rectangle cut to the scroll views and clips around it, and the curved clip
  /// above it (only translated, as Crescent's is) whose path cuts it further.
  static (Rect, (RenderClipPath, Offset)?)? _onScreen(RenderBox box) {
    // Check visibility up the tree first so hidden/offstage boxes bail out with zero Matrix4 allocations.
    List<(RenderObject, Rect)>? clips;
    RenderClipPath? curve;
    RenderObject child = box;
    for (var parent = box.parent; parent != null; child = parent, parent = parent.parent) {
      if (!parent.paintsChild(child) || (parent is RenderIndexedStack && !_shown(parent, child))) return null;
      final clip = parent.describeApproximatePaintClip(child);
      if (clip != null) (clips ??= []).add((parent, clip));
      if (curve == null && parent is RenderClipPath && parent.clipper != null) curve = parent;
    }
    var rect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    if (clips != null) {
      for (final (parent, clip) in clips) {
        rect = rect.intersect(MatrixUtils.transformRect(parent.getTransformTo(null), clip));
        if (rect.width <= 0 || rect.height <= 0) return null;
      }
    }
    return (rect, curve == null ? null : (curve, MatrixUtils.transformPoint(curve.getTransformTo(null), Offset.zero)));
  }

  // RenderIndexedStack doesn't answer paintsChild for its hidden children.
  static bool _shown(RenderIndexedStack stack, RenderObject child) {
    var i = 0;
    for (var c = stack.firstChild; c != null && c != child; c = stack.childAfter(c)) {
      i++;
    }
    return i == stack.index;
  }
}
