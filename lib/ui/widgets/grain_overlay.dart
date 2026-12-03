import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../services/appearance.dart';
import '../../services/layout_prefs.dart';
import '../../services/video_mode.dart';

/// Subtle, cinema-grade film grain texture painted over solid & gradient surfaces.
///
/// Generates a single 128×128 tileable monochrome noise [ui.Image] once per app run
/// (~64 KB) and tiles it via GPU [ImageShader] inside a [RepaintBoundary] — zero CPU
/// cost during scrolling or playback. Disabled automatically in Lightweight mode.
class GrainOverlay extends StatefulWidget {
  const GrainOverlay({super.key, this.opacity});

  /// Optional strength override (defaults to a subtle 0.048 on dark, 0.032 on light).
  final double? opacity;

  @override
  State<GrainOverlay> createState() => _GrainOverlayState();
}

class _GrainOverlayState extends State<GrainOverlay> {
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
    ui.decodeImageFromPixels(
      pixels,
      side,
      side,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  @override
  void initState() {
    super.initState();
    if (_tile == null) {
      _ensureTile().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Appearance.instance, LayoutPrefs.instance, VideoMode.instance]),
      builder: (context, _) {
        if (!Appearance.instance.grain || LayoutPrefs.lightweight || VideoMode.instance.showingPageBackground) {
          return const SizedBox.shrink();
        }
        final tile = _tile;
        if (tile == null) return const SizedBox.shrink();
        final isLight = Theme.of(context).brightness == Brightness.light;
        final strength = widget.opacity ?? (isLight ? 0.018 : 0.026);
        return IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GrainPainter(tile: tile, opacity: strength),
              size: Size.infinite,
            ),
          ),
        );
      },
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter({required this.tile, required this.opacity});

  final ui.Image tile;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    // Smaller surfaces / compact windows automatically get softer, lower-intensity grain.
    final sizeFactor = (size.shortestSide / 640.0).clamp(0.45, 1.0);
    final effectiveOpacity = (opacity * sizeFactor).clamp(0.005, 0.08);
    final paint = Paint()
      ..shader = ImageShader(tile, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
      ..color = Color.fromRGBO(255, 255, 255, effectiveOpacity)
      ..filterQuality = FilterQuality.none;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _GrainPainter oldDelegate) =>
      tile != oldDelegate.tile || opacity != oldDelegate.opacity;
}
