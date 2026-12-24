import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listening_streak.dart';
import '../../services/play_history.dart';
import '../../services/ui_beat.dart';
import '../theme.dart';
import 'frosted.dart';
import 'smooth_scroll.dart';

/// How long the flame flickers each time it comes on screen, easing in and settling back at the end.
const _flameMs = 8400;

/// A flame's motion at [t] seconds: the tip stretching and swaying, never the same twice in a row (sums of
/// sines at unrelated rates), faded in and out so it starts and ends at rest.
@visibleForTesting
({double stretch, double sway, double glow}) streakFlameMotion(double t, {double phase = 0}) {
  final ms = t * 1000;
  final env = ms <= 0 || ms >= _flameMs ? 0.0 : math.sin(math.pi * ms / _flameMs).clamp(0.0, 1.0);
  final x = t + phase;
  final stretch = 0.07 * math.sin(x * 3.7) + 0.035 * math.sin(x * 9.3 + 1.1) + 0.02 * math.sin(x * 15.7 + 2.3);
  final sway = 0.6 * math.sin(x * 2.3 + 0.4) + 0.3 * math.sin(x * 5.9 + 1.7);
  return (stretch: env * stretch, sway: env * sway, glow: env * (0.5 + 0.5 * math.sin(x * 4.1 + 0.8)));
}

/// The flame of [tier]: the fire icon filled with the tier's colours and lit from behind. [dim] greys it (a tier
/// not reached yet, or no streak at all).
class StreakFlame extends StatefulWidget {
  const StreakFlame({super.key, required this.tier, this.size = 22, this.dim = false, this.flicker = false});

  final StreakTier tier;
  final double size;
  final bool dim;

  /// Breathes a little, as a flame does (only with full motion).
  final bool flicker;

  @override
  State<StreakFlame> createState() => _StreakFlameState();
}

class _StreakFlameState extends State<StreakFlame> with WidgetsBindingObserver {
  // Driven on the shared [UiBeat] (60 Hz aligned) instead of an unaligned display-rate Ticker
  // (which forced 240 full SwapChain presents/sec on 240 Hz laptops for a 24 px flame icon).
  final _t = ValueNotifier<double>(0);
  UiBeatListener? _beat;
  int _elapsedMs = 0;
  bool _burned = false;
  bool _hidden = false;
  bool _shown = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nowHidden = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (nowHidden == _hidden) return;
    _hidden = nowHidden;
    _update();
  }

  @override
  void didUpdateWidget(StreakFlame old) {
    super.didUpdateWidget(old);
    _update();
  }

  void _stopBeat() {
    _beat?.cancel();
    _beat = null;
  }

  void _update() {
    final moving = widget.flicker && !widget.dim && LayoutPrefs.moves && !_hidden && _shown;
    if (!moving) {
      _stopBeat();
      return;
    }
    if (_beat != null || _burned) return;
    _burned = true;
    _elapsedMs = 0;
    _beat = UiBeat.listen(UiBeat.period, (elapsed) {
      _elapsedMs += elapsed.inMilliseconds;
      if (_elapsedMs >= _flameMs) {
        _t.value = 0;
        _stopBeat();
        return;
      }
      _t.value = _elapsedMs / 1000;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopBeat();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final colors = widget.dim ? [AppColors.textMuted, AppColors.textMuted] : widget.tier.colors;
    Widget frame(
      ({double stretch, double sway, double glow}) m,
      ({double stretch, double sway, double glow}) c,
      double t,
    ) => SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!widget.dim)
            Opacity(
              opacity: (0.68 + 0.32 * m.glow).clamp(0.0, 1.0),
              child: SizedBox.square(
                dimension: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: colors[colors.length ~/ 2].withValues(alpha: 0.52),
                        blurRadius: size * 0.72,
                        spreadRadius: size * 0.04,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          CustomPaint(
            key: ValueKey(widget.dim ? 'streak-flame-dim' : 'streak-flame-lit'),
            size: Size.square(size),
            painter: _SculptedFlamePainter(
              colors: colors,
              dim: widget.dim,
              stretch: m.stretch,
              sway: m.sway,
              coreStretch: c.stretch,
              coreSway: c.sway,
              glow: m.glow,
              phase: t,
            ),
          ),
        ],
      ),
    );
    const still = (stretch: 0.0, sway: 0.0, glow: 0.0);
    if (!widget.flicker || widget.dim) return frame(still, still, 0);
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _t,
        builder: (context, t, _) => frame(streakFlameMotion(t), streakFlameMotion(t, phase: 1.9), t),
      ),
    );
  }
}

