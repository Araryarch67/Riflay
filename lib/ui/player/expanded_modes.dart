import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/track.dart';
import '../../services/audio_analysis.dart';
import '../../services/audio_engine.dart';
import '../../services/audio_lab.dart';
import '../../services/auto_eq.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../../services/visualizer_levels.dart';
import '../pages/audio_lab_page.dart';
import '../pages/lyrics_page.dart';
import '../theme.dart';
import '../widgets/audio_reactive_view.dart';
import '../widgets/controls.dart';
import '../widgets/menus.dart';
import '../widgets/signal_path.dart';
import '../widgets/stats_for_nerds.dart';
import 'desktop_card_deck.dart';
import 'kinetic_lyrics_mode.dart';
import '../widgets/app_icon.dart';

/// What the desktop's expanded player shows: the cover (with lyrics or the equalizer beside it), or one of the
/// other modes filling the whole space.
enum ExpandedMode {
  cover(Icons.album_outlined),
  deck(Icons.view_carousel_rounded),
  kinetic(Icons.animation_rounded),
  lyrics(Icons.lyrics_outlined),
  vinyl(Icons.album_rounded),
  visualizer(Icons.graphic_eq_rounded),
  ambient(Icons.schedule_rounded),
  hifi(Icons.tune_rounded),
  queue(Icons.queue_music_rounded);

  const ExpandedMode(this.icon);

  final IconData icon;

  String get label => switch (this) {
    cover => tr.modeCover,
    deck => 'Card Deck',
    kinetic => 'Motion Lyrics',
    lyrics => tr.lyrics,
    vinyl => tr.modeVinyl,
    visualizer => tr.visualizer,
    ambient => tr.modeAmbient,
    hifi => tr.modeHifi,
    queue => tr.upNext,
  };
}

/// The expanded player's mode, kept between runs.
final expandedMode = _ModeNotifier();

class _ModeNotifier extends ValueNotifier<ExpandedMode> {
  _ModeNotifier() : super(ExpandedMode.cover) {
    unawaited(_load());
  }

  static const _key = 'player.expandedMode';

  Future<void> _load() async {
    try {
      final saved = ExpandedMode.values.asNameMap()[(await SharedPreferences.getInstance()).getString(_key)];
      if (saved != null) value = saved;
    } catch (_) {
      // No saved settings (tests): the cover.
    }
  }

  @override
  set value(ExpandedMode mode) {
    if (mode == super.value) return;
    super.value = mode;
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_key, mode.name)).catchError((_) => true));
  }
}

/// The mode picker: the mode's icon, a menu of the modes with their keys (1-7).
class ExpandedModeButton extends StatelessWidget {
  const ExpandedModeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: expandedMode,
      builder: (context, mode, _) => MenuAnchor(
        alignmentOffset: const Offset(0, 6),
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppColors.menu),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(menuShape),
          elevation: const WidgetStatePropertyAll(12),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
        ),
        menuChildren: [
          for (final (i, m) in ExpandedMode.values.indexed)
            MenuItemButton(
              onPressed: () => expandedMode.value = m,
              style: MenuItemButton.styleFrom(
                minimumSize: const Size(220, 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                foregroundColor: m == mode ? AppColors.accent : AppColors.textPrimary,
              ),
              leadingIcon: AppIcon(m.icon, size: 20, color: m == mode ? AppColors.accent : AppColors.textSecondary),
              trailingIcon: Text('${i + 1}', style: text.labelMedium?.copyWith(color: AppColors.textMuted)),
              child: Text(
                m.label,
                style: text.bodyMedium?.copyWith(fontWeight: m == mode ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
        ],
        builder: (context, controller, _) => IconButton(
          tooltip: '${tr.expandedMode}: ${mode.label}',
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: AppIcon(mode.icon),
        ),
      ),
    );
  }
}

/// [mode]'s page for [track] (the cover mode is the expanded player's own).
Widget expandedModeView(ExpandedMode mode, Track track, {required Color accent}) => switch (mode) {
  ExpandedMode.cover => const SizedBox.shrink(),
  ExpandedMode.deck => DesktopCardDeckMode(track: track, accent: accent),
  ExpandedMode.kinetic => KineticLyricsMode(track: track, accent: accent),
  ExpandedMode.lyrics => _LyricsMode(track: track),
  ExpandedMode.vinyl => _VinylMode(track: track),
  ExpandedMode.visualizer => _VisualizerMode(track: track, accent: accent),
  ExpandedMode.ambient => _AmbientMode(track: track),
  ExpandedMode.hifi => _HifiMode(track: track, accent: accent),
  ExpandedMode.queue => const _QueueMode(),
};

/// The song in one line: its cover, title and artist.
class _SongLine extends StatelessWidget {
  const _SongLine({required this.track, this.size = 56, this.center = false});

  final Track track;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: center ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Artwork(track: track, size: size, radius: size / 6),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Lyrics ------------------------------------------------------------------------------------------------------------

/// The lyrics across the whole space, the song in a line above them.
class _LyricsMode extends StatelessWidget {
  const _LyricsMode({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 8, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _SongLine(track: track)),
            LyricsExtrasButtons(key: ValueKey(track.id), track: track),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: LyricsView(track: track),
            ),
          ),
        ),
      ],
    ),
  );
}

// Vinyl -------------------------------------------------------------------------------------------------------------

/// The vinyl mode: the deck, the song under it.
class _VinylMode extends StatelessWidget {
  const _VinylMode({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = math.min(box.maxHeight - 110, box.maxWidth * 0.55).clamp(160.0, 760.0);
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VinylDeck(track: track, size: side),
            const SizedBox(height: 28),
            SizedBox(
              width: side * 1.2,
              child: _SongLine(track: track, center: true),
            ),
          ],
        ),
      );
    },
  );
}

