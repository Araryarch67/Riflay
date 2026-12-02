import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/listening_stats.dart';
import '../../../services/player_controller.dart';
import '../../../services/wrap.dart';
import 'wrap_look.dart';

/// Subtle animated floating ambient particles & drifting light rings behind Wrap slides.
class WrapAmbientParticles extends StatefulWidget {
  const WrapAmbientParticles({super.key, required this.color, required this.seed, this.active = true});

  final Color color;
  final int seed;
  final bool active;

  @override
  State<WrapAmbientParticles> createState() => _WrapAmbientParticlesState();
}

class _WrapAmbientParticlesState extends State<WrapAmbientParticles> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(WrapAmbientParticles old) {
    super.didUpdateWidget(old);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          painter: _ParticlesPainter(
            phase: _ctrl.value,
            color: widget.color,
            seed: widget.seed,
          ),
        ),
      ),
    );
  }
}

class _ParticlesPainter extends CustomPainter {
  const _ParticlesPainter({required this.phase, required this.color, required this.seed});

  final double phase;
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(seed * 97 + 13);
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 18; i++) {
      final bx = rng.nextDouble();
      final by = rng.nextDouble();
      final r = 1.6 + rng.nextDouble() * 3.8;
      final speed = 0.6 + rng.nextDouble() * 0.9;
      final drift = math.sin((phase * 2 * math.pi * speed) + i * 1.1) * 0.04;
      final y = (by - phase * speed * 0.35) % 1.0;
      final x = (bx + drift) % 1.0;
      final twinkle = 0.25 + 0.55 * (0.5 + 0.5 * math.sin(phase * 4 * math.pi + i * 0.9));
      paint.color = color.withValues(alpha: (0.28 * twinkle).clamp(0.05, 0.35));
      canvas.drawCircle(Offset(x * size.width, y * size.height), r, paint);
    }
  }

  @override
  bool shouldRepaint(_ParticlesPainter old) => old.phase != phase || old.color != color || old.seed != seed;
}

/// Interactive Top Genres slide: animated glowing bars + tap any genre to inspect its plays & hours.
class WrapGenresCard extends StatefulWidget {
  const WrapGenresCard({super.key, required this.genres, required this.monthLabel});

  final List<WrapGenre> genres;
  final String monthLabel;

  @override
  State<WrapGenresCard> createState() => _WrapGenresCardState();
}

class _WrapGenresCardState extends State<WrapGenresCard> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..forward();

  int _selected = 0;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  static const _barPalette = [
    Color(0xFFFF4081),
    Color(0xFF7C4DFF),
    Color(0xFF00E5FF),
    Color(0xFFFFAB40),
    Color(0xFF00E676),
  ];

  @override
  Widget build(BuildContext context) {
    final look = WrapLook.maybeOf(context);
    final ink = look?.ink ?? Colors.white;
    final muted = look?.muted ?? Colors.white70;
    final accent = look?.accent ?? Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final genres = widget.genres;
    if (genres.isEmpty) return const SizedBox.shrink();
    final sel = genres[_selected.clamp(0, genres.length - 1)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'YOUR TOP GENRES',
          style: text.labelMedium?.copyWith(
            color: accent,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          genres.first.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: (look?.headline(text.displaySmall!) ?? text.displaySmall)?.copyWith(
            fontSize: 32,
            height: 1.05,
            color: ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Tap a genre to inspect your ${widget.monthLabel} mix',
          style: text.bodySmall?.copyWith(color: muted),
        ),
        const SizedBox(height: 18),
        Expanded(
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              final maxShare = genres.first.share.clamp(0.05, 1.0);
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < genres.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _GenreBarRow(
                      rank: i + 1,
                      genre: genres[i],
                      fraction: (genres[i].share / maxShare).clamp(0.12, 1.0),
                      progress: Curves.easeOutCubic.transform(
                        ((_anim.value - i * 0.1) / 0.6).clamp(0.0, 1.0),
                      ),
                      color: _barPalette[i % _barPalette.length],
                      selected: i == _selected,
                      ink: ink,
                      muted: muted,
                      onTap: () => setState(() => _selected = i),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Container(
            key: ValueKey(sel.name),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _barPalette[_selected % _barPalette.length].withValues(alpha: 0.55)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${sel.plays} plays · ${formatListened(sel.listened)}',
                        style: text.labelSmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${(sel.share * 100).round()}%',
                  style: text.titleLarge?.copyWith(
                    color: _barPalette[_selected % _barPalette.length],
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GenreBarRow extends StatelessWidget {
  const _GenreBarRow({
    required this.rank,
    required this.genre,
    required this.fraction,
    required this.progress,
    required this.color,
    required this.selected,
    required this.ink,
    required this.muted,
    required this.onTap,
  });

  final int rank;
  final WrapGenre genre;
  final double fraction;
  final double progress;
  final Color color;
  final bool selected;
  final Color ink;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.18) : ink.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color.withValues(alpha: 0.7) : Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '#$rank',
                  style: text.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w900),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    genre.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${(genre.share * 100).round()}%',
                  style: text.labelMedium?.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, box) => Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 7,
                  width: math.max(8.0, box.maxWidth * fraction * progress),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.55)]),
                    boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 8)],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Spotify-style Listening Age card with dramatic odometer count-up & interactive breakdown toggle.
