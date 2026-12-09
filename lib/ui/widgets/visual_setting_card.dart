import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/layout_prefs.dart';
import '../theme.dart';
import 'app_icon.dart';

/// Material You tonal color role for [VisualSettingCard].
enum VisualCardTone { primary, secondary, tertiary }

/// Animated Material 3 Expressive visual motifs for [VisualSettingCard].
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
  listenTogether,
  connect,
  androidAuto,
  power,
  about,
}

/// Spaced stack of Material You rounded pill-cards (10px breathing room, zero harsh borders).
class VisualSettingGroup extends StatelessWidget {
  const VisualSettingGroup({super.key, required this.children, this.spacing = 10});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed) ...[if (i > 0) SizedBox(height: spacing), child],
      ],
    );
  }
}

/// Featured Material You mascot card — pairs Riflay's transparent cutout mascot
/// (`assets/icon/launcher/mascot.png`) with an interactive morphing scalloped halo,
/// pointer-follow parallax, and a playful poke bounce with musical note particles.
class MascotSettingBanner extends StatefulWidget {
  const MascotSettingBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  @override
  State<MascotSettingBanner> createState() => _MascotSettingBannerState();
}

class _MascotSettingBannerState extends State<MascotSettingBanner> with SingleTickerProviderStateMixin {
  bool _pressed = false;
  bool _hovered = false;
  Offset _pointer = Offset.zero;

  /// One-shot playful bounce + note burst when the user pokes/taps the mascot (0 idle redraws at rest).
  late final AnimationController _poke = AnimationController(
    vsync: this,
    duration: LayoutPrefs.dur(const Duration(milliseconds: 620)),
  );

  @override
  void dispose() {
    _poke.dispose();
    super.dispose();
  }

