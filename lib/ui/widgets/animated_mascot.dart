import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/layout_prefs.dart';
import 'app_icon.dart';

/// Expression / pose frame for Riflay's animated mascot, usable in Settings and interactive onboarding tutorials.
enum MascotMood {
  /// Relaxed smiling idle pose (eyes open).
  idle('assets/icon/launcher/mascot_idle.png'),

  /// Happy curved-eye blink frame.
  blink('assets/icon/launcher/mascot_blink.png'),

  /// Cheerful waving greeting pose (open smile).
  wave('assets/icon/launcher/mascot_wave.png'),

  /// Guiding pose pointing cleanly to the side (ideal for tutorial callouts).
  point('assets/icon/launcher/mascot_point.png');

  const MascotMood(this.asset);
  final String asset;
}

/// Frame-by-frame animated transparent cutout of Riflay's mascot.
///
/// Plays natural periodic eye-blinks while [mood] is [MascotMood.idle] (pausing automatically when
/// [TickerMode] is disabled or Reduced Motion is on), and reacts to taps/pokes with a frame swap
/// (`idle → wave` or `point`), damped spring bounce, and floating musical note particles.
class AnimatedMascot extends StatefulWidget {
  const AnimatedMascot({
    super.key,
    this.size = 84,
    this.mood = MascotMood.idle,
    this.autoBlink = true,
    this.flipHorizontal = false,
    this.interactive = true,
    this.pointer = Offset.zero,
    this.hovered = false,
    this.onPoke,
  });

  final double size;
  final MascotMood mood;

  /// Periodically swaps to [MascotMood.blink] for 170ms while in [MascotMood.idle].
  final bool autoBlink;

  /// Mirrors the sprite horizontally (handy when pointing left in a tutorial).
  final bool flipHorizontal;

  /// Whether tapping the mascot directly triggers a wave + bounce + musical note burst.
  final bool interactive;

  /// Optional normalized pointer offset (`-1..1`) for subtle parallax & head tilt.
  final Offset pointer;
  final bool hovered;
  final VoidCallback? onPoke;

  @override
  State<AnimatedMascot> createState() => AnimatedMascotState();
}

class AnimatedMascotState extends State<AnimatedMascot> with SingleTickerProviderStateMixin {
  late final AnimationController _poke = AnimationController(
    vsync: this,
    duration: LayoutPrefs.dur(const Duration(milliseconds: 680)),
  );
  Timer? _blinkLoop;
  Timer? _blinkEnd;
  Timer? _reactionEnd;
  MascotMood? _overrideMood;
  bool _precached = false;

  MascotMood get _activeMood => _overrideMood ?? widget.mood;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final m in MascotMood.values) {
        unawaited(precacheImage(ResizeImage(AssetImage(m.asset), width: 256), context).catchError((_) {}));
      }
    }
    _syncBlink();
  }

  @override
  void didUpdateWidget(AnimatedMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood || oldWidget.autoBlink != widget.autoBlink) {
      _syncBlink();
    }
  }

  void _syncBlink() {
    _blinkLoop?.cancel();
    _blinkLoop = null;
    final enabled =
        widget.autoBlink && widget.mood == MascotMood.idle && LayoutPrefs.moves && TickerMode.valuesOf(context).enabled;
    if (!enabled) return;
    _blinkLoop = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (!mounted || _overrideMood != null) return;
      setState(() => _overrideMood = MascotMood.blink);
      _blinkEnd?.cancel();
      _blinkEnd = Timer(const Duration(milliseconds: 170), () {
        if (mounted && _overrideMood == MascotMood.blink) {
          setState(() => _overrideMood = null);
        }
      });
    });
  }

  /// Triggers a cheerful frame-swap reaction ([MascotMood.wave]) with spring bounce and musical notes.
  void poke({MascotMood reaction = MascotMood.wave}) {
    if (!LayoutPrefs.moves) return;
    HapticFeedback.lightImpact();
    _blinkEnd?.cancel();
    _reactionEnd?.cancel();
    setState(() => _overrideMood = reaction);
    _poke.forward(from: 0.0);
    _reactionEnd = Timer(const Duration(milliseconds: 780), () {
      if (mounted) setState(() => _overrideMood = null);
    });
    widget.onPoke?.call();
  }

  @override
  void dispose() {
    _blinkLoop?.cancel();
    _blinkEnd?.cancel();
    _reactionEnd?.cancel();
    _poke.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sprite = SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _poke,
        builder: (context, _) {
          final p = _poke.value;
          final bounce = p > 0 ? math.sin(p * math.pi * 2.5) * (1.0 - p) : 0.0;
          final scale = (widget.hovered ? 1.06 : 1.0) + bounce * 0.09;
          final tilt = widget.pointer.dx * 0.055 + bounce * 0.12;
          final dx = widget.pointer.dx * 3.5;
          final dy = widget.pointer.dy * 2.5 - bounce.abs() * 5.0;
          final img = Image.asset(
            _activeMood.asset,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            cacheWidth: 256,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Container(
              width: widget.size * 0.7,
              height: widget.size * 0.7,
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, shape: BoxShape.circle),
              child: AppIcon(Icons.library_music_rounded, color: cs.onSurface),
            ),
          );
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Transform.translate(
                offset: Offset(dx, dy),
                child: Transform.rotate(
                  angle: tilt,
                  alignment: Alignment.bottomCenter,
                  child: Transform.scale(
                    scaleX: widget.flipHorizontal ? -scale : scale,
                    scaleY: scale,
                    alignment: Alignment.bottomCenter,
                    child: img,
                  ),
                ),
              ),
              // Floating musical notes burst on poke (0 draw work at rest).
              if (p > 0.01 && p < 0.99)
                for (final (i, dir) in const [-1.0, 0.2, 1.0].indexed)
                  Positioned(
                    top: widget.size * 0.18 - p * (34 + i * 8),
                    left: widget.size * 0.42 + dir * (10 + p * 22),
                    child: Opacity(
                      opacity: math.sin(p * math.pi).clamp(0.0, 1.0),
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
      ),
    );

    if (!widget.interactive) return sprite;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: poke, child: sprite);
  }
}
