import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/layout_prefs.dart';
import '../theme.dart';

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
        for (final (i, child) in children.indexed) ...[
          if (i > 0) SizedBox(height: spacing),
          child,
        ],
      ],
    );
  }
}

/// Featured Material You mascot card — pairs Riflay's illustrated mascot
/// (`plumPop.png` on dark themes, `creamMix.png` on light themes) with a softly
/// rotating M3 Expressive scalloped halo and tonal gradient surface.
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
  late final AnimationController _ambient;
  bool _pressed = false;
  bool _hovered = false;

  bool get _isRealApp => WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  void initState() {
    super.initState();
    _ambient = AnimationController(vsync: this, duration: const Duration(seconds: 9), value: 0.25);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.disableAnimationsOf(context);
    if (!_isRealApp || disable) {
      _ambient.stop();
      _ambient.value = 0.25;
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final text = theme.textTheme;
    final isLight = theme.brightness == Brightness.light;
    final mascotAsset = isLight ? 'assets/icon/launcher/creamMix.png' : 'assets/icon/launcher/plumPop.png';

    final radius = LayoutPrefs.radius(_pressed ? 20 : 28);
    final borderRadius = BorderRadius.circular(radius);

    final startColor = AppColors.glass
        ? Color.lerp(cs.primaryContainer, cs.primary, _hovered ? 0.26 : 0.14)!.withValues(alpha: 0.44)
        : Color.lerp(cs.surfaceContainerHigh, cs.primaryContainer, _hovered ? 0.64 : 0.52)!;
    final endColor = AppColors.glass
        ? Color.lerp(cs.tertiaryContainer, cs.secondaryContainer, _hovered ? 0.35 : 0.5)!.withValues(alpha: 0.38)
        : Color.lerp(cs.surfaceContainerHigh, cs.tertiaryContainer, _hovered ? 0.54 : 0.42)!;

    return AnimatedScale(
      scale: _pressed ? 0.982 : 1.0,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [startColor, endColor],
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: borderRadius,
            splashColor: cs.primary.withValues(alpha: 0.14),
            highlightColor: cs.primaryContainer.withValues(alpha: 0.22),
            onHover: (v) {
              if (_hovered != v) setState(() => _hovered = v);
            },
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 18, 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: _ambient,
                            builder: (context, _) => CustomPaint(
                              size: const Size(72, 72),
                              painter: _MascotHaloPainter(
                                t: _ambient.value,
                                color: cs.primary.withValues(alpha: 0.26),
                              ),
                            ),
                          ),
                        ),
                        AnimatedScale(
                          scale: _hovered ? 1.05 : 1.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutBack,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(
                              mascotAsset,
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 58,
                                height: 58,
                                color: cs.primaryContainer,
                                child: Icon(Icons.auto_awesome_rounded, color: cs.onPrimaryContainer),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: ShapeDecoration(
                            color: cs.primaryContainer,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            widget.badge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: cs.onPrimaryContainer,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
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
                  const SizedBox(width: 10),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.surface.withValues(alpha: 0.55),
                    ),
                    child: Icon(Icons.arrow_forward_rounded, size: 18, color: cs.onSurface),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MascotHaloPainter extends CustomPainter {
  const _MascotHaloPainter({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.46;
    final path = Path();
    const steps = 80;
    const lobes = 10;
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * math.pi * 2;
      final r = radius * (1 + 0.07 * math.cos(lobes * a));
      final x = c.dx + math.cos(a + t * math.pi * 2) * r;
      final y = c.dy + math.sin(a + t * math.pi * 2) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MascotHaloPainter old) => old.t != t || old.color != color;
}

/// Material You "Suggested settings" quick-jump card (soft rounded container with
/// animated leading badges and subtle breadcrumb trails).
class SuggestedSettingsCard extends StatelessWidget {
  const SuggestedSettingsCard({
    super.key,
    required this.heading,
    required this.items,
  });

  final String heading;
  final List<SuggestedSettingItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bg = AppColors.glass
        ? Color.lerp(cs.surfaceContainerHigh, cs.primaryContainer, 0.20)!.withValues(alpha: 0.42)
        : cs.surfaceContainerLow;
    final radius = BorderRadius.circular(LayoutPrefs.radius(26));

    return Material(
      color: bg,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
              child: Text(
                heading,
                style: text.labelMedium?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            for (final (i, item) in items.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 72,
                  endIndent: 18,
                  color: cs.outlineVariant.withValues(alpha: 0.22),
                ),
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
                              style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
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

/// Standalone animated Material You tonal badge (used in [VisualSettingCard] and [SuggestedSettingsCard]).
class AnimatedSettingBadge extends StatefulWidget {
  const AnimatedSettingBadge({
    super.key,
    required this.art,
    this.tone = VisualCardTone.primary,
    this.size = 46,
    this.active = false,
  });

  final VisualCardArt art;
  final VisualCardTone tone;
  final double size;
  final bool active;

  @override
  State<AnimatedSettingBadge> createState() => _AnimatedSettingBadgeState();
}

class _AnimatedSettingBadgeState extends State<AnimatedSettingBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _ambient;

  bool get _isRealApp => WidgetsBinding.instance is WidgetsFlutterBinding;

  @override
  void initState() {
    super.initState();
    _ambient = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 3600 + (widget.art.index % 4) * 450),
      value: (widget.art.index * 0.17) % 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AnimatedSettingBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.art != widget.art) {
      _ambient.duration = Duration(milliseconds: 3600 + (widget.art.index % 4) * 450);
    }
    _sync();
  }

  void _sync() {
    final disable = MediaQuery.disableAnimationsOf(context);
    if (!_isRealApp || disable) {
      _ambient.stop();
      _ambient.value = 0.28;
      return;
    }
    if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (toneContainer, onToneContainer, toneAccent) = switch (widget.tone) {
      VisualCardTone.primary => (cs.primaryContainer, cs.onPrimaryContainer, cs.primary),
      VisualCardTone.secondary => (cs.secondaryContainer, cs.onSecondaryContainer, cs.secondary),
      VisualCardTone.tertiary => (cs.tertiaryContainer, cs.onTertiaryContainer, cs.tertiary),
    };
    return SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ambient,
          builder: (context, _) => CustomPaint(
            painter: _M3ExpressiveArtPainter(
              art: widget.art,
              t: _ambient.value,
              container: toneContainer,
              onContainer: onToneContainer,
              accent: toneAccent,
              secondary: cs.secondary,
              tertiary: cs.tertiary,
              surface: cs.surface,
              active: widget.active,
            ),
          ),
        ),
      ),
    );
  }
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

  (Color container, Color onContainer, Color accent) _toneColors(ColorScheme cs) => switch (widget.tone) {
    VisualCardTone.primary => (cs.primaryContainer, cs.onPrimaryContainer, cs.primary),
    VisualCardTone.secondary => (cs.secondaryContainer, cs.onSecondaryContainer, cs.secondary),
    VisualCardTone.tertiary => (cs.tertiaryContainer, cs.onTertiaryContainer, cs.tertiary),
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (toneContainer, onToneContainer, toneAccent) = _toneColors(cs);

    final baseRadius = LayoutPrefs.radius(widget.compact ? 22 : 24);
    final radius = _pressed ? LayoutPrefs.radius(16) : baseRadius;
    final borderRadius = BorderRadius.circular(radius);

    // Pure Material You tonal surface — luminous translucent tint in Glass/Rails mode,
    // crisp tonal container in solid mode.
    final bgColor = AppColors.glass
        ? Color.lerp(
            cs.surfaceContainerHigh,
            toneContainer,
            _hovered ? 0.36 : 0.22,
          )!.withValues(alpha: _hovered ? 0.52 : 0.40)
        : (_hovered ? Color.lerp(cs.surfaceContainerLow, toneContainer, 0.18)! : cs.surfaceContainerLow);

    final pillBg = widget.active
        ? toneContainer
        : Color.lerp(cs.surfaceContainerHighest, toneContainer, 0.22)!;
    final pillFg = widget.active ? onToneContainer : cs.onSurfaceVariant;

    return AnimatedScale(
      scale: _pressed ? 0.984 : 1.0,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(color: bgColor, borderRadius: borderRadius),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: borderRadius,
            splashColor: toneAccent.withValues(alpha: 0.12),
            highlightColor: toneContainer.withValues(alpha: 0.18),
            onHover: (v) {
              if (_hovered != v) setState(() => _hovered = v);
            },
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            onTap: widget.onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: widget.compact ? 13 : 15,
              ),
              child: Row(
                children: [
                  AnimatedScale(
                    scale: _pressed ? 0.92 : (_hovered ? 1.08 : 1.0),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: AnimatedSettingBadge(
                      art: widget.art,
                      tone: widget.tone,
                      size: widget.compact ? 44 : 48,
                      active: widget.active,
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
                  if (widget.status.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 132),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: ShapeDecoration(color: pillBg, shape: const StadiumBorder()),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.active) ...[
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.only(right: 5),
                                decoration: BoxDecoration(shape: BoxShape.circle, color: toneAccent),
                              ),
                            ],
                            Flexible(
                              child: Text(
                                widget.status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: pillFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (widget.showChevron) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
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

/// Renders crisp Material 3 Expressive two-tone animated illustrations inside soft tonal shapes.
class _M3ExpressiveArtPainter extends CustomPainter {
  const _M3ExpressiveArtPainter({
    required this.art,
    required this.t,
    required this.container,
    required this.onContainer,
    required this.accent,
    required this.secondary,
    required this.tertiary,
    required this.surface,
    required this.active,
  });

  final VisualCardArt art;
  final double t;
  final Color container;
  final Color onContainer;
  final Color accent;
  final Color secondary;
  final Color tertiary;
  final Color surface;
  final bool active;

  double get _tau => math.pi * 2;

  Path _scallopPath(Offset c, double radius, {int lobes = 10, double depth = 0.08, double rotation = 0}) {
    final path = Path();
    const steps = 84;
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * _tau;
      final r = radius * (1 + depth * math.cos(lobes * a));
      final x = c.dx + math.cos(a + rotation) * r;
      final y = c.dy + math.sin(a + rotation) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  void _drawCircleBackdrop(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      math.min(size.width, size.height) * 0.48,
      Paint()..color = container,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final minDim = math.min(size.width, size.height);
    final u = minDim / 48.0; // normalized to 48px badge

    final phase = t * _tau;
    final accentPaint = Paint()..color = accent;
    final fgPaint = Paint()..color = onContainer;
    final fgStroke = Paint()
      ..color = onContainer
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (art) {
      case VisualCardArt.eqSliders:
        // Soft M3 circle + 3 dancing EQ bars
        _drawCircleBackdrop(canvas, size);
        const xs = [-7.5, 0.0, 7.5];
        const phases = [0.0, 2.0, 4.1];
        for (var i = 0; i < 3; i++) {
          final wave = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(phase * 1.4 + phases[i]));
          final h = 18 * u * wave;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(cx + xs[i] * u - 2.3 * u, cy + 9 * u - h, 4.6 * u, h),
              Radius.circular(2.3 * u),
            ),
            i == 1 ? accentPaint : fgPaint,
          );
        }

      case VisualCardArt.palette:
        // Slowly rotating Material 3 Expressive scalloped flower + 3 breathing dynamic swatches
        final scallop = _scallopPath(Offset(cx, cy), minDim * 0.48, lobes: 10, depth: 0.07, rotation: phase * 0.25);
        canvas.drawPath(scallop, Paint()..color = container);
        final swatches = [accent, secondary, tertiary];
        for (var i = 0; i < 3; i++) {
          final a = phase * 0.55 + i * (_tau / 3) - math.pi / 2;
          final orbit = (7.2 + 0.9 * math.sin(phase + i)) * u;
          final r = (4.8 + 0.6 * math.sin(phase * 2 + i * 1.6)) * u;
          canvas.drawCircle(Offset(cx + math.cos(a) * orbit, cy + math.sin(a) * orbit), r, Paint()..color = swatches[i]);
        }
        canvas.drawCircle(Offset(cx, cy), 3.0 * u, Paint()..color = surface.withValues(alpha: 0.85));

      case VisualCardArt.downloads:
        // Soft circle + bobbing download arrow + animated progress tray
        _drawCircleBackdrop(canvas, size);
        final bob = math.sin(phase) * 2.2 * u;
        final ay = cy - 2 * u + bob;
        canvas.drawLine(Offset(cx, ay - 7.5 * u), Offset(cx, ay + 4 * u), fgStroke);
        final head = Path()
          ..moveTo(cx - 5.2 * u, ay - 0.5 * u)
          ..lineTo(cx, ay + 4.8 * u)
          ..lineTo(cx + 5.2 * u, ay - 0.5 * u);
        canvas.drawPath(head, fgStroke);
        final trayW = 18 * u;
        final trayY = cy + 9.5 * u;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, trayY), width: trayW, height: 3.6 * u),
            Radius.circular(1.8 * u),
          ),
          Paint()..color = onContainer.withValues(alpha: 0.22),
        );
        final fillFrac = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(phase - 0.8));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - trayW / 2, trayY - 1.8 * u, trayW * fillFrac, 3.6 * u),
            Radius.circular(1.8 * u),
          ),
          accentPaint,
        );

      case VisualCardArt.cloudSync:
        // Rotating soft scallop + floating cloud + orbiting sync dot
        final scallop = _scallopPath(Offset(cx, cy), minDim * 0.47, lobes: 8, depth: 0.06, rotation: -phase * 0.18);
        canvas.drawPath(scallop, Paint()..color = container);
        final floatY = math.sin(phase) * 1.6 * u;
        final cBaseY = cy + 4.5 * u + floatY;
        final cloud = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(cx - 10.5 * u, cBaseY - 4.8 * u, 21 * u, 9.2 * u),
              Radius.circular(4.6 * u),
            ),
          )
          ..addOval(Rect.fromCircle(center: Offset(cx - 3.5 * u, cBaseY - 5.5 * u), radius: 5.8 * u))
          ..addOval(Rect.fromCircle(center: Offset(cx + 4.6 * u, cBaseY - 3.5 * u), radius: 4.5 * u));
        canvas.drawPath(cloud, fgPaint);
        canvas.drawCircle(
          Offset(cx + math.cos(phase) * 13 * u, cy + math.sin(phase) * 10 * u),
          2.6 * u,
          accentPaint,
        );

      case VisualCardArt.fxOutline:
        // Expanding concentric acoustic ripples around a tonal spatial core
        _drawCircleBackdrop(canvas, size);
        for (var i = 0; i < 3; i++) {
          final p = (t + i / 3) % 1.0;
          final r = (5 + p * 13) * u;
          final alpha = (1.0 - p) * 0.6;
          canvas.drawCircle(
            Offset(cx, cy),
            r,
            Paint()
              ..color = accent.withValues(alpha: alpha)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.1 * u,
          );
        }
        canvas.drawCircle(Offset(cx, cy), 6.0 * u, fgPaint);
        canvas.drawCircle(Offset(cx, cy), 2.4 * u, Paint()..color = container);

      case VisualCardArt.soundwave:
        // 5 chunky M3 rounded pills dancing in a harmonic wave
        _drawCircleBackdrop(canvas, size);
        const count = 5;
        final spacing = 5.0 * u;
        final startX = cx - spacing * (count - 1) / 2;
        for (var i = 0; i < count; i++) {
          final wave = 0.5 + 0.5 * math.sin(phase * 1.5 + i * 0.9);
          final h = (5.5 + 15 * wave) * u;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(startX + i * spacing, cy), width: 3.3 * u, height: h),
              Radius.circular(1.65 * u),
            ),
            Paint()..color = i.isEven ? onContainer : accent,
          );
        }

      case VisualCardArt.crossfade:
        // Overlapping tonal ribbons with a gliding intersection bead
        _drawCircleBackdrop(canvas, size);
        final left = cx - 12 * u;
        final right = cx + 12 * u;
        final top = cy - 7.5 * u;
        final bot = cy + 7.5 * u;
        final shift = math.sin(phase) * 2.0 * u;
        final p1 = Path()
          ..moveTo(left, top + shift)
          ..cubicTo(cx, top + shift, cx, bot - shift, right, bot - shift);
        final p2 = Path()
          ..moveTo(left, bot - shift)
          ..cubicTo(cx, bot - shift, cx, top + shift, right, top + shift);
        canvas.drawPath(
          p1,
          Paint()
            ..color = onContainer.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6 * u
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawPath(
          p2,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6 * u
            ..strokeCap = StrokeCap.round,
        );
        final beadX = left + (right - left) * (0.5 + 0.35 * math.sin(phase));
        canvas.drawCircle(Offset(beadX, cy), 3.2 * u, fgPaint);

      case VisualCardArt.playerPhone:
        // Mini M3 card with breathing cover squircle & scrubbing progress pill
        _drawCircleBackdrop(canvas, size);
        final pulse = 1.0 + 0.06 * math.sin(phase);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy - 3 * u), width: 15 * u * pulse, height: 15 * u * pulse),
            Radius.circular(4.5 * u),
          ),
          accentPaint,
        );
        final barW = 18 * u;
        final barY = cy + 9.5 * u;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, barY), width: barW, height: 3.0 * u),
            Radius.circular(1.5 * u),
          ),
          Paint()..color = onContainer.withValues(alpha: 0.22),
        );
        final prog = 0.25 + 0.65 * (0.5 + 0.5 * math.sin(phase));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - barW / 2, barY - 1.5 * u, barW * prog, 3.0 * u),
            Radius.circular(1.5 * u),
          ),
          fgPaint,
        );

      case VisualCardArt.playback:
        // Rotating 8-lobe scalloped badge with pulsing play glyph
        final scallop = _scallopPath(Offset(cx, cy), minDim * 0.47, lobes: 8, depth: 0.08, rotation: phase * 0.3);
        canvas.drawPath(scallop, Paint()..color = container);
        final s = 1.0 + 0.08 * math.sin(phase * 2);
        canvas.save();
        canvas.translate(cx + 1.2 * u, cy);
        canvas.scale(s);
        final tri = Path()
          ..moveTo(-5.2 * u, -6.8 * u)
          ..lineTo(7.2 * u, 0)
          ..lineTo(-5.2 * u, 6.8 * u)
          ..close();
        canvas.drawPath(tri, fgPaint);
        canvas.drawPath(tri, fgStroke..strokeWidth = 2.4 * u);
        canvas.restore();

      case VisualCardArt.listenTogether:
        // Two gently breathing tonal avatars connected by a live sound arc
        _drawCircleBackdrop(canvas, size);
        final lift = math.sin(phase) * 1.4 * u;
        canvas.drawCircle(Offset(cx - 6 * u, cy + 1.5 * u - lift), 5.8 * u, accentPaint);
        canvas.drawCircle(Offset(cx + 6 * u, cy + 1.5 * u + lift), 5.8 * u, fgPaint);
        final arcAlpha = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(phase * 2));
        final arc = Path()
          ..moveTo(cx - 5.5 * u, cy - 8.5 * u)
          ..quadraticBezierTo(cx, cy - 13 * u, cx + 5.5 * u, cy - 8.5 * u);
        canvas.drawPath(
          arc,
          Paint()
            ..color = onContainer.withValues(alpha: arcAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 * u
            ..strokeCap = StrokeCap.round,
        );

      case VisualCardArt.connect:
        // Desktop + phone with travelling signal bead
        _drawCircleBackdrop(canvas, size);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx - 5.5 * u, cy - 1 * u), width: 12.5 * u, height: 10 * u),
            Radius.circular(2.8 * u),
          ),
          fgPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx + 7.5 * u, cy + 1.5 * u), width: 7.2 * u, height: 12.5 * u),
            Radius.circular(2.4 * u),
          ),
          accentPaint,
        );
        final pulse = (t * 1.5) % 1.0;
        final px = (cx - 3 * u) + pulse * 8.5 * u;
        canvas.drawCircle(
          Offset(px, cy - 8.5 * u),
          (2.0 + 1.1 * math.sin(pulse * math.pi)) * u,
          Paint()..color = onContainer.withValues(alpha: math.sin(pulse * math.pi)),
        );

      case VisualCardArt.androidAuto:
        // Gliding navigation chevron inside a soft circular badge
        _drawCircleBackdrop(canvas, size);
        final glide = math.sin(phase) * 1.8 * u;
        final nav = Path()
          ..moveTo(cx, cy - 9.5 * u + glide)
          ..lineTo(cx + 8.5 * u, cy + 8 * u + glide)
          ..lineTo(cx, cy + 4 * u + glide)
          ..lineTo(cx - 8.5 * u, cy + 8 * u + glide)
          ..close();
        canvas.drawPath(nav, accentPaint);

      case VisualCardArt.power:
        // Animated charging level inside a rounded battery
        _drawCircleBackdrop(canvas, size);
        final body = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy + 1.2 * u), width: 13 * u, height: 18.5 * u),
          Radius.circular(3.8 * u),
        );
        canvas.drawRRect(body, Paint()..color = onContainer.withValues(alpha: 0.22));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy - 9.6 * u), width: 6 * u, height: 2.6 * u),
            Radius.circular(1.3 * u),
          ),
          fgPaint,
        );
        final level = 0.35 + 0.55 * (0.5 + 0.5 * math.sin(phase));
        final fillH = 14 * u * level;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - 4.6 * u, cy + 8.2 * u - fillH, 9.2 * u, fillH),
            Radius.circular(2.4 * u),
          ),
          accentPaint,
        );

      case VisualCardArt.about:
        // Rotating expressive 6-lobe flower + clean 'i' mark
        final scallop = _scallopPath(Offset(cx, cy), minDim * 0.47, lobes: 6, depth: 0.09, rotation: phase * 0.22);
        canvas.drawPath(scallop, Paint()..color = container);
        canvas.drawCircle(Offset(cx, cy - 5.5 * u), 2.4 * u, accentPaint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy + 3.2 * u), width: 4.2 * u, height: 10.5 * u),
            Radius.circular(2.1 * u),
          ),
          fgPaint,
        );
    }
  }

  @override
  bool shouldRepaint(_M3ExpressiveArtPainter old) =>
      old.t != t ||
      old.art != art ||
      old.container != container ||
      old.onContainer != onContainer ||
      old.accent != accent ||
      old.active != active;
}
