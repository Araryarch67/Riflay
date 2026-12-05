import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../models/track.dart';
import '../../services/ui_beat.dart';
import '../theme.dart';
import '../widgets/card_3d.dart';
import '../widgets/controls.dart' show AccentBuilder, Artwork;
import '../widgets/flower_cover.dart' show FlowerBorder;
import '../widgets/wavy_seek_track.dart';
import '../widgets/app_icon.dart';

/// How a poster's song cards look: a light or dark widget, frosted glass (the photo blurred through it), liquid glass
/// (clear, the photo bent by its thick edge, light caught on its rim), or the cover's own colour.
enum PosterCardStyle { light, dark, glass, liquid, cover }

/// The shape behind a song card's play button.
enum PosterPlayShape { circle, flower, square }

/// How a song card's progress bar is drawn: a straight line or the player's wave.
enum PosterBarStyle { straight, wavy }

/// A song as a phone's "now playing" widget, drawn for a poster: the cover, the song, a progress bar at [progress]
/// (0–1) with its times, the transport and a volume bar. When [live] is true, it gently floats with subtle 3D motion,
/// dancing equalizer bars, and a gliding progress bar on the shared [UiBeat].
class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.track,
    this.progress = 0.4,
    this.style = PosterCardStyle.light,
    this.playShape = PosterPlayShape.circle,
    this.bar = PosterBarStyle.straight,
    this.live = false,
    this.livePhase,
  });

  final Track track;
  final double progress;
  final PosterCardStyle style;
  final PosterPlayShape playShape;
  final PosterBarStyle bar;
  final bool live;

  /// Optional fixed phase (radians) used while capturing seamless Live Poster GIF frames.
  final double? livePhase;

  /// The width it is laid out at; a poster scales it.
  static const width = 264.0;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  /// Raised off the photo: a tight shadow where it nearly touches, a wide soft one under it, lower down.
  static const _lift = [
    BoxShadow(color: Color(0x2B000000), blurRadius: 8, offset: Offset(0, 3)),
    BoxShadow(color: Color(0x66000000), blurRadius: 36, offset: Offset(0, 20)),
  ];

  final _phase = ValueNotifier<double>(0);
  UiBeatListener? _beat;

  @override
  void initState() {
    super.initState();
    _syncBeat();
  }

  @override
  void didUpdateWidget(covariant PosterCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.live != widget.live || oldWidget.livePhase != widget.livePhase) _syncBeat();
  }

  void _syncBeat() {
    if (widget.live && widget.livePhase == null) {
      _beat ??= UiBeat.listen(UiBeat.period, (elapsed) {
        _phase.value += elapsed.inMicroseconds / 1e6;
      });
    } else {
      _beat?.cancel();
      _beat = null;
      if (!widget.live) _phase.value = 0;
    }
  }

  @override
  void dispose() {
    _beat?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget transformCard(Color? accent, double t) {
      final dy = math.sin(t) * 4.0;
      final rx = math.sin(t) * 0.032;
      final ry = math.cos(t) * 0.038;
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..translateByDouble(0, dy, 0, 1)
          ..rotateX(rx)
          ..rotateY(ry),
        child: _card(context, accent, t),
      );
    }

    Widget buildFor(Color? accent) {
      if (!widget.live && widget.livePhase == null) return _card(context, accent, 0);
      if (widget.livePhase case final fixed?) return transformCard(accent, fixed);
      return ValueListenableBuilder<double>(
        valueListenable: _phase,
        builder: (context, t, _) => transformCard(accent, t * 1.35),
      );
    }

    return widget.style == PosterCardStyle.cover
        ? AccentBuilder(track: widget.track, builder: (context, accent) => buildFor(accent))
        : buildFor(null);
  }

  Widget _card(BuildContext context, Color? accent, double t) {
    final style = widget.style;
    final track = widget.track;
    final light = style == PosterCardStyle.light;
    final glass = style == PosterCardStyle.glass;
    final liquid = style == PosterCardStyle.liquid;
    final ink = light ? const Color(0xFF141518) : Colors.white;
    final soft = ink.withValues(alpha: light ? 0.54 : 0.62);
    final text = Theme.of(context).textTheme;
    final length = track.duration ?? const Duration(minutes: 3, seconds: 30);
    final liveProgress = widget.live
        ? (widget.progress + (t / math.max(30, length.inSeconds))) % 1.0
        : widget.progress.clamp(0.0, 1.0);
    final at = length * liveProgress;
    String time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

    Widget progressBar(double value, {bool thumb = false}) {
      final v = value.clamp(0.0, 1.0);
      return SizedBox(
        height: thumb ? 10 : 4,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: light ? 0.14 : 0.20),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Container(
                  height: 4,
                  width: w * v,
                  decoration: BoxDecoration(color: ink.withValues(alpha: 0.90), borderRadius: BorderRadius.circular(2)),
                ),
                if (thumb)
                  Positioned(
                    left: (w * v - 5).clamp(0.0, math.max(0.0, w - 10)),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: ink,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.35), blurRadius: 6)],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }

    // The player's own wave, still: a disabled slider, so it draws in the card's ink and takes no input.
    Widget wavyBar(double value) => SizedBox(
      height: 14,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 4,
          trackShape: const WavySeekTrack(),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5, disabledThumbRadius: 5, elevation: 0),
          overlayShape: SliderComponentShape.noOverlay,
          disabledActiveTrackColor: ink.withValues(alpha: 0.90),
          disabledInactiveTrackColor: ink.withValues(alpha: light ? 0.14 : 0.20),
          disabledThumbColor: ink,
          padding: EdgeInsets.zero,
        ),
        child: Slider(value: value.clamp(0.0, 1.0), onChanged: null),
      ),
    );

    final borderColor = switch (style) {
      PosterCardStyle.light => Colors.white.withValues(alpha: 0.78),
      PosterCardStyle.dark => Colors.white.withValues(alpha: 0.14),
      PosterCardStyle.glass => Colors.white.withValues(alpha: 0.28),
      PosterCardStyle.liquid => Colors.white.withValues(alpha: 0.34),
      PosterCardStyle.cover => Colors.white.withValues(alpha: 0.20),
    };
    final corners = BorderRadius.circular(28);
    final coverBase = accent ?? const Color(0xFF4A5568);
    final body = Container(
      width: PosterCard.width,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: switch (style) {
          PosterCardStyle.light => const Color(0xF0F4F6FA),
          PosterCardStyle.dark => null,
          PosterCardStyle.glass => Colors.white.withValues(alpha: 0.10),
          PosterCardStyle.liquid => null,
          PosterCardStyle.cover => null,
        },
        gradient: switch (style) {
          PosterCardStyle.dark => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xEB22242A), Color(0xF2121317)],
          ),
          PosterCardStyle.liquid => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: 0.12), Colors.black.withValues(alpha: 0.22)],
          ),
          PosterCardStyle.glass => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withValues(alpha: 0.26), Colors.white.withValues(alpha: 0.06)],
          ),
          PosterCardStyle.cover => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.sink(coverBase, 0.32).withValues(alpha: 0.94),
              AppColors.sink(coverBase, 0.62).withValues(alpha: 0.96),
            ],
          ),
          PosterCardStyle.light => null,
        },
        borderRadius: corners,
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Decoded four times sharper than drawn: the poster enlarges its cards, zooms in while editing and is
          // saved at 1080 pixels or more, where a cover decoded at its laid-out size went soft.
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: light ? 0.18 : 0.34),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(devicePixelRatio: 4),
              child: Artwork(track: track, size: PosterCard.width - 32, radius: 18),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: soft, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (widget.live)
                _LiveEqBars(phase: t, color: ink.withValues(alpha: 0.85))
              else
                AppIcon(Icons.favorite_rounded, size: 19, color: ink.withValues(alpha: 0.78)),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.bar == PosterBarStyle.wavy) wavyBar(liveProgress) else progressBar(liveProgress, thumb: true),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                time(at),
                style: text.labelSmall?.copyWith(
                  color: soft,
                  fontSize: 10.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '-${time(length - at)}',
                style: text.labelSmall?.copyWith(
                  color: soft,
                  fontSize: 10.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(Icons.skip_previous_rounded, size: 28, color: ink.withValues(alpha: 0.88)),
              const SizedBox(width: 22),
              Container(
                width: 44,
                height: 44,
                decoration: ShapeDecoration(
                  color: ink.withValues(alpha: light ? 0.10 : 0.16),
                  shape: switch (widget.playShape) {
                    PosterPlayShape.circle => const CircleBorder(),
                    PosterPlayShape.flower => const FlowerBorder(),
                    PosterPlayShape.square => RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  },
                ),
                child: AppIcon(Icons.pause_rounded, size: 26, color: ink),
              ),
              const SizedBox(width: 22),
              AppIcon(Icons.skip_next_rounded, size: 28, color: ink.withValues(alpha: 0.88)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AppIcon(Icons.volume_down_rounded, size: 14, color: soft),
              const SizedBox(width: 6),
              Expanded(child: progressBar(0.65)),
              const SizedBox(width: 6),
              AppIcon(Icons.volume_up_rounded, size: 14, color: soft),
            ],
          ),
        ],
      ),
    );
    final shadow = DecoratedBox(
      decoration: BoxDecoration(borderRadius: corners, boxShadow: _lift),
      child: body,
    );
    if (liquid) {
      // What is behind softened through its body (a card behind it is not read through it, doubled), but bent sharp
      // and larger along its thick edge, as glass bends light; then the light on its rim. All drawn in the card's own
      // space, so it follows the card in 3D.
      return DecoratedBox(
        decoration: BoxDecoration(borderRadius: corners, boxShadow: _lift),
        child: ClipRRect(
          borderRadius: corners,
          child: _Lens(
            scale: 1.05,
            blur: 3.5,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipPath(
                    clipper: _Ring(15, corners.topLeft.x),
                    child: const _Lens(scale: 1.24, blur: 0.6, child: SizedBox.expand()),
                  ),
                ),
                body,
                Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: _Rim(corners.topLeft.x))),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!glass) return shadow;
    // The photo behind seen through it, blurred: drawn by the poster itself, so it follows the card in 3D (the
    // app's liquid glass places its shapes unturned).
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: corners, boxShadow: _lift),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: body),
      ),
    );
  }
}