/// A record turning at 33⅓ while the song plays, its cover the label, the tone arm down on it; paused, it slows to
/// a stop and the arm lifts off. [size] is the record's; the arm takes a fifth more beside it. The desktop's vinyl
/// mode, and the phone player's Vinyl cover.
class VinylDeck extends StatefulWidget {
  const VinylDeck({super.key, required this.track, required this.size, this.modern = false});

  final Track? track;
  final double size;

  /// Modern editorial disc: larger glossy album-art label and no built-in classic S-arm (the caller positions
  /// the modern tonearm separately at the screen corner).
  final bool modern;

  /// How much wider than [size] the deck is, with its arm.
  static const armRoom = 1.2;

  @override
  State<VinylDeck> createState() => _VinylDeckState();
}

class _VinylDeckState extends State<VinylDeck> with WidgetsBindingObserver {
  // 33⅓ turns a minute (1 turn every 1800 ms), driven on shared [UiBeat] at smooth 60 Hz
  // instead of a raw 240 Hz display-rate Ticker.
  static const _turnMs = 1800.0;
  static const _coastMs = 700.0;

  final _turns = ValueNotifier<double>(0.0);
  UiBeatListener? _beat;
  bool _hidden = false;
  bool _shown = true;
  bool _wantPlaying = false;
  double _coastRemainingMs = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _syncBeat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nowHidden = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (nowHidden == _hidden) return;
    _hidden = nowHidden;
    _syncBeat();
  }

  void _stopBeat() {
    _beat?.cancel();
    _beat = null;
  }

  void _syncBeat() {
    final active = LayoutPrefs.moves && !_hidden && _shown && (_wantPlaying || _coastRemainingMs > 0);
    if (!active) {
      _stopBeat();
      return;
    }
    _beat ??= UiBeat.listen(UiBeat.period, (elapsed) {
      final dt = elapsed.inMicroseconds / 1000.0;
      if (_wantPlaying) {
        _coastRemainingMs = 0.0;
        _turns.value = (_turns.value + dt / _turnMs) % 1.0;
      } else if (_coastRemainingMs > 0) {
        // Ease-out platter coast to a gentle stop when paused.
        final frac = (_coastRemainingMs / _coastMs).clamp(0.0, 1.0);
        _turns.value = (_turns.value + (dt / _turnMs) * frac * frac) % 1.0;
        _coastRemainingMs = math.max(0.0, _coastRemainingMs - dt);
        if (_coastRemainingMs <= 0) _stopBeat();
      } else {
        _stopBeat();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopBeat();
    _turns.dispose();
    super.dispose();
  }

  void _follow(bool playing) {
    final wasPlaying = _wantPlaying;
    _wantPlaying = playing;
    if (!playing && wasPlaying && LayoutPrefs.moves && !_hidden && _shown) {
      _coastRemainingMs = _coastMs;
    } else if (playing) {
      _coastRemainingMs = 0.0;
    }
    _syncBeat();
  }

  @override
  Widget build(BuildContext context) => PlayerSelect<bool>(
    select: (c) => c.showsPlaying,
    builder: (context, playing, _) {
      _follow(playing);
      final side = widget.size;
      if (widget.modern) {
        return SizedBox.square(
          dimension: side,
          child: RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _turns,
              builder: (_, turns, child) => Transform.rotate(angle: turns * 2 * math.pi, child: child),
              child: RepaintBoundary(child: _Record(track: widget.track, modern: true)),
            ),
          ),
        );
      }
      return SizedBox(
        width: side * VinylDeck.armRoom,
        height: side,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: side,
              height: side,
              child: RepaintBoundary(
                child: ValueListenableBuilder<double>(
                  valueListenable: _turns,
                  builder: (_, turns, child) => Transform.rotate(angle: turns * 2 * math.pi, child: child),
                  child: RepaintBoundary(child: _Record(track: widget.track)),
                ),
              ),
            ),
            // The arm, pivoting at its top: on the record while it plays, lifted off beside it paused.
            Positioned(
              left: side * 0.86,
              top: side * 0.02,
              width: side * 0.3,
              height: side * 0.8,
              child: AnimatedRotation(
                turns: playing ? 0.035 : -0.02,
                alignment: const Alignment(0.28, -0.72),
                duration: LayoutPrefs.dur(const Duration(milliseconds: 600)),
                curve: Curves.easeInOutCubic,
                child: const CustomPaint(painter: _ArmPainter()),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Record extends StatelessWidget {
  const _Record({required this.track, this.modern = false});

  final Track? track;
  final bool modern;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final d = box.maxWidth;
      final labelSize = d * (modern ? 0.54 : 0.44);
      return Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0xAA000000), blurRadius: 44, offset: Offset(0, 18))],
            ),
            child: SizedBox.square(
              dimension: d,
              child: CustomPaint(painter: _GroovesPainter(modern: modern)),
            ),
          ),
          ClipOval(
            child: SizedBox.square(
              dimension: labelSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(track: track, size: labelSize, radius: 0, keepsGrain: true),
                  if (modern)
                    // Subtle glossy dome sheen across the circular center art, like a modern acrylic vinyl label.
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: const Alignment(-0.28, -0.34),
                            radius: 0.92,
                            colors: [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.white.withValues(alpha: 0.04),
                              Colors.black.withValues(alpha: 0.14),
                            ],
                            stops: const [0.0, 0.52, 1.0],
                          ),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1.2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!modern)
            // Machined steel center spindle with subtle shadow rim.
            Container(
              width: d * 0.032,
              height: d * 0.032,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  center: Alignment(-0.3, -0.35),
                  colors: [Color(0xFFF3F5F8), Color(0xFF9EA4AE), Color(0xFF3E4249)],
                  stops: [0.0, 0.55, 1.0],
                ),
                border: Border.all(color: const Color(0xCC0A0B0D), width: 1.2),
                boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 4, offset: Offset(0, 1.5))],
              ),
            ),
        ],
      );
    },
  );
}

