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

class _MascotSettingBannerState extends State<MascotSettingBanner> {
  bool _pressed = false;
  bool _hovered = false;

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
                    width: 64,
                    height: 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                cs.primary.withValues(alpha: _hovered ? 0.28 : 0.18),
                                cs.primary.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                        AnimatedScale(
                          scale: _hovered ? 1.04 : 1.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              mascotAsset,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 56,
                                height: 56,
                                color: cs.primaryContainer,
                                child: Icon(Icons.library_music_rounded, color: cs.onPrimaryContainer),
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

/// Clean, refined Material 3 Expressive tonal icon badge (crisp native rounded icons
/// with subtle tonal depth and interaction-driven hover/press motion — no noisy idle loops).
class AnimatedSettingBadge extends StatelessWidget {
  const AnimatedSettingBadge({
    super.key,
    required this.art,
    this.tone = VisualCardTone.primary,
    this.size = 46,
    this.active = false,
    this.hovered = false,
    this.pressed = false,
  });

  final VisualCardArt art;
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
    final (toneContainer, onToneContainer, toneAccent) = switch (tone) {
      VisualCardTone.primary => (cs.primaryContainer, cs.onPrimaryContainer, cs.primary),
      VisualCardTone.secondary => (cs.secondaryContainer, cs.onSecondaryContainer, cs.secondary),
      VisualCardTone.tertiary => (cs.tertiaryContainer, cs.onTertiaryContainer, cs.tertiary),
    };

    final radius = pressed ? size * 0.28 : (hovered ? size * 0.42 : size * 0.34);
    final bgStart = Color.lerp(toneContainer, toneAccent, active || hovered ? 0.22 : 0.08)!;
    final bgEnd = Color.lerp(toneContainer, cs.surfaceContainerHighest, 0.24)!;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgStart, bgEnd],
        ),
        border: Border.all(
          color: (hovered ? toneAccent : onToneContainer).withValues(alpha: hovered ? 0.35 : 0.10),
          width: 0.85,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        _iconFor(art),
        size: size * 0.50,
        color: onToneContainer,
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
                    scale: _pressed ? 0.94 : (_hovered ? 1.04 : 1.0),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: AnimatedSettingBadge(
                      art: widget.art,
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