  void _triggerPoke() {
    if (!LayoutPrefs.moves) return;
    HapticFeedback.lightImpact();
    _poke.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = theme.textTheme;

    final radius = LayoutPrefs.radius(_pressed ? 20 : 28);
    final borderRadius = BorderRadius.circular(radius);

    final bg = AppColors.glass
        ? cs.surfaceContainerHigh.withValues(alpha: _hovered ? 0.50 : 0.38)
        : (_hovered ? cs.surfaceContainerHigh : cs.surfaceContainerLow);
    final border = cs.primary.withValues(alpha: _hovered ? 0.32 : 0.12);

    return MouseRegion(
      onHover: (e) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return;
        final rel = Offset(
          ((e.localPosition.dx / box.size.width) * 2 - 1).clamp(-1.0, 1.0),
          ((e.localPosition.dy / box.size.height) * 2 - 1).clamp(-1.0, 1.0),
        );
        if ((rel - _pointer).distance > 0.03) setState(() => _pointer = rel);
      },
      onExit: (_) {
        if (_pointer != Offset.zero || _hovered) {
          setState(() {
            _pointer = Offset.zero;
            _hovered = false;
          });
        }
      },
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: LayoutPrefs.dur(const Duration(milliseconds: 140)),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: LayoutPrefs.dur(const Duration(milliseconds: 220)),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(bg, cs.primaryContainer, _hovered ? 0.24 : 0.12)!, bg],
            ),
            border: Border.all(color: border, width: _hovered ? 1.1 : 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: borderRadius,
              splashColor: cs.primary.withValues(alpha: 0.10),
              highlightColor: cs.primary.withValues(alpha: 0.06),
              onHover: (v) {
                if (_hovered != v) setState(() => _hovered = v);
              },
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              onTap: () {
                _triggerPoke();
                widget.onTap();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 18, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Interactive transparent-cutout mascot with morphing scalloped halo & note burst.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _triggerPoke,
                      child: SizedBox(
                        width: 82,
                        height: 82,
                        child: AnimatedBuilder(
                          animation: _poke,
                          builder: (context, child) {
                            final p = _poke.value;
                            // Damped elastic bounce + playful head tilt on poke.
                            final bounce = p > 0 ? math.sin(p * math.pi * 2.5) * (1.0 - p) : 0.0;
                            final scale = (_hovered ? 1.06 : 1.0) + bounce * 0.09;
                            final tilt = _pointer.dx * 0.06 + bounce * 0.14;
                            final dx = _pointer.dx * 3.5;
                            final dy = _pointer.dy * 2.5 - bounce.abs() * 5.0;
                            final haloTurns = (_hovered ? 0.06 : 0.0) + p * 0.18;
                            return Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.bottomCenter,
                              children: [
                                // Morphing M3 Expressive scalloped halo behind the transparent mascot.
                                Center(
                                  child: AnimatedScale(
                                    scale: _hovered ? 1.08 : 0.96,
                                    duration: LayoutPrefs.dur(const Duration(milliseconds: 260)),
                                    curve: Curves.easeOutCubic,
                                    child: AnimatedRotation(
                                      turns: haloTurns,
                                      duration: LayoutPrefs.dur(const Duration(milliseconds: 340)),
                                      curve: Curves.easeOutCubic,
                                      child: CustomPaint(
                                        size: const Size.square(68),
                                        painter: _MascotHaloPainter(
                                          color: cs.primary.withValues(alpha: _hovered ? 0.24 : 0.15),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Cutout mascot image with parallax + poke bounce.
                                Transform.translate(
                                  offset: Offset(dx, dy),
                                  child: Transform.rotate(
                                    angle: tilt,
                                    alignment: Alignment.bottomCenter,
                                    child: Transform.scale(
                                      scale: scale,
                                      alignment: Alignment.bottomCenter,
                                      child: child,
                                    ),
                                  ),
                                ),
                                // Floating musical notes on poke (0 work when p == 0).
                                if (p > 0.01 && p < 0.99)
                                  for (final (i, dir) in const [-1.0, 0.2, 1.0].indexed)
                                    Positioned(
                                      top: 16 - p * (34 + i * 8),
                                      left: 34 + dir * (10 + p * 22),
                                      child: Opacity(
                                        opacity: (math.sin(p * math.pi)).clamp(0.0, 1.0),
                                        child: Transform.scale(
                                          scale: 0.7 + p * 0.45,
                                          child: Icon(
                                            i.isEven ? Icons.music_note_rounded : Icons.audiotrack_rounded,
                                            size: 14,
                                            color: cs.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                              ],
                            );
                          },
                          child: Image.asset(
                            'assets/icon/launcher/mascot.png',
                            width: 82,
                            height: 82,
                            fit: BoxFit.contain,
                            cacheWidth: 256,
                            errorBuilder: (_, _, _) => Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(color: cs.surfaceContainerHighest, shape: BoxShape.circle),
                              child: AppIcon(Icons.library_music_rounded, color: cs.onSurface),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10, top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                              decoration: ShapeDecoration(
                                color: cs.primary.withValues(alpha: 0.14),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                widget.badge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AnimatedSlide(
                        offset: _hovered ? const Offset(0.18, 0) : Offset.zero,
                        duration: LayoutPrefs.dur(const Duration(milliseconds: 180)),
                        curve: Curves.easeOutCubic,
                        child: AppIcon(Icons.chevron_right_rounded, size: 22, color: cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MascotHaloPainter extends CustomPainter {
  const _MascotHaloPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final baseR = size.shortestSide * 0.44;
    const lobes = 10;
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final a = i / 120 * math.pi * 2;
      final r = baseR * (1 + 0.09 * math.sin(a * lobes));
      final pt = Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MascotHaloPainter old) => old.color != color;
}

/// Material You "Suggested settings" quick-jump card (soft rounded container with
/// animated leading badges and subtle breadcrumb trails).
class SuggestedSettingsCard extends StatelessWidget {
  const SuggestedSettingsCard({super.key, required this.heading, required this.items});

  final String heading;
  final List<SuggestedSettingItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bg = AppColors.glass ? cs.surfaceContainerHigh.withValues(alpha: 0.36) : cs.surfaceContainerLow;
    final radius = BorderRadius.circular(LayoutPrefs.radius(24));

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.07), width: 0.75),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Text(
                  heading,
                  style: text.labelMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700, letterSpacing: 0.2),
                ),
              ),
              for (final (i, item) in items.indexed) ...[
                if (i > 0)
                  Divider(height: 1, indent: 72, endIndent: 18, color: cs.outlineVariant.withValues(alpha: 0.22)),
                InkWell(
                  onTap: item.onTap,
                  splashColor: cs.primary.withValues(alpha: 0.10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    child: Row(
                      children: [
                        AnimatedSettingBadge(art: item.art, tone: item.tone, size: 42),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.trail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SuggestedSettingItem {
  const SuggestedSettingItem({
    required this.title,
    required this.trail,
    required this.art,
    required this.tone,
    required this.onTap,
  });

  final String title;
  final String trail;
  final VisualCardArt art;
  final VisualCardTone tone;
  final VoidCallback onTap;
}

/// Clean, refined Material 3 Expressive tonal icon badge (crisp native rounded icons
/// with subtle tonal depth and interaction-driven hover/press motion — no noisy idle loops).
class AnimatedSettingBadge extends StatelessWidget {
  const AnimatedSettingBadge({
    super.key,
    required this.art,
    this.icon,
    this.tone = VisualCardTone.primary,
    this.size = 46,
    this.active = false,
    this.hovered = false,
    this.pressed = false,
  });

  final VisualCardArt art;
  final IconData? icon;
  final VisualCardTone tone;
  final double size;
  final bool active;
  final bool hovered;
  final bool pressed;

  static IconData _iconFor(VisualCardArt art) => switch (art) {
    VisualCardArt.eqSliders => Icons.tune_rounded,
    VisualCardArt.fxOutline => Icons.equalizer_rounded,
    VisualCardArt.soundwave => Icons.graphic_eq_rounded,
    VisualCardArt.crossfade => Icons.blur_on_rounded,
    VisualCardArt.palette => Icons.palette_rounded,
    VisualCardArt.playerPhone => Icons.play_circle_rounded,
    VisualCardArt.playback => Icons.music_note_rounded,
    VisualCardArt.cloudSync => Icons.cloud_done_rounded,
    VisualCardArt.downloads => Icons.library_music_rounded,
    VisualCardArt.listenTogether => Icons.groups_rounded,
    VisualCardArt.connect => Icons.devices_rounded,
    VisualCardArt.androidAuto => Icons.directions_car_rounded,
    VisualCardArt.power => Icons.bolt_rounded,
    VisualCardArt.about => Icons.info_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = active
        ? Color.lerp(cs.surfaceContainerHighest, cs.primary, 0.16)!
        : cs.onSurface.withValues(alpha: hovered ? 0.12 : 0.08);
    final border = (active ? cs.primary : cs.onSurface).withValues(alpha: hovered ? 0.24 : 0.09);
    final fg = active ? cs.primary : cs.onSurface.withValues(alpha: 0.90);

    return FourPetalBadge(
      icon: icon ?? _iconFor(art),
      size: size,
      backgroundColor: bg,
      borderColor: border,
      iconColor: fg,
      hovered: hovered,
      pressed: pressed,
    );
  }
}

/// Material 3 Expressive 4-petal scalloped flower badge (smooth quatrefoil / 4-leaf clover).
class FourPetalBadge extends StatelessWidget {
  const FourPetalBadge({
    super.key,
    required this.icon,
    this.size = 44,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    this.hovered = false,
    this.pressed = false,
  });

  final IconData icon;
  final double size;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final bool hovered;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedRotation(
            turns: pressed ? -0.03 : (hovered ? 0.05 : 0.0),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: CustomPaint(
              size: Size.square(size),
              painter: _FourPetalFlowerPainter(fill: backgroundColor, stroke: borderColor),
            ),
          ),
          AppIcon(icon, size: size * 0.44, color: iconColor),
        ],
      ),
    );
  }
}

class _FourPetalFlowerPainter extends CustomPainter {
  const _FourPetalFlowerPainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    // Material 3 Expressive 4-petal flower: r(theta) = baseR * (1 + amp * cos(4 * theta)),
    // rotated by pi/4 so the 4 plush petals sit symmetrically on the diagonals.
    const amp = 0.135;
    final baseR = (size.shortestSide / 2 - 0.8) / (1 + amp);
    const steps = 96;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final r = baseR * (1 + amp * math.cos(4 * (theta - math.pi / 4)));
      final x = cx + r * math.cos(theta);
      final y = cy + r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85,
    );
  }

  @override
  bool shouldRepaint(covariant _FourPetalFlowerPainter oldDelegate) =>
      fill != oldDelegate.fill || stroke != oldDelegate.stroke;
}

/// Clean, Awwwards-grade Material You rounded pill-card with a bespoke animated
/// tonal badge on the left, crisp typography, optional live status pill, and
/// tactile M3 Expressive press/hover motion.
class VisualSettingCard extends StatefulWidget {
  const VisualSettingCard({
    super.key,
    required this.title,
    required this.status,
    required this.art,
    this.icon,
    this.leading,
    this.subtitle,
    this.tone = VisualCardTone.primary,
    this.active = false,
    this.compact = false,
    this.showChevron = true,
    this.onTap,
  });

  final String title;

  /// Short live status shown in a Material You tonal pill (pass empty to omit).
  final String status;

  /// Optional friendly one-line description under the title.
  final String? subtitle;
  final VisualCardArt art;

  /// Optional icon override inside the tonal squircle badge.
  final IconData? icon;

  /// Optional custom leading widget (e.g. brand avatar/logo) replacing the tonal badge.
  final Widget? leading;
  final VisualCardTone tone;
  final bool active;
  final bool compact;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  State<VisualSettingCard> createState() => _VisualSettingCardState();
}

class _VisualSettingCardState extends State<VisualSettingCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final baseRadius = LayoutPrefs.radius(widget.compact ? 22 : 24);
    final radius = _pressed ? LayoutPrefs.radius(16) : baseRadius;
    final borderRadius = BorderRadius.circular(radius);

    // Quiet, refined neutral surface — pure frosted glass in Glass mode, clean elevated card in solid mode.
    final bgColor = AppColors.glass
        ? cs.surfaceContainerHigh.withValues(alpha: _hovered ? 0.48 : 0.36)
        : (_hovered ? cs.surfaceContainerHigh : cs.surfaceContainerLow);
    final borderColor = cs.onSurface.withValues(alpha: _hovered ? 0.13 : 0.07);

    return AnimatedScale(
      scale: _pressed ? 0.986 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: borderRadius,
          border: Border.all(color: borderColor, width: 0.75),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: borderRadius,
            splashColor: cs.onSurface.withValues(alpha: 0.08),
            highlightColor: cs.onSurface.withValues(alpha: 0.05),
            onHover: (v) {
              if (_hovered != v) setState(() => _hovered = v);
            },
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: widget.compact ? 13 : 15),
              child: Row(
                children: [
                  AnimatedScale(
                    scale: _pressed ? 0.94 : (_hovered ? 1.04 : 1.0),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child:
                        widget.leading ??
                        AnimatedSettingBadge(
                          art: widget.art,
                          icon: widget.icon,
                          tone: widget.tone,
                          size: widget.compact ? 42 : 46,
                          active: widget.active,
                          hovered: _hovered,
                          pressed: _pressed,
                        ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.15,
                            color: cs.onSurface,
                          ),
                        ),
                        if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.25),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.showChevron) ...[
                    const SizedBox(width: 6),
                    AppIcon(Icons.chevron_right_rounded, size: 20, color: cs.onSurfaceVariant.withValues(alpha: 0.7)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