/// The record's black face: its grooves, and light caught across it.
class _GroovesPainter extends CustomPainter {
  const _GroovesPainter({this.modern = false});

  final bool modern;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = modern ? const Color(0xFF09090B) : const Color(0xFF0D0D0F));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = modern ? 0.7 : 0.6;
    final start = modern ? r * 0.55 : r * 0.2;
    for (var k = start; k < r * 0.985; k += r * 0.011) {
      groove.color = Colors.white.withValues(alpha: (modern ? 0.022 : 0.025) + 0.018 * ((k / r * 37).floor() % 2));
      canvas.drawCircle(c, k, groove);
    }
    // Subtle outer rim specular edge.
    canvas.drawCircle(
      c,
      r - 1.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: modern ? 0.14 : 0.08),
    );
    // Two quiet bands between the tracks, and the rim.
    for (final k in modern ? const [0.68, 0.84] : const [0.55, 0.78]) {
      canvas.drawCircle(
        c,
        r * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.012
          ..color = const Color(0xFF050506),
      );
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: modern ? 0.08 : 0.10),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: modern ? 0.05 : 0.07),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.12, 0.25, 0.5, 0.62, 0.75],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_GroovesPainter old) => old.modern != modern;
}

/// Realistic machined turntable tonearm: brushed-metal gimbal housing, counterweight barrel,
/// smooth S-curved chrome tube with cylindrical specular sheen, locking collar, and sculpted
/// headshell with finger lift & cartridge screws.
class _ArmPainter extends CustomPainter {
  const _ArmPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pivot = Offset(w * 0.64, h * 0.14);
    final collar = Offset(w * 0.30, h * 0.84);
    final tip = Offset(w * 0.18, h * 0.92);

    // Smooth S-shaped tonearm curve (Technics SL-1200 style).
    final armPath = Path()
      ..moveTo(pivot.dx, pivot.dy)
      ..cubicTo(w * 0.66, h * 0.42, w * 0.64, h * 0.68, collar.dx, collar.dy)
      ..lineTo(tip.dx, tip.dy);

    // Tangent angle at the headshell tip.
    final headAngle = (tip - collar).direction;