/// [child] (a card) drawn with [transform], with a body behind it: thin layers of its shape set back in depth, so a
/// card turned in 3D shows an edge, as a slab of glass or plastic does, instead of a flat sheet. Each layer has its
/// own whole matrix, side by side with the card, not nested in it: a renderer that flattens a nested 3D transform
/// (once part of the card is drawn into a layer of its own) had dropped the body.
class PosterSlab extends StatelessWidget {
  const PosterSlab({super.key, required this.style, required this.transform, required this.child, this.thickness = 4});

  final PosterCardStyle style;
  final Matrix4 transform;
  final Widget child;

  /// How deep the card is, before it is scaled.
  final double thickness;

  @override
  Widget build(BuildContext context) => Slab3D(
    transform: transform,
    thickness: thickness,
    // Glass is a rim only: filled, the layers piled up behind a flat card into a grey sheet.
    rim: style == PosterCardStyle.glass || style == PosterCardStyle.liquid,
    edge: switch (style) {
      PosterCardStyle.light => const Color(0xFFAEB3BC),
      PosterCardStyle.dark => const Color(0xFF0B0B0D),
      PosterCardStyle.glass => Colors.white.withValues(alpha: 0.28),
      PosterCardStyle.liquid => Colors.white.withValues(alpha: 0.16),
      PosterCardStyle.cover => const Color(0xB3000000),
    },
    child: child,
  );
}

