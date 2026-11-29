import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/controls.dart';

/// Opens the high-contrast, gesture-friendly Car Mode screen.
Future<void> openCarMode(BuildContext context) {
  final c = PlayerScope.read(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(controller: c, child: const CarModePage()),
    ),
  );
}

/// Distraction-free driving UI: oversized controls, high-contrast typography, swipe left/right to skip tracks,
/// double-tap to play/pause, and automatic screen wakelock while open.
class CarModePage extends StatefulWidget {
  const CarModePage({super.key});

  @override
  State<CarModePage> createState() => _CarModePageState();
}

class _CarModePageState extends State<CarModePage> {
  String? _gestureFeedback;
  Timer? _feedbackTimer;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  void _flash(String text) {
    _feedbackTimer?.cancel();
    setState(() => _gestureFeedback = text);
    _feedbackTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _gestureFeedback = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;

    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.dark(
          primary: cs.primary,
          onPrimary: cs.onPrimary,
          surface: Colors.black,
          onSurface: Colors.white,
        ),
        scaffoldBackgroundColor: Colors.black,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              final track = c.currentTrack;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: () {
                  unawaited(c.togglePlay());
                  _flash(c.isPlaying ? tr.pause : tr.play);
                },
                onHorizontalDragEnd: (details) {
                  final v = details.primaryVelocity ?? 0;
                  if (v < -300) {
                    unawaited(c.next());
                    _flash(tr.next);
                  } else if (v > 300) {
                    unawaited(c.previous());
                    _flash(tr.previous);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.directions_car_rounded, color: Colors.white70, size: 24),
                          const SizedBox(width: 10),
                          Text(
                            tr.carModeTitle,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          FilledButton.tonalIcon(
                            onPressed: () => Navigator.of(context).maybePop(),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white12,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            icon: const Icon(Icons.close_rounded, size: 22),
                            label: Text(
                              tr.carModeExit,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      if (track == null)
                        Text(
                          tr.nothingPlaying,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 28, fontWeight: FontWeight.w700),
                        )
                      else ...[
                        Center(child: Artwork(track: track, size: 144, radius: 18)),
                        const SizedBox(height: 24),
                        Text(
                          track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 20, fontWeight: FontWeight.w500),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 26,
                        child: Center(
                          child: Text(
                            _gestureFeedback ?? tr.carModeGestureHint,
                            style: TextStyle(
                              color: _gestureFeedback != null ? AppColors.accent : Colors.white38,
                              fontSize: 14,
                              fontWeight: _gestureFeedback != null ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _CarActionButton(
                            icon: Icons.skip_previous_rounded,
                            size: 76,
                            iconSize: 44,
                            background: Colors.white12,
                            foreground: Colors.white,
                            onPressed: track == null ? null : () => unawaited(c.previous()),
                          ),
                          _CarActionButton(
                            icon: c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            size: 96,
                            iconSize: 56,
                            background: Colors.white,
                            foreground: Colors.black,
                            onPressed: track == null ? null : () => unawaited(c.togglePlay()),
                          ),
                          _CarActionButton(
                            icon: Icons.skip_next_rounded,
                            size: 76,
                            iconSize: 44,
                            background: Colors.white12,
                            foreground: Colors.white,
                            onPressed: c.hasNext ? () => unawaited(c.next()) : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _CarToggleButton(
                            icon: Icons.shuffle_rounded,
                            active: c.shuffle,
                            onPressed: () => unawaited(c.toggleShuffle()),
                          ),
                          _CarToggleButton(
                            icon: c.loopMode == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                            active: c.loopMode != LoopMode.off,
                            onPressed: () => unawaited(c.cycleLoopMode()),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CarActionButton extends StatelessWidget {
  const _CarActionButton({
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Material(
      color: onPressed == null ? Colors.white10 : background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Icon(icon, size: iconSize, color: onPressed == null ? Colors.white30 : foreground),
      ),
    ),
  );
}

class _CarToggleButton extends StatelessWidget {
  const _CarToggleButton({required this.icon, required this.active, required this.onPressed});

  final IconData icon;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 64,
    height: 52,
    child: FilledButton.tonal(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: active ? AppColors.accent.withValues(alpha: 0.28) : Colors.white10,
        foregroundColor: active ? AppColors.accent : Colors.white70,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Icon(icon, size: 28),
    ),
  );
}