    // 1. Soft cast shadow for the whole arm + headshell on the deck below.
    canvas.save();
    canvas.translate(w * 0.035, h * 0.022);
    canvas.drawPath(
      armPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.085
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.restore();

    // 2. Counterweight barrel extending behind the pivot.
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(-0.04);
    final cwRect = Rect.fromCenter(center: Offset(0, -h * 0.085), width: w * 0.22, height: h * 0.09);
    // Shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(cwRect.shift(Offset(w * 0.02, h * 0.01)), Radius.circular(w * 0.03)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    // Metallic barrel
    canvas.drawRRect(
      RRect.fromRectAndRadius(cwRect, Radius.circular(w * 0.03)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF3B3F46), Color(0xFFD6DBE2), Color(0xFF7B828D), Color(0xFF282B30)],
          stops: [0.0, 0.32, 0.72, 1.0],
        ).createShader(cwRect),
    );
    // Tracking-force indicator ring on counterweight
    final dialRect = Rect.fromCenter(center: Offset(0, -h * 0.058), width: w * 0.23, height: h * 0.016);
    canvas.drawRRect(
      RRect.fromRectAndRadius(dialRect, Radius.circular(w * 0.01)),
      Paint()..color = const Color(0xFF1A1C20),
    );
    canvas.restore();

    // 3. Cylindrical S-curved chrome tonearm tube (dark rim -> brushed silver -> crisp specular highlight).
    canvas.drawPath(
      armPath,
      Paint()
        ..color = const Color(0xFF474C55)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.068,
    );
    canvas.drawPath(
      armPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [Color(0xFFE5E8EE), Color(0xFFAAB0BA), Color(0xFFECEFF4), Color(0xFF7D838E)],
          stops: const [0.0, 0.35, 0.65, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, w, h))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.052,
    );
    canvas.save();
    canvas.translate(-w * 0.008, -h * 0.002);
    canvas.drawPath(
      armPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.014,
    );
    canvas.restore();

    // 4. Bayonet locking collar where tube meets headshell.
    canvas.save();
    canvas.translate(collar.dx, collar.dy);
    canvas.rotate(headAngle);
    final collarRect = Rect.fromCenter(center: Offset.zero, width: w * 0.095, height: w * 0.095);
    canvas.drawRRect(
      RRect.fromRectAndRadius(collarRect, Radius.circular(w * 0.02)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B2E34), Color(0xFFE3E7EE), Color(0xFF4B505A)],
        ).createShader(collarRect),
    );
    canvas.restore();

    // 5. Sculpted anodized headshell + curved finger-lift + cartridge screws + stylus tip.
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(headAngle);

    final headW = w * 0.31;
    final headH = w * 0.145;
    final headRect = Rect.fromCenter(center: Offset.zero, width: headW, height: headH);

    // Curved chrome finger-lift sticking out to the outer side of the headshell.
    final liftPath = Path()
      ..moveTo(headW * 0.08, -headH * 0.45)
      ..quadraticBezierTo(headW * 0.18, -headH * 1.15, headW * 0.48, -headH * 1.08);
    canvas.drawPath(
      liftPath,
      Paint()
        ..color = const Color(0xFFD5DAE2)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 0.022,
    );

    // Headshell drop shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect.shift(Offset(w * 0.015, w * 0.025)), Radius.circular(w * 0.032)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Stylus cartridge tip peeking from front
    final tipRect = Rect.fromCenter(center: Offset(headW * 0.48, 0), width: headW * 0.16, height: headH * 0.58);
    canvas.drawRRect(
      RRect.fromRectAndRadius(tipRect, Radius.circular(w * 0.015)),
      Paint()..color = const Color(0xFFC89B54),
    );

    // Sculpted matte-graphite headshell body
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect, Radius.circular(w * 0.032)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF434750), Color(0xFF23262B), Color(0xFF15171A)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(headRect),
    );
    // Subtle chamfer highlight along the headshell rim
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect.deflate(0.8), Radius.circular(w * 0.028)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // Two brushed-silver cartridge mounting screws
    final screwPaint = Paint()..color = const Color(0xFFD5DAE2);
    canvas.drawCircle(Offset(headW * 0.14, -headH * 0.22), w * 0.015, screwPaint);
    canvas.drawCircle(Offset(headW * 0.14, headH * 0.22), w * 0.015, screwPaint);
    canvas.restore();

    // 6. Machined multi-ring gimbal base & bearing pivot.
    final baseR = w * 0.23;
    // Outer plinth shadow
    canvas.drawCircle(
      pivot + Offset(w * 0.02, h * 0.015),
      baseR,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // Outer brushed-aluminum bevel ring
    canvas.drawCircle(
      pivot,
      baseR,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFF454A54),
            Color(0xFFE0E4EC),
            Color(0xFF5D6370),
            Color(0xFFD0D5DF),
            Color(0xFF2F333B),
            Color(0xFF454A54),
          ],
        ).createShader(Rect.fromCircle(center: pivot, radius: baseR)),
    );
    // Recessed dark anodized inner well
    canvas.drawCircle(
      pivot,
      baseR * 0.80,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.25, -0.3),
          colors: [Color(0xFF343840), Color(0xFF16181C)],
        ).createShader(Rect.fromCircle(center: pivot, radius: baseR * 0.80)),
    );
    // Gimbal bridge yoke across the bearing
    final yokeRect = Rect.fromCenter(center: pivot, width: baseR * 1.48, height: baseR * 0.44);
    canvas.drawRRect(
      RRect.fromRectAndRadius(yokeRect, Radius.circular(baseR * 0.18)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6B727F), Color(0xFF2E323A), Color(0xFF1A1D22)],
        ).createShader(yokeRect),
    );
    // Left & right gimbal screw heads
    final pinPaint = Paint()..color = const Color(0xFFD5DAE2);
    canvas.drawCircle(Offset(pivot.dx - baseR * 0.54, pivot.dy), baseR * 0.11, pinPaint);
    canvas.drawCircle(Offset(pivot.dx + baseR * 0.54, pivot.dy), baseR * 0.11, pinPaint);
    // Center polished steel pivot cap
    canvas.drawCircle(
      pivot,
      baseR * 0.34,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.35),
          colors: [Color(0xFFF6F8FB), Color(0xFFB3B9C4), Color(0xFF4B505A)],
        ).createShader(Rect.fromCircle(center: pivot, radius: baseR * 0.34)),
    );
    canvas.drawCircle(
      pivot,
      baseR * 0.34,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.45),
    );
  }

  @override
  bool shouldRepaint(_ArmPainter old) => false;
}

/// Animated dual-reel retro cassette deck with live track label & metallic shell.
class CassetteDeck extends StatefulWidget {
  const CassetteDeck({super.key, required this.track, required this.size});

  final Track? track;
  final double size;

  @override
  State<CassetteDeck> createState() => _CassetteDeckState();
}