/// The photo behind [child] enlarged by [scale] about [child]'s middle and blurred by [blur]: a lens. Worked out where it
/// is painted, so the middle is its own (a plain backdrop filter scales about the screen's corner).
class _Lens extends SingleChildRenderObjectWidget {
  const _Lens({required this.scale, required this.blur, super.child});

  final double scale, blur;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLens(scale, blur);

  @override
  void updateRenderObject(BuildContext context, _RenderLens lens) => lens
    ..scale = scale
    ..blur = blur;
}

class _RenderLens extends RenderProxyBox {
  _RenderLens(this._scale, this._blur);

  double _scale, _blur;
  set scale(double v) {
    if (v == _scale) return;
    _scale = v;
    markNeedsPaint();
  }

  set blur(double v) {
    if (v == _blur) return;
    _blur = v;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  BackdropFilterLayer? get layer => super.layer as BackdropFilterLayer?;

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = offset + size.center(Offset.zero);
    final zoom = Matrix4.translationValues(c.dx, c.dy, 0)
      ..scaleByDouble(_scale, _scale, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    final matrix = ImageFilter.matrix(zoom.storage, filterQuality: FilterQuality.medium);
    layer ??= BackdropFilterLayer();
    layer!.filter = _blur <= 0
        ? matrix
        : ImageFilter.compose(
            outer: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
            inner: matrix,
          );
    context.pushLayer(layer!, super.paint, offset);
  }
}

/// A rounded card's outer band, [inset] wide.
class _Ring extends CustomClipper<Path> {
  const _Ring(this.inset, this.radius);

