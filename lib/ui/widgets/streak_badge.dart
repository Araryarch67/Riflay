import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/listening_streak.dart';
import '../../services/play_history.dart';
import '../../services/ui_beat.dart';
import '../theme.dart';
import 'frosted.dart';
import 'app_icon.dart';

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

  /// Stretched up and narrowed by as much (a flame keeps its body), the tip leaning with [sway] from a still base.
  static Matrix4 _flameMatrix(double stretch, double sway, double size) => Matrix4.identity()
    ..translateByDouble(size / 2, size, 0, 1)
    ..multiply(Matrix4.skewX(-0.09 * sway))
    ..scaleByDouble(1 - stretch * 0.5, 1 + stretch, 1, 1)
    ..translateByDouble(-size / 2, -size, 0, 1);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopBeat();
    _t.dispose();
    super.dispose();
  }

  Widget _flame(List<Color> colors, double size) => ShaderMask(
    blendMode: BlendMode.srcIn,
    // The tip is the lightest colour, the base the deepest.
    shaderCallback: (r) =>
        LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(r),
    child: AppIcon(Icons.local_fire_department_rounded, size: size, color: Colors.white),
  );

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final colors = widget.dim ? [AppColors.textMuted, AppColors.textMuted] : widget.tier.colors;
    // Each part in its own GPU texture: the motion only moves and fades them, nothing is painted again.
    final glow = RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: colors[colors.length ~/ 2].withValues(alpha: 0.55), blurRadius: size * 0.8)],
          ),
        ),
      ),
    );
    final outer = RepaintBoundary(child: _flame(colors, size));
    // The hot core: a smaller, paler flame low in the body.
    final coreSize = size * 0.5;
    final core = RepaintBoundary(
      child: _flame([
        Color.lerp(colors.first, Colors.white, 0.75)!,
        Color.lerp(colors.first, Colors.white, 0.3)!,
      ], coreSize),
    );
    final coreAt = Offset((size - coreSize) / 2, size - coreSize - size * 0.06);
    Widget frame(({double stretch, double sway, double glow}) m, ({double stretch, double sway, double glow}) c) =>
        SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (!widget.dim) Opacity(opacity: (0.75 + 0.25 * m.glow).clamp(0.0, 1.0), child: glow),
              Transform(transform: _flameMatrix(m.stretch, m.sway, size), child: outer),
              if (!widget.dim)
                Positioned(
                  left: coreAt.dx,
                  top: coreAt.dy,
                  child: Transform(transform: _flameMatrix(c.stretch * 1.6, c.sway * 0.7, coreSize), child: core),
                ),
            ],
          ),
        );
    const still = (stretch: 0.0, sway: 0.0, glow: 0.0);
    if (!widget.flicker || widget.dim) return frame(still, still);
    return RepaintBoundary(
      child: ValueListenableBuilder<double>(
        valueListenable: _t,
        builder: (context, t, _) => frame(streakFlameMotion(t), streakFlameMotion(t, phase: 1.9)),
      ),
    );
  }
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
      child: SingleChildScrollView(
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
    );
  }
}