class _CassetteDeckState extends State<CassetteDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerSelect<bool>(
      select: (c) => c.showsPlaying,
      builder: (context, playing, _) {
        if (playing) {
          if (!_spin.isAnimating) _spin.repeat();
        } else {
          if (_spin.isAnimating) _spin.stop();
        }
        final w = widget.size;
        final h = w * 0.64;
        final cs = Theme.of(context).colorScheme;
        return Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(w * 0.06),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2E323A), Color(0xFF1A1D22), Color(0xFF121418)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1.2),
            boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 28, offset: Offset(0, 14))],
          ),
          padding: EdgeInsets.all(w * 0.055),
          child: Column(
            children: [
              // Upper label sticker with track artwork tint + title
              Expanded(
                flex: 6,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(w * 0.03),
                    color: cs.primaryContainer.withValues(alpha: 0.92),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: w * 0.025),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'SIDE A · C-90',
                            style: TextStyle(
                              fontSize: (w * 0.032).clamp(8.0, 12.0),
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                              color: cs.onPrimaryContainer.withValues(alpha: 0.72),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'HI-FI',
                            style: TextStyle(
                              fontSize: (w * 0.032).clamp(8.0, 12.0),
                              fontWeight: FontWeight.w900,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.track?.title ?? 'Riflay Mixtape',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (w * 0.048).clamp(11.0, 17.0),
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                      const Spacer(),
                      // Tape window with dual spinning reels
                      Container(
                        height: h * 0.30,
                        decoration: BoxDecoration(
                          color: const Color(0xFF14161A),
                          borderRadius: BorderRadius.circular(w * 0.025),
                          border: Border.all(color: Colors.black.withValues(alpha: 0.4)),
                        ),
                        padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _TapeReel(turns: _spin, size: h * 0.21),
                            Expanded(
                              child: Container(
                                height: h * 0.08,
                                margin: EdgeInsets.symmetric(horizontal: w * 0.03),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF282420),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                            _TapeReel(turns: _spin, size: h * 0.21),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: h * 0.06),
              // Bottom trapezoidal tape-head bridge
              Container(
                width: w * 0.58,
                height: h * 0.14,
                decoration: BoxDecoration(
                  color: const Color(0xFF23262C),
                  borderRadius: BorderRadius.circular(w * 0.02),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: w * 0.035,
                        height: w * 0.035,
                        decoration: const BoxDecoration(color: Color(0xFF0D0E10), shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TapeReel extends StatelessWidget {
  const _TapeReel({required this.turns, required this.size});

  final Animation<double> turns;
  final double size;

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: turns,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFE5E7EC),
        border: Border.all(color: const Color(0xFF3E424A), width: size * 0.16),
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.34,
        height: size * 0.34,
        decoration: const BoxDecoration(color: Color(0xFF14161A), shape: BoxShape.circle),
      ),
    ),
  );
}

/// Spinning iridescent optical CD inside a translucent jewel case frame.
class CdDiscDeck extends StatefulWidget {
  const CdDiscDeck({super.key, required this.track, required this.size});

  final Track? track;
  final double size;

  @override
  State<CdDiscDeck> createState() => _CdDiscDeckState();
}

class _CdDiscDeckState extends State<CdDiscDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 7));

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerSelect<bool>(
      select: (c) => c.showsPlaying,
      builder: (context, playing, _) {
        if (playing) {
          if (!_spin.isAnimating) _spin.repeat();
        } else {
          if (_spin.isAnimating) _spin.stop();
        }
        final d = widget.size * 0.92;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.size * 0.05),
            color: Colors.white.withValues(alpha: 0.08),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1.2),
            boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 30, offset: Offset(0, 14))],
          ),
          child: Row(
            children: [
              // Jewel case left ribbed spine
              Container(
                width: widget.size * 0.08,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.horizontal(left: Radius.circular(widget.size * 0.05)),
                  border: Border(right: BorderSide(color: Colors.white.withValues(alpha: 0.14))),
                ),
              ),
              Expanded(
                child: Center(
                  child: RotationTransition(
                    turns: _spin,
                    child: SizedBox.square(
                      dimension: d * 0.90,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          ClipOval(
                            child: Artwork(track: widget.track, size: d * 0.90, radius: 0, keepsGrain: true),
                          ),
                          // Iridescent optical disc sheen overlay
                          DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SweepGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.0),
                                  const Color(0x55A8E6FF),
                                  const Color(0x44FF9EEB),
                                  const Color(0x44FFF3A1),
                                  Colors.white.withValues(alpha: 0.0),
                                  const Color(0x44B4FFCE),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.4),
                            ),
                            child: const SizedBox.expand(),
                          ),
                          // Inner mirror ring + transparent hub
                          Container(
                            width: d * 0.28,
                            height: d * 0.28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.28),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.5),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: d * 0.13,
                              height: d * 0.13,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF14161A),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.2),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Gently tilted Polaroid instant-photo frame with warm paper border and track caption.
class PolaroidFrame extends StatelessWidget {
  const PolaroidFrame({super.key, required this.track, required this.size});

  final Track? track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final w = size * 0.86;
    final h = size * 0.96;
    return Transform.rotate(
      angle: -0.035,
      child: Container(
        width: w,
        height: h,
        padding: EdgeInsets.fromLTRB(w * 0.065, w * 0.065, w * 0.065, w * 0.14),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F3EC),
          borderRadius: BorderRadius.circular(w * 0.025),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 28, offset: Offset(0, 14))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Artwork(track: track, size: w * 0.87, radius: 0),
              ),
            ),
            SizedBox(height: w * 0.055),
            Text(
              track?.title ?? 'Now Playing',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: const Color(0xFF1E1E22),
                fontSize: (w * 0.056).clamp(11.0, 17.0),
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            Text(
              track?.artist ?? 'Riflay',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: const Color(0xFF5A5B62),
                fontSize: (w * 0.042).clamp(9.0, 13.0),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Visualizer --------------------------------------------------------------------------------------------------------

/// The music's spectrum across the space, mirrored up and down from the middle, in the cover's colour; the song
/// in the middle of it.
class _VisualizerMode extends StatelessWidget {
  const _VisualizerMode({required this.track, required this.accent});

  final Track track;
  final Color accent;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: AudioReactiveView(
          own: true,
          builder: (context, levels) => RepaintBoundary(
            child: CustomPaint(painter: _SpectrumPainter(levels, Color.lerp(accent, Colors.white, 0.35)!)),
          ),
        ),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _SongLine(track: track, center: true),
        ),
      ),
    ],
  );
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter(this.levels, this.colour) : super(repaint: levels);

  final VisualizerLevels levels;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final bands = levels.value;
    if (bands.isEmpty) return;
    final n = bands.length, gap = 4.0;
    final w = (size.width - 64 - gap * (n - 1)) / n;
    final mid = size.height * 0.45, reach = size.height * 0.4;
    for (var i = 0; i < n; i++) {
      final v = bands[i].clamp(0.0, 1.0);
      final h = math.max(3.0, v * reach);
      final x = 32 + i * (w + gap);
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colour.withValues(alpha: 0.95), colour.withValues(alpha: 0.25)],
        ).createShader(Rect.fromLTWH(x, mid - h, w, h));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, mid - h, w, h), Radius.circular(math.min(w / 2, 6))),
        paint,
      );
      // Its reflection, fainter, under the middle.
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, mid + gap, w, h * 0.45), Radius.circular(math.min(w / 2, 6))),
        Paint()..color = colour.withValues(alpha: 0.12),
      );
    }
  }

  @override
  bool shouldRepaint(_SpectrumPainter old) => old.colour != colour || old.levels != levels;
}