  final double inset, radius;

  @override
  Path getClip(Size size) {
    final outer = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(outer.deflate(inset));
  }

  @override
  bool shouldReclip(_Ring old) => old.inset != inset || old.radius != radius;
}

/// Light caught by glass: bright on the rim at the top left and, fainter, the bottom right, and a soft sheen down
/// from the top.
class _Rim extends CustomPainter {
  const _Rim(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    // A soft sheen down from the top.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: const Alignment(0, -0.2),
          colors: [Colors.white.withValues(alpha: 0.24), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
    // Reflections on its face: a soft glint of light at the top left and a faint streak across it, as a window
    // shows on a drop of water.
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawOval(
      Rect.fromLTWH(-size.width * 0.15, -size.height * 0.12, size.width * 0.75, size.height * 0.32),
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withValues(alpha: 0.30), Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(-size.width * 0.15, -size.height * 0.12, size.width * 0.75, size.height * 0.32)),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.13),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.07),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.30, 0.38, 0.46, 0.52, 0.58],
        ).createShader(rect),
    );
    // Light gathered through the glass onto its foot, as a lens focuses it.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: const Alignment(0, 0.55),
          colors: [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.restore();
    // Shade just inside the edge, deepest at the foot: the glass has thickness.
    canvas.drawRRect(
      rrect.deflate(6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.22)],
        ).createShader(rect),
    );
    // The rim catching the light: bright at the top left, again at the bottom right, faint between.
    canvas.drawRRect(
      rrect.deflate(3.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.75),
          ],
          stops: const [0, 0.3, 0.65, 1],
        ).createShader(rect),
    );
    // A thin inner line of light just under the rim at the top, as the far side of the glass catches it too.
    canvas.drawRRect(
      rrect.deflate(5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Colors.white.withValues(alpha: 0.5), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.radius != radius;
}

class _LiveEqBars extends StatelessWidget {
  const _LiveEqBars({required this.phase, required this.color});

  final double phase;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 16,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 3.5,
              height: 4 + (11 * (0.5 + 0.5 * math.sin(phase * (4.2 + i * 1.1) + i * 1.7))),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}