class WrapListeningAgeCard extends StatefulWidget {
  const WrapListeningAgeCard({super.key, required this.age});

  final WrapListeningAge age;

  @override
  State<WrapListeningAgeCard> createState() => _WrapListeningAgeCardState();
}

class _WrapListeningAgeCardState extends State<WrapListeningAgeCard> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  bool _expanded = false;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = WrapLook.maybeOf(context);
    final ink = look?.ink ?? Colors.white;
    final muted = look?.muted ?? Colors.white70;
    final accent = look?.accent ?? Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'YOUR LISTENING AGE',
          style: text.labelMedium?.copyWith(
            color: accent,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.8,
          ),
        ),
        const SizedBox(height: 18),
        AnimatedBuilder(
          animation: _anim,
          builder: (context, _) {
            final t = Curves.easeOutExpo.transform(_anim.value);
            final displayAge = (12 + (widget.age.age - 12) * t).round();
            return Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 176,
                  height: 176,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [accent.withValues(alpha: 0.42), accent.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
                Container(
                  width: 146,
                  height: 146,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ink.withValues(alpha: 0.08),
                    border: Border.all(color: accent.withValues(alpha: 0.75), width: 2.5),
                    boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.35), blurRadius: 28)],
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$displayAge',
                        style: (look?.headline(text.displayLarge!) ?? text.displayLarge)?.copyWith(
                          fontSize: 64,
                          height: 1.0,
                          color: ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        'YEARS OLD',
                        style: text.labelSmall?.copyWith(
                          color: muted,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: accent.withValues(alpha: 0.6)),
          ),
          child: Text(
            widget.age.era,
            style: text.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 16),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: _expanded ? 0.14 : 0.07),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ink.withValues(alpha: 0.14)),
            ),
            child: Column(
              children: [
                Text(
                  widget.age.tagline,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: ink.withValues(alpha: 0.9), height: 1.35),
                ),
                const SizedBox(height: 6),
                Text(
                  _expanded
                      ? 'Calculated from your genre era mix, track discovery rate & peak listening hours.'
                      : 'Tap to see how we guessed it',
                  textAlign: TextAlign.center,
                  style: text.labelSmall?.copyWith(color: accent, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Spotify-style Audio Aura + Personality + Interactive 24-Hour Listening Clock card.
class WrapAuraClockCard extends StatefulWidget {
  const WrapAuraClockCard({super.key, required this.personality});

  final WrapPersonality personality;

  @override
  State<WrapAuraClockCard> createState() => _WrapAuraClockCardState();
}

class _WrapAuraClockCardState extends State<WrapAuraClockCard> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  bool _pulseStarted = false;

  late int _selectedHour = widget.personality.peakHour;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pulseStarted) return;
    _pulseStarted = true;
    final hasPlayer = context.getInheritedWidgetOfExactType<PlayerScope>() != null;
    if (hasPlayer) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.forward();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  static String _hourLabel(int h) {
    final n = h % 24;
    if (n == 0) return '12 AM';
    if (n < 12) return '$n AM';
    if (n == 12) return '12 PM';
    return '${n - 12} PM';
  }

  @override
  Widget build(BuildContext context) {
    final look = WrapLook.maybeOf(context);
    final ink = look?.ink ?? Colors.white;
    final muted = look?.muted ?? Colors.white70;
    final text = Theme.of(context).textTheme;
    final p = widget.personality;
    final c1 = Color(p.auraColors.first);
    final c2 = Color(p.auraColors.last);
    final maxSec = p.hourlySeconds.fold<int>(1, math.max);
    final selSec = p.hourlySeconds[_selectedHour.clamp(0, 23)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'YOUR AUDIO AURA',
          style: text.labelMedium?.copyWith(color: c2, fontWeight: FontWeight.w800, letterSpacing: 1.8),
        ),
        const SizedBox(height: 12),
        // Breathing glowing Audio Aura orb
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) {
            final scale = 0.94 + 0.10 * Curves.easeInOutSine.transform(_pulse.value);
            return Transform.scale(
              scale: scale,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [c2, c1, c1.withValues(alpha: 0.0)],
                    stops: const [0.15, 0.58, 1.0],
                  ),
                  boxShadow: [
                    BoxShadow(color: c1.withValues(alpha: 0.55), blurRadius: 34, spreadRadius: 4),
                    BoxShadow(color: c2.withValues(alpha: 0.35), blurRadius: 20),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Text(
          p.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: (look?.headline(text.headlineSmall!) ?? text.headlineSmall)?.copyWith(
            fontSize: 26,
            height: 1.08,
            color: ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          p.subtitle,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: muted, height: 1.35),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final trait in p.traits)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c2.withValues(alpha: 0.45)),
                ),
                child: Text(trait, style: text.labelSmall?.copyWith(color: ink, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        const Spacer(),
        // Interactive 24-hour listening clock bars
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '24H CLOCK · TAP BAR',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(color: muted, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_hourLabel(_selectedHour)} · ${formatListened(Duration(seconds: selSec))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(color: c2, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 52,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var h = 0; h < 24; h++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _selectedHour = h),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1.2),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                height: 6 + 44 * (p.hourlySeconds[h] / maxSec),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: h == _selectedHour
                                      ? c2
                                      : h == p.peakHour
                                      ? c1
                                      : ink.withValues(alpha: 0.28),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