// Ambient clock -----------------------------------------------------------------------------------------------------

/// A desk clock: the time big, the date over it, the song small at the foot.
class _AmbientMode extends StatelessWidget {
  const _AmbientMode({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Center(
        child: LayoutBuilder(
          builder: (context, box) => DeskClock(size: math.min(box.maxHeight * 0.42, box.maxWidth * 0.22)),
        ),
      ),
      Positioned(left: 32, right: 32, bottom: 24, child: _SongLine(track: track, size: 48)),
    ],
  );
}

/// The time in big round figures, the date over it; woken on the minute, not every second. [size] is the figures'
/// height; they never run wider than the space. The desktop's clock mode, and the phone player's Clock cover.
class DeskClock extends StatefulWidget {
  const DeskClock({super.key, required this.size});

  final double size;

  @override
  State<DeskClock> createState() => _DeskClockState();
}

class _DeskClockState extends State<DeskClock> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _tick = Timer(Duration(seconds: 60 - DateTime.now().second), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final hours = (h24 ? now.hour : (now.hour % 12 == 0 ? 12 : now.hour % 12)).toString().padLeft(2, '0');
    final minutes = now.minute.toString().padLeft(2, '0');
    final size = widget.size;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.formatFullDate(now).toUpperCase(),
            style: text.titleMedium?.copyWith(
              color: AppColors.textSecondary,
              letterSpacing: 4,
              fontSize: math.max(12, size * 0.09),
            ),
          ),
          SizedBox(height: size * 0.04),
          Text(
            '$hours:$minutes',
            style: TextStyle(
              fontFamily: 'Figtree',
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 1,
              letterSpacing: -size * 0.03,
              color: AppColors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// Hi-Fi -------------------------------------------------------------------------------------------------------------

/// What the sound is and what is done to it: its quality, the live spectrum, the equalizer's curve, and the way to
/// Full audiophile Hi-Fi telemetry console: live Signal Path chain, PCM/DAC/Bitrate/LUFS
/// spec tiles, real-time spectrum + L/R peak meters, DSP/EQ frequency response, and quick tools.
class _HifiMode extends StatefulWidget {
  const _HifiMode({required this.track, required this.accent});

  final Track track;
  final Color accent;

  @override
  State<_HifiMode> createState() => _HifiModeState();
}

class _HifiModeState extends State<_HifiMode> {
  SignalPath? _path;
  AudioReport? _report;
  UiBeatListener? _beat;
  bool _reading = false;
  late final PlayerController _controller = PlayerScope.read(context);

  @override
  void initState() {
    super.initState();
    _loadReport();
    _poll();
    _controller.addListener(_onChanged);
    _controller.audio.addListener(_onChanged);
    _syncBeat();
  }

  @override
  void didUpdateWidget(_HifiMode old) {
    super.didUpdateWidget(old);
    if (old.track.id != widget.track.id) {
      _loadReport();
      _poll();
    }
  }

  @override
  void dispose() {
    _beat?.cancel();
    _controller.removeListener(_onChanged);
    _controller.audio.removeListener(_onChanged);
    super.dispose();
  }

  void _loadReport() {
    final file = AudioAnalysis.fileOf(widget.track);
    _report = file == null ? null : AudioAnalysis.savedFor(file);
  }

  void _onChanged() {
    _syncBeat();
    if (!_controller.showsPlaying) _poll();
  }

  void _syncBeat() {
    if (_controller.showsPlaying) {
      _beat ??= UiBeat.listen(const Duration(seconds: 1), (_) => _poll());
    } else {
      _beat?.cancel();
      _beat = null;
    }
  }

  Future<void> _poll() async {
    if (_reading) return;
    _reading = true;
    try {
      final path = await _controller.audio.signalPath();
      if (mounted) setState(() => _path = path);
    } finally {
      _reading = false;
    }
  }

  static String _fmtRate(int hz) {
    if (hz <= 0) return '—';
    final khz = hz / 1000.0;
    return khz == khz.roundToDouble() ? '${khz.round()} kHz' : '${khz.toStringAsFixed(1)} kHz';
  }

  static String _fmtChannels(int ch) => switch (ch) {
    1 => 'Mono (1.0)',
    2 => 'Stereo (2.0)',
    6 => '5.1 Surround',
    8 => '7.1 Surround',
    _ when ch > 0 => '${ch}ch',
    _ => '—',
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final audio = PlayerScope.of(context).audio;
    final path = _path;
    final report = _report;
    final hiColor = Color.lerp(widget.accent, Colors.white, 0.35)!;

    final isResampled = path != null && path.inRate > 0 && path.outRate > 0 && path.inRate != path.outRate;
    final isBitPerfect =
        path != null &&
        !isResampled &&
        path.filters.isEmpty &&
        (path.exclusive || path.usbBitPerfect || path.dacMatches);

    final statusLabel = path == null
        ? 'PROBES READY'
        : path.isPassthrough
        ? 'PASSTHROUGH'
        : isBitPerfect
        ? 'BIT-PERFECT'
        : path.exclusive
        ? 'EXCLUSIVE'
        : isResampled
        ? 'RESAMPLED'
        : 'DIRECT PCM';
    final statusColor = isBitPerfect || (path?.exclusive ?? false)
        ? Colors.greenAccent.shade400
        : isResampled
        ? Colors.amberAccent.shade200
        : hiColor;

    Widget glassCard({required String title, required IconData icon, Widget? trailing, required Widget child}) =>
        Material(
          color: AppColors.textPrimary.withValues(alpha: 0.065),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppIcon(icon, size: 18, color: hiColor),
                    const SizedBox(width: 8),
                    Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.2)),
                    const Spacer(),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(child: child),
              ],
            ),
          ),
        );

    Widget specTile(String label, String value, {String? sub, Color? accentValue}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.textPrimary.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: accentValue ?? AppColors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 1),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: AppColors.textSecondary, fontSize: 11),
            ),
          ],
        ],
      ),
    );

    final codecVal = path != null ? path.codec.toUpperCase() : '—';
    final containerSub = path != null
        ? [path.container.toUpperCase(), if (path.profile != null) path.profile!].join(' · ')
        : 'Waiting for stream';

    final inPcmVal = path != null
        ? '${path.sourceBits != null ? '${path.sourceBits}-bit' : path.inFormat.toUpperCase()} / ${_fmtRate(path.inRate)}'
        : '—';
    final inPcmSub = path != null ? _fmtChannels(path.inChannels) : 'Source PCM';

    final outPcmVal = path != null ? '${path.outFormat.toUpperCase()} / ${_fmtRate(path.outRate)}' : '—';
    final outPcmSub = path != null
        ? '${path.output.toUpperCase()} · ${path.exclusive ? 'Exclusive' : 'Shared'}'
        : 'Output DAC';

    final bitrateVal = path?.bitrate != null && path!.bitrate! > 0
        ? (path.bitrate! >= 1000 ? '${(path.bitrate! / 1000).toStringAsFixed(2)} Mbps' : '${path.bitrate} kbps')
        : '—';
    final bitrateSub = path != null ? 'Vol ${path.volume.round()}% (${path.volumePrecision})' : 'Live throughput';

    final dynamicsVal = report != null
        ? [
            if (report.lufs != null) '${report.lufs!.toStringAsFixed(1)} LUFS',
            if (report.dr != null) 'DR${report.dr}',
          ].join(' · ')
        : (path?.leveling ?? false ? 'Leveling ON' : 'Untouched');
    final reportPeak = report?.peakDb;
    final dynamicsSub = reportPeak != null
        ? 'True Peak ${reportPeak.toStringAsFixed(1)} dBTP'
        : (path?.clipGuard ?? false ? 'Clip Guard active' : 'No gain alteration');

    final deviceVal = path != null && path.device.isNotEmpty
        ? path.device
        : (path?.usbDacName ?? path?.dacName ?? 'System Default');
    final deviceSub = path?.bluetooth != null
        ? 'Bluetooth · ${path!.bluetooth!.codec}'
        : (path?.output.isNotEmpty == true ? 'Driver: ${path!.output}' : 'Audio Endpoint');

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Track + Integrity Status Pill + Quality Badge
          Row(
            children: [
              Expanded(child: _SongLine(track: widget.track)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: text.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const QualityBadge(),
            ],
          ),
          const SizedBox(height: 12),

          // Live Audiophile Telemetry Grid (6 key real-time hardware & stream readouts)
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 960 ? 6 : (box.maxWidth >= 620 ? 3 : 2);
              final tiles = [
                specTile('CODEC', codecVal, sub: containerSub),
                specTile('SOURCE PCM', inPcmVal, sub: inPcmSub),
                specTile(
                  'OUTPUT DAC',
                  outPcmVal,
                  sub: outPcmSub,
                  accentValue: isResampled ? Colors.amberAccent.shade200 : null,
                ),
                specTile('BITRATE', bitrateVal, sub: bitrateSub),
                specTile('LOUDNESS / DR', dynamicsVal, sub: dynamicsSub),
                specTile('ENDPOINT', deviceVal, sub: deviceSub),
              ];
              final rows = <Widget>[];
              for (var i = 0; i < tiles.length; i += cols) {
                final slice = tiles.sublist(i, math.min(i + cols, tiles.length));
                rows.add(
                  Row(
                    children: [
                      for (var j = 0; j < slice.length; j++) ...[
                        if (j > 0) const SizedBox(width: 10),
                        Expanded(child: slice[j]),
                      ],
                    ],
                  ),
                );
                if (i + cols < tiles.length) rows.add(const SizedBox(height: 10));
              }
              return Column(children: rows);
            },
          ),
          const SizedBox(height: 12),

          // Main Console: Real-time Spectrum + Live dB Meters (left) & DSP / EQ Curve (right)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 3,
                  child: glassCard(
                    title: 'Real-Time Spectrum & Level',
                    icon: Icons.graphic_eq_rounded,
                    trailing: Text(
                      path != null ? '${_fmtRate(path.inRate)} · ${path.outFormat}' : 'FFT Analyzer',
                      style: text.labelSmall?.copyWith(color: AppColors.textMuted),
                    ),
                    child: AudioReactiveView(
                      own: true,
                      builder: (context, levels) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: RepaintBoundary(child: CustomPaint(painter: _SpectrumPainter(levels, hiColor))),
                          ),
                          const SizedBox(height: 10),
                          ValueListenableBuilder<List<double>>(
                            valueListenable: levels,
                            builder: (context, bars, _) {
                              var peak = 0.0;
                              var bass = 0.0;
                              var mid = 0.0;
                              var high = 0.0;
                              if (bars.isNotEmpty) {
                                final n = bars.length;
                                final bEnd = math.max(1, n ~/ 4);
                                final mEnd = math.max(bEnd + 1, (n * 2) ~/ 3);
                                for (var i = 0; i < n; i++) {
                                  final v = bars[i].clamp(0.0, 1.0);
                                  if (v > peak) peak = v;
                                  if (i < bEnd) {
                                    bass += v;
                                  } else if (i < mEnd) {
                                    mid += v;
                                  } else {
                                    high += v;
                                  }
                                }
                                bass /= bEnd;
                                mid /= math.max(1, mEnd - bEnd);
                                high /= math.max(1, n - mEnd);
                              }
                              final peakDb = peak > 0.001 ? ((peak * 60.0) - 60.0).clamp(-60.0, 0.0) : -60.0;
                              return Row(
                                children: [
                                  _MiniMeter(label: 'LOW', value: bass, color: hiColor),
                                  const SizedBox(width: 10),
                                  _MiniMeter(label: 'MID', value: mid, color: hiColor),
                                  const SizedBox(width: 10),
                                  _MiniMeter(label: 'HIGH', value: high, color: hiColor),
                                  const SizedBox(width: 14),
                                  Text(
                                    '${peakDb.toStringAsFixed(1)} dBFS',
                                    style: text.labelSmall?.copyWith(
                                      color: peakDb > -2.0 ? cs.error : AppColors.textSecondary,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: glassCard(
                    title: 'DSP & Frequency Response',
                    icon: Icons.equalizer_rounded,
                    trailing: ListenableBuilder(
                      listenable: audio,
                      builder: (context, _) => Text(
                        audio.eqEnabled ? (audio.eqProfile ?? audio.eqPreset) : 'Bypass',
                        style: text.labelSmall?.copyWith(
                          color: audio.eqEnabled ? hiColor : AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    child: ListenableBuilder(
                      listenable: audio,
                      builder: (context, _) {
                        final activeFilters = path?.filters ?? const <String>[];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: CustomPaint(
                                painter: _EqCurvePainter(
                                  AudioLab.response(audio.bands),
                                  on: audio.eqEnabled,
                                  colour: hiColor,
                                  grid: AppColors.border,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (final hz in const ['32Hz', '125Hz', '500Hz', '2kHz', '8kHz', '16kHz'])
                                  Text(hz, style: text.labelSmall?.copyWith(color: AppColors.textMuted, fontSize: 10)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _DspPill(
                                  label: audio.eqEnabled ? 'EQ Active' : 'EQ Bypass',
                                  active: audio.eqEnabled,
                                  color: hiColor,
                                ),
                                if (path?.clipGuard ?? false)
                                  _DspPill(label: 'Clip Guard', active: true, color: hiColor),
                                if (path?.leveling ?? false)
                                  _DspPill(label: 'ReplayGain', active: true, color: hiColor),
                                if (path?.exclusive ?? false)
                                  _DspPill(label: tr.exclusive, active: true, color: Colors.greenAccent.shade400),
                                for (final f in activeFilters.take(3)) _DspPill(label: f, active: true, color: hiColor),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Inline Signal Chain Strip + Deep-dive Sheet Actions
          Row(
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => showSignalPath(context),
                    icon: const AppIcon(Icons.route_rounded, size: 18),
                    label: Text(tr.signalPath),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => showDetailStats(context),
                    icon: const AppIcon(Icons.analytics_outlined, size: 18),
                    label: Text(tr.detailStats),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => openAudioLab(context),
                    icon: const AppIcon(Icons.science_outlined, size: 18),
                    label: Text(tr.audioLab),
                  ),
                ],
              ),
              const Spacer(),
              if (path != null)
                Flexible(
                  child: Text(
                    '${path.codec.toUpperCase()} ${_fmtRate(path.inRate)}  →  ${path.filters.isEmpty ? 'Direct' : '${path.filters.length} DSP'}  →  ${path.output.toUpperCase()} ${_fmtRate(path.outRate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _MiniMeter extends StatelessWidget {
  const _MiniMeter({required this.label, required this.value, required this.color});

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Row(
        children: [
          Text(
            label,
            style: text.labelSmall?.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700, fontSize: 10),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: value.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: Colors.white.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DspPill extends StatelessWidget {
  const _DspPill({required this.label, required this.active, required this.color});

  final String label;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: active ? color.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.08)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: active ? color : AppColors.textMuted, fontWeight: FontWeight.w700, fontSize: 11),
      ),
    );
  }
}

/// The equalizer's curve, 20 Hz to 20 kHz, ±12 dB.
class _EqCurvePainter extends CustomPainter {
  _EqCurvePainter(this.db, {required this.on, required this.colour, required this.grid});

  final List<double> db;
  final bool on;
  final Color colour, grid;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double v) => size.height / 2 - v.clamp(-12, 12) / 12 * size.height / 2;
    final line = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    final freqs = AutoEq.fitFrequencies;
    final path = Path();
    for (var i = 0; i < db.length; i++) {
      final p = Offset(size.width * math.log(freqs[i] / 20) / math.log(1000), y(db[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colour.withValues(alpha: on ? 1 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_EqCurvePainter old) => old.db != db || old.on != on || old.colour != colour;
}

// Queue -------------------------------------------------------------------------------------------------------------

/// What plays next, as a wall of covers: a click plays it.
class _QueueMode extends StatelessWidget {
  const _QueueMode();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Rebuilt when what is next changes, not on every tick of the player.
    return PlayerSelect<String>(
      select: (c) => c.upNext.take(60).map((t) => t.id).join('\n'),
      builder: (context, _, _) {
        final upNext = PlayerScope.read(context).upNext.take(60).toList();
        if (upNext.isEmpty) {
          return Center(
            child: Text(tr.queueEmpty, style: text.titleMedium, textAlign: TextAlign.center),
          );
        }
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 200,
            mainAxisSpacing: 18,
            crossAxisSpacing: 18,
            childAspectRatio: 0.78,
          ),
          itemCount: upNext.length,
          itemBuilder: (context, i) {
            final t = upNext[i];
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => PlayerScope.read(context).playQueueItem(t),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, box) => Artwork(track: t, size: box.maxWidth, radius: 14),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
                  Text(
                    t.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
