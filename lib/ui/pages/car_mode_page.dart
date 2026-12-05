import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../player/now_playing_page.dart' show BlurredCover;
import '../widgets/controls.dart';
import '../widgets/app_icon.dart';

/// Opens the automotive-grade, distraction-free Car Mode cockpit.
Future<void> openCarMode(BuildContext context) {
  final c = PlayerScope.read(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(controller: c, child: const CarModePage()),
    ),
  );
}

/// Automotive-grade driving cockpit (CarPlay / Android Auto inspired):
/// - Dynamic blurred artwork backdrop with deep anti-glare vignette
/// - Live digital clock & status pill in header
/// - Adaptive portrait & landscape split cockpit
/// - Oversized tactile transport controls, thick scrubbable seek bar, Up Next banner,
///   Like / Shuffle / Repeat / Volume quick buttons, and swipe/double-tap gestures.
class CarModePage extends StatefulWidget {
  const CarModePage({super.key});

  @override
  State<CarModePage> createState() => _CarModePageState();
}

class _CarModePageState extends State<CarModePage> {
  String? _gestureFeedback;
  IconData? _gestureIcon;
  Timer? _feedbackTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _clockTimer?.cancel();
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  void _flash(String text, IconData icon) {
    _feedbackTimer?.cancel();
    setState(() {
      _gestureFeedback = text;
      _gestureIcon = icon;
    });
    _feedbackTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _gestureFeedback = null;
          _gestureIcon = null;
        });
      }
    });
  }

  String get _clockText =>
      '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;

    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.dark(
          primary: cs.primary,
          onPrimary: cs.onPrimary,
          surface: const Color(0xFF0A0B0E),
          onSurface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFF0A0B0E),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0B0E),
        body: ListenableBuilder(
          listenable: Listenable.merge([c, c.ytMusic]),
          builder: (context, _) {
            final track = c.currentTrack;
            final nextTrack = c.nextTrack;
            return AccentBuilder(
              track: track,
              builder: (context, accent) {
                final glowAccent = Color.lerp(accent, Colors.white, 0.25)!;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // 1. Dynamic ambient blurred cover backdrop
                    if (track != null)
                      Opacity(
                        opacity: 0.42,
                        child: BlurredCover(track: track),
                      ),
                    // 2. Deep anti-glare automotive scrim
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.35),
                          radius: 1.25,
                          colors: [
                            accent.withValues(alpha: 0.22),
                            const Color(0xFF0A0B0E).withValues(alpha: 0.86),
                            const Color(0xFF060709).withValues(alpha: 0.96),
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                    // 3. Interactive cockpit content
                    SafeArea(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () {
                          unawaited(c.togglePlay());
                          _flash(
                            c.isPlaying ? tr.pause : tr.play,
                            c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          );
                        },
                        onHorizontalDragEnd: (details) {
                          final v = details.primaryVelocity ?? 0;
                          if (v < -300 && c.hasNext) {
                            unawaited(c.next());
                            _flash(tr.next, Icons.skip_next_rounded);
                          } else if (v > 300 && track != null) {
                            unawaited(c.previous());
                            _flash(tr.previous, Icons.skip_previous_rounded);
                          }
                        },
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final wide = box.maxWidth > box.maxHeight && box.maxWidth >= 680;
                            return Padding(
                              padding: EdgeInsets.fromLTRB(wide ? 32 : 22, 14, wide ? 32 : 22, 20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _topBar(context, glowAccent),
                                  const SizedBox(height: 16),
                                  Expanded(
                                    child: track == null
                                        ? _emptyState()
                                        : (wide
                                            ? _landscapeCockpit(c, track, nextTrack, glowAccent)
                                            : _portraitCockpit(c, track, nextTrack, glowAccent)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    // 4. Center floating HUD toast on swipe / double-tap
                    if (_gestureFeedback != null)
                      IgnorePointer(
                        child: Center(
                          child: AnimatedOpacity(
                            opacity: 1,
                            duration: const Duration(milliseconds: 160),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: glowAccent.withValues(alpha: 0.55), width: 1.2),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 28)],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_gestureIcon != null) ...[
                                    AppIcon(_gestureIcon, color: glowAccent, size: 28),
                                    const SizedBox(width: 10),
                                  ],
                                  Text(
                                    _gestureFeedback!,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, Color accent) {
    return Row(
      children: [
        // Live automotive clock pill
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(Icons.directions_car_rounded, color: accent, size: 18),
              const SizedBox(width: 8),
              Text(
                _clockText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                tr.carModeTitle,
                style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const Spacer(),
        FilledButton.tonalIcon(
          onPressed: () => Navigator.of(context).maybePop(),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.12),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: const StadiumBorder(),
          ),
          icon: const AppIcon(Icons.close_rounded, size: 20),
          label: Text(
            tr.carModeExit,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _emptyState() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(Icons.music_off_rounded, size: 56, color: Colors.white.withValues(alpha: 0.35)),
        const SizedBox(height: 14),
        Text(
          tr.nothingPlaying,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 26, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  Widget _portraitCockpit(PlayerController c, Track track, Track? nextTrack, Color accent) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(flex: 1),
        // Large glowing album art
        Center(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(color: accent.withValues(alpha: 0.32), blurRadius: 42, spreadRadius: 2),
                BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 24, offset: const Offset(0, 12)),
              ],
            ),
            child: Artwork(track: track, size: 196, radius: 28),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            height: 1.12,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 20),
        // Thick easy-to-hit progress bar
        const SeekBar(compact: false),
        const Spacer(flex: 1),
        // Oversized transport cluster
        _transportCluster(c, track, accent),
        const SizedBox(height: 20),
        // Secondary automotive utility dock (Like, Shuffle, Repeat, Vol -, Vol +)
        _utilityDock(c, track, accent),
        if (nextTrack != null) ...[
          const SizedBox(height: 14),
          _upNextBanner(c, nextTrack),
        ],
      ],
    );
  }

  Widget _landscapeCockpit(PlayerController c, Track track, Track? nextTrack, Color accent) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Left: Artwork + Title/Artist + Up Next
        Expanded(
          flex: 5,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(color: accent.withValues(alpha: 0.30), blurRadius: 36),
                        BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 20, offset: const Offset(0, 10)),
                      ],
                    ),
                    child: Artwork(track: track, size: 176, radius: 24),
                  ),
                  const SizedBox(width: 22),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            height: 1.12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 20, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const SeekBar(compact: false),
              if (nextTrack != null) ...[
                const SizedBox(height: 16),
                _upNextBanner(c, nextTrack),
              ],
            ],
          ),
        ),
        const SizedBox(width: 32),
        // Right: Giant Transport + Utility Dock
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _transportCluster(c, track, accent),
                const SizedBox(height: 22),
                _utilityDock(c, track, accent),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _transportCluster(PlayerController c, Track track, Color accent) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _CarActionButton(
          icon: Icons.skip_previous_rounded,
          size: 74,
          iconSize: 40,
          background: Colors.white.withValues(alpha: 0.12),
          foreground: Colors.white,
          onPressed: () => unawaited(c.previous()),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.42),
                blurRadius: 34,
                spreadRadius: 2,
              ),
            ],
          ),
          child: PlayButton(
            size: 98,
            playing: c.isPlaying,
            color: Colors.white,
            iconColor: Colors.black,
            onPressed: () => unawaited(c.togglePlay()),
          ),
        ),
        _CarActionButton(
          icon: Icons.skip_next_rounded,
          size: 74,
          iconSize: 40,
          background: Colors.white.withValues(alpha: 0.12),
          foreground: Colors.white,
          onPressed: c.hasNext ? () => unawaited(c.next()) : null,
        ),
      ],
    );
  }

  Widget _utilityDock(PlayerController c, Track track, Color accent) {
    final liked = c.ytMusic.isLiked(track);
    final canLike = track.videoId != null && c.ytMusic.canEdit;
    final items = <({IconData icon, bool active, VoidCallback onPressed})>[
      if (canLike)
        (
          icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          active: liked,
          onPressed: () => unawaited(c.ytMusic.setLiked(track, !liked)),
        ),
      (
        icon: Icons.shuffle_rounded,
        active: c.shuffle,
        onPressed: () => unawaited(c.toggleShuffle()),
      ),
      (
        icon: c.loopMode == LoopMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
        active: c.loopMode != LoopMode.off,
        onPressed: () => unawaited(c.cycleLoopMode()),
      ),
      if (c.canSetVolume) ...[
        (
          icon: Icons.volume_down_rounded,
          active: false,
          onPressed: () => unawaited(c.setVolume((c.volume - 0.1).clamp(0.0, 1.0))),
        ),
        (
          icon: Icons.volume_up_rounded,
          active: false,
          onPressed: () => unawaited(c.setVolume((c.volume + 0.1).clamp(0.0, 1.0))),
        ),
      ],
    ];

    const height = 56.0;
    const gap = 3.0;
    const outer = Radius.circular(height / 2);
    const inner = Radius.circular(10);

    return Row(
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(width: gap),
          Expanded(
            child: Material(
              color: item.active ? accent.withValues(alpha: 0.28) : Colors.white.withValues(alpha: 0.11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  left: i == 0 ? outer : inner,
                  right: i == items.length - 1 ? outer : inner,
                ),
                side: BorderSide(
                  color: item.active ? accent.withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.08),
                  width: 0.9,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  item.onPressed();
                },
                child: SizedBox(
                  height: height,
                  child: AppIcon(
                    item.icon,
                    size: 25,
                    color: item.active ? Colors.white : Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _upNextBanner(PlayerController c, Track nextTrack) {
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => unawaited(c.next()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Artwork(track: nextTrack, size: 42, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr.nextInQueue.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${nextTrack.title} · ${nextTrack.artist}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const AppIcon(Icons.skip_next_rounded, color: Colors.white70, size: 22),
            ],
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
        child: AppIcon(icon, size: iconSize, color: onPressed == null ? Colors.white30 : foreground),
      ),
    ),
  );
}
