import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Vector line-art motifs for [VisualSettingCard], rendered in Material 3 dynamic colors.
enum VisualCardArt {
  eqSliders,
  fxOutline,
  soundwave,
  crossfade,
  palette,
  playerPhone,
  playback,
  cloudSync,
  downloads,
}

/// Expressive Material 3 visual settings card with live status dot, uppercase telemetry,
/// bold display title, and oversized vector line-art bleeding into the right edge.
class VisualSettingCard extends StatelessWidget {
  const VisualSettingCard({
    super.key,
    required this.title,
    required this.status,
    required this.art,
    this.active = false,
    this.compact = false,
    this.onTap,
  });

  final String title;
  final String status;
  final VisualCardArt art;
  final bool active;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final height = compact ? 86.0 : 124.0;
    final artColor = (active ? cs.primary : cs.onSurfaceVariant).withValues(alpha: active ? 0.34 : 0.22);

    return Material(
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 22 : 28),
        side: BorderSide(
          color: active ? cs.primary.withValues(alpha: 0.32) : cs.outlineVariant.withValues(alpha: 0.24),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              // Oversized vector artwork bleeding cleanly into the right side
              Positioned(
                right: compact ? 12 : -6,
                top: 0,
                bottom: 0,
                width: compact ? 108 : 138,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _VisualArtPainter(art: art, color: artColor, accent: cs.primary),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, compact ? 14 : 18, compact ? 120 : 132, compact ? 14 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: compact ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
                  children: [
                    if (!compact) ...[
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active ? cs.primary : cs.outlineVariant,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              status.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall?.copyWith(
                                letterSpacing: 1.0,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: cs.onSurface,
                        ),
                      ),
                    ] else ...[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (active) ...[
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: cs.primary),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              status.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall?.copyWith(
                                letterSpacing: 0.9,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisualArtPainter extends CustomPainter {
  const _VisualArtPainter({required this.art, required this.color, required this.accent});

  final VisualCardArt art;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (art) {
      case VisualCardArt.eqSliders:
        canvas.save();
        canvas.translate(size.width * 0.56, size.height * 0.56);
        canvas.rotate(-0.24);
        final frame = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 96, height: 96),
          const Radius.circular(20),
        );
        canvas.drawRRect(frame, stroke);
        const xs = [-24.0, 0.0, 24.0];
        const ys = [8.0, -14.0, 4.0];
        for (var i = 0; i < 3; i++) {
          canvas.drawLine(Offset(xs[i], -32), Offset(xs[i], ys[i] - 9), stroke);
          canvas.drawLine(Offset(xs[i], ys[i] + 9), Offset(xs[i], 32), stroke);
          canvas.drawCircle(Offset(xs[i], ys[i]), 9, stroke);
        }
        canvas.restore();

      case VisualCardArt.fxOutline:
        final tp = TextPainter(
          text: TextSpan(
            text: 'FX',
            style: TextStyle(
              fontSize: 82,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: -4,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.4
                ..color = color,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(size.width - tp.width - 6, (size.height - tp.height) / 2 + 4));

      case VisualCardArt.soundwave:
        final cy = size.height / 2;
        const bars = [0.22, 0.55, 0.85, 0.40, 0.20, 0.62, 0.95, 0.50, 0.25, 0.72, 0.42, 0.22, 0.48, 0.30];
        final step = size.width / (bars.length + 1);
        final barPaint = Paint()
          ..color = color
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < bars.length; i++) {
          final x = step * (i + 1);
          final half = (size.height * 0.36) * bars[i];
          canvas.drawLine(Offset(x, cy - half), Offset(x, cy + half), barPaint);
        }

      case VisualCardArt.crossfade:
        final w = size.width, h = size.height;
        final p1 = Path()
          ..moveTo(w * 0.22, h * 0.24)
          ..cubicTo(w * 0.55, h * 0.24, w * 0.55, h * 0.76, w * 0.88, h * 0.76);
        final p2 = Path()
          ..moveTo(w * 0.22, h * 0.76)
          ..cubicTo(w * 0.55, h * 0.76, w * 0.55, h * 0.24, w * 0.88, h * 0.24);
        canvas.drawPath(p1, stroke);
        canvas.drawPath(p2, stroke);

      case VisualCardArt.palette:
        canvas.save();
        canvas.translate(size.width * 0.62, size.height * 0.52);
        canvas.drawCircle(Offset.zero, 38, stroke);
        for (var i = 0; i < 5; i++) {
          final a = -math.pi * 0.85 + i * 0.65;
          canvas.drawCircle(Offset(math.cos(a) * 20, math.sin(a) * 20), 6, stroke);
        }
        canvas.restore();

      case VisualCardArt.playerPhone:
        canvas.save();
        canvas.translate(size.width * 0.58, size.height * 0.54);
        canvas.rotate(0.18);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 64, height: 102), const Radius.circular(14)),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(-20, -34, 40, 36), const Radius.circular(7)),
          stroke,
        );
        canvas.drawLine(const Offset(-20, 14), const Offset(20, 14), stroke);
        canvas.drawCircle(const Offset(0, 30), 8, stroke);
        canvas.restore();

      case VisualCardArt.playback:
        canvas.save();
        canvas.translate(size.width * 0.62, size.height * 0.52);
        canvas.drawCircle(Offset.zero, 34, stroke);
        final tri = Path()
          ..moveTo(-8, -14)
          ..lineTo(16, 0)
          ..lineTo(-8, 14)
          ..close();
        canvas.drawPath(tri, stroke);
        canvas.restore();

      case VisualCardArt.cloudSync:
        final cx = size.width * 0.60, cy = size.height * 0.54;
        final cloud = Path()
          ..moveTo(cx - 26, cy + 12)
          ..lineTo(cx + 26, cy + 12)
          ..arcToPoint(Offset(cx + 22, cy - 10), radius: const Radius.circular(14), clockwise: false)
          ..arcToPoint(Offset(cx - 14, cy - 14), radius: const Radius.circular(20), clockwise: false)
          ..arcToPoint(Offset(cx - 26, cy + 12), radius: const Radius.circular(14), clockwise: false);
        canvas.drawPath(cloud, stroke);

      case VisualCardArt.downloads:
        final cx = size.width * 0.62, cy = size.height * 0.52;
        canvas.drawLine(Offset(cx, cy - 22), Offset(cx, cy + 10), stroke);
        canvas.drawLine(Offset(cx - 12, cy - 2), Offset(cx, cy + 10), stroke);
        canvas.drawLine(Offset(cx + 12, cy - 2), Offset(cx, cy + 10), stroke);
        canvas.drawLine(Offset(cx - 22, cy + 20), Offset(cx + 22, cy + 20), stroke);
    }
  }

  @override
  bool shouldRepaint(_VisualArtPainter old) => old.art != art || old.color != color;
}