/// Sculpted multi-layer animated flame sprite: sweeping outer silhouette, independent dancing inner tongue,
/// bright teardrop heart, and rising ember sparks while flickering.
class _SculptedFlamePainter extends CustomPainter {
  const _SculptedFlamePainter({
    required this.colors,
    required this.dim,
    required this.stretch,
    required this.sway,
    required this.coreStretch,
    required this.coreSway,
    required this.glow,
    required this.phase,
  });

  final List<Color> colors;
  final bool dim;
  final double stretch;
  final double sway;
  final double coreStretch;
  final double coreSway;
  final double glow;
  final double phase;

  Path _flamePath(double w, double h, {required double tipSway, required double tipStretch}) {
    final tipX = w * (0.50 + tipSway * 0.11);
    final tipY = h * (0.06 - tipStretch * 0.14).clamp(0.0, 0.22);
    final sideTipX = w * (0.24 - tipSway * 0.05);
    final sideTipY = h * (0.37 - tipStretch * 0.08);
    return Path()
      // Rounded bottom base center
      ..moveTo(w * 0.50, h * 0.94)
      // Right outer belly sweeping up into the main S-curve tip
      ..cubicTo(w * 0.80, h * 0.94, w * 0.92, h * 0.68, w * 0.80, h * 0.42)
      ..cubicTo(w * 0.72, h * 0.26, w * 0.58, h * 0.18, tipX, tipY)
      // Main tip curving smoothly down-left into a graceful inner notch
      ..cubicTo(w * 0.44, h * 0.20, w * 0.36, h * 0.34, w * 0.39, h * 0.49)
      // Secondary left lick rising cleanly
      ..cubicTo(w * 0.33, h * 0.45, w * 0.29, h * 0.41, sideTipX, sideTipY)
      // Left outer belly curving back into the rounded base
      ..cubicTo(w * 0.10, h * 0.56, w * 0.15, h * 0.94, w * 0.50, h * 0.94)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outerPath = _flamePath(w, h, tipSway: sway, tipStretch: stretch);

    if (dim) {
      canvas.drawPath(outerPath, Paint()..color = colors.first.withValues(alpha: 0.72));
      return;
    }

    // 1. Outer sculpted flame body with tier gradient.
    final outerPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(Offset.zero & size);
    canvas.drawPath(outerPath, outerPaint);

    // 2. Luminous mid-inner flame tongue dancing on its own phase.
    final midRect = Rect.fromLTWH(w * 0.22, h * 0.30, w * 0.56, h * 0.64);
    final midPath = Path()
      ..moveTo(w * 0.50, h * 0.92)
      ..cubicTo(w * 0.70, h * 0.92, w * 0.76, h * 0.72, w * 0.67, h * 0.54)
      ..cubicTo(w * 0.61, h * 0.43, w * 0.55, h * 0.37, w * (0.49 + coreSway * 0.08), h * (0.31 - coreStretch * 0.12))
      ..cubicTo(w * 0.38, h * 0.44, w * 0.30, h * 0.66, w * 0.34, h * 0.80)
      ..cubicTo(w * 0.37, h * 0.88, w * 0.42, h * 0.92, w * 0.50, h * 0.92)
      ..close();
    final midColors = [
      Color.lerp(colors.first, Colors.white, 0.58)!,
      Color.lerp(colors[colors.length ~/ 2], Colors.white, 0.25)!,
    ];
    canvas.drawPath(
      midPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: midColors,
        ).createShader(midRect),
    );

    // 3. Hot white-tinted teardrop heart at the lower core.
    final heartPath = Path()
      ..moveTo(w * 0.50, h * 0.90)
      ..cubicTo(w * 0.61, h * 0.90, w * 0.64, h * 0.78, w * 0.57, h * 0.67)
      ..cubicTo(w * 0.54, h * 0.61, w * 0.51, h * 0.57, w * (0.50 + coreSway * 0.04), h * (0.54 - coreStretch * 0.06))
      ..cubicTo(w * 0.43, h * 0.63, w * 0.38, h * 0.78, w * 0.42, h * 0.86)
      ..cubicTo(w * 0.44, h * 0.89, w * 0.47, h * 0.90, w * 0.50, h * 0.90)
      ..close();
    canvas.drawPath(
      heartPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.96), Color.lerp(colors.first, Colors.white, 0.65)!],
        ).createShader(Rect.fromLTWH(w * 0.36, h * 0.52, w * 0.28, h * 0.38)),
    );

    // 4. Tiny rising ember sparks when actively flickering.
    if (phase > 0.01 && size.width >= 22) {
      for (var i = 0; i < 3; i++) {
        final life = ((phase * 0.55 + i * 0.33) % 1.0);
        final alpha = (math.sin(life * math.pi) * 0.9).clamp(0.0, 1.0);
        if (alpha <= 0.02) continue;
        final sx = w * (0.34 + i * 0.16) + math.sin(life * math.pi * 2 + i) * w * 0.07;
        final sy = h * (0.28 - life * 0.34);
        final sr = (w * (0.036 - life * 0.018)).clamp(0.8, 3.2);
        canvas.drawCircle(
          Offset(sx, sy),
          sr,
          Paint()..color = Color.lerp(colors.first, Colors.white, 0.65)!.withValues(alpha: alpha),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SculptedFlamePainter old) =>
      old.dim != dim ||
      old.stretch != stretch ||
      old.sway != sway ||
      old.coreStretch != coreStretch ||
      old.coreSway != coreSway ||
      old.glow != glow ||
      old.phase != phase ||
      old.colors != colors;
}

/// The streak on Home: the flame and the number of days; a tap tells more. Nothing while the history is off or
/// empty.
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, this.history});

  /// The history it counts; the app's own by default (tests pass theirs).
  final PlayHistory? history;

  @override
  Widget build(BuildContext context) {
    final h = history ?? PlayHistory.instance;
    return ListenableBuilder(
      listenable: h,
      builder: (context, _) {
        if (!h.enabled || h.isEmpty) return const SizedBox.shrink();
        final s = ListeningStreak.of(h);
        return Tooltip(
          message: tr.streakTooltip(s.current),
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: () => showStreak(context, history: h),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreakFlame(tier: s.tier, size: 24, dim: s.current == 0, flicker: s.today),
                  const SizedBox(width: 4),
                  Text(
                    '${s.current}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: s.current == 0 ? AppColors.textMuted : AppColors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The streak explained: how long, whether today counts yet, the longest, and the flames still to come.
Future<void> showStreak(BuildContext context, {PlayHistory? history}) {
  final h = history ?? PlayHistory.instance;
  return showAppSheet<void>(
    context: context,
    backgroundColor: AppColors.elevated,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (context) =>
        ListenableBuilder(listenable: h, builder: (context, _) => _StreakSheet(ListeningStreak.of(h))),
  );
}

String _flameName(StreakTier t) => switch (t) {
  StreakTier.red => tr.flameRed,
  StreakTier.gold => tr.flameGold,
  StreakTier.blue => tr.flameBlue,
  StreakTier.purple => tr.flamePurple,
  StreakTier.rainbow => tr.flameRainbow,
};

class _StreakSheet extends StatelessWidget {
  const _StreakSheet(this.s);

  final ListeningStreak s;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final next = s.tier.next;
    return SafeArea(
      child: SmoothWheel(
        builder: (_, wheel) => SingleChildScrollView(
          controller: wheel,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            children: [
              Text(tr.streakTitle, style: text.titleMedium?.copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              StreakFlame(tier: s.tier, size: 96, dim: s.current == 0, flicker: s.today),
              const SizedBox(height: 12),
              Text(
                tr.streakDays(s.current),
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.6),
              ),
              const SizedBox(height: 6),
              Text(
                s.current == 0
                    ? tr.streakStart
                    : s.today
                    ? tr.streakSafe
                    : tr.streakKeepGoing,
                textAlign: TextAlign.center,
                style: muted,
              ),
              if (s.longest > 0) ...[const SizedBox(height: 4), Text(tr.streakLongest(s.longest), style: muted)],
              const SizedBox(height: 24),
              // Every flame there is, the ones reached in colour, with the days each starts at.
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final t in StreakTier.values)
                    Column(
                      children: [
                        StreakFlame(tier: t, size: 34, dim: s.current < t.from || s.current == 0),
                        const SizedBox(height: 4),
                        Text(
                          '${t.from == 0 ? 1 : t.from}+',
                          style: text.labelMedium?.copyWith(
                            fontWeight: t == s.tier && s.current > 0 ? FontWeight.w900 : FontWeight.w600,
                            color: s.current >= t.from && s.current > 0 ? AppColors.textPrimary : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                next == null ? tr.streakTop : tr.streakToNext(s.toNext!, _flameName(next)),
                textAlign: TextAlign.center,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (next != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ((s.current - s.tier.from) / (next.from - s.tier.from)).clamp(0, 1).toDouble(),
                    minHeight: 6,
                    backgroundColor: AppColors.hover,
                    color: next.colors[1],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                tr.streakRule,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
