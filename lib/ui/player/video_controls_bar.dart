import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../player_scope.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart' show LiveBadge, formatDuration, isLiveNow;

/// The music video's controls the way YouTube's player has them: a thin red bar across the whole width that grows
/// under the pointer, and under it play, next, the volume and "0:42 / 3:15" on the left, [trailing] (quality,
/// lyrics, full screen...) on the right. White, for a dark picture or the black under it.
class VideoControlsBar extends StatelessWidget {
  const VideoControlsBar({super.key, this.trailing = const [], this.transport = true});

  final List<Widget> trailing;

  /// Play and next in the row. Off on a phone, where they sit large in the middle of the picture, as on YouTube.
  final bool transport;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    // The theme's colours throughout (Material You): what sits on the tonal capsules takes their "on" colour.
    return IconButtonTheme(
      data: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: cs.onSecondaryContainer)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VideoProgressBar(),
          // YouTube's newer player: each control on its own translucent capsule (play and next, the volume, the
          // time), the ones on the right together on one.
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Row(
              spacing: 8,
              children: [
                if (transport) ...[
                  _Capsule(
                    children: [
                      // Material 3 Expressive's play button: filled with the theme's colour, a rounded square while
                      // paused that eases into a circle as it plays.
                      PlayerSelect<bool>(
                        select: (c) => c.showsPlaying,
                        builder: (context, playing, _) => IconButton.filled(
                          key: const ValueKey('video-bar-play'),
                          style: IconButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                            fixedSize: const Size(52, 44),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(playing ? 22 : 12)),
                            animationDuration: const Duration(milliseconds: 240),
                          ),
                          tooltip: playing ? tr.pause : tr.play,
                          onPressed: c.togglePlay,
                          icon: AppIcon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
                        ),
                      ),
                      PlayerSelect<bool>(
                        select: (c) => c.hasNext,
                        builder: (context, has, _) => IconButton(
                          tooltip: tr.next,
                          onPressed: has ? c.next : null,
                          icon: const AppIcon(Icons.skip_next_rounded, size: 26),
                        ),
                      ),
                    ],
                  ),
                  const _Capsule(children: [_Volume()]),
                ],
                const _Capsule(
                  children: [Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: _Times())],
                ),
                const Spacer(),
                if (trailing.isNotEmpty) _Capsule(children: trailing),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the player's translucent capsules, holding [children] in a row.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.85),
    ),
    child: SizedBox(
      height: 44,
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

/// The red bar: 3 px, 5 px with a round handle under the pointer or while dragged; a tap anywhere on it seeks.
class VideoProgressBar extends StatefulWidget {
  const VideoProgressBar({super.key});

  @override
  State<VideoProgressBar> createState() => _VideoProgressBarState();
}

class _VideoProgressBarState extends State<VideoProgressBar> {
  bool _hover = false;
  double? _drag;
  Stream<Duration>? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ticks only while it can be seen, as the app's other seek bars.
    _position = TickerMode.valuesOf(context).enabled ? (_position ?? PlayerScope.read(context).smoothPosition()) : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final active = _hover || _drag != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: RepaintBoundary(
        child: StreamBuilder<Duration>(
          stream: _position,
          builder: (context, snap) {
            // A live stream: the whole bar red, at "now", nothing to seek to.
            final live = isLiveNow(c.currentTrack);
            final max = live ? 1.0 : (c.duration?.inMilliseconds ?? 0).toDouble();
            final value = live
                ? 1.0
                : (_drag ?? (snap.data ?? c.position).inMilliseconds.toDouble()).clamp(0.0, max < 1 ? 1.0 : max);
            return SliderTheme(
              data: SliderTheme.of(context).copyWith(
                // Material 3's slider: the theme's colour, a rounded track, and a pill-shaped handle standing up.
                trackHeight: active ? 6 : 4,
                trackShape: const RoundedRectSliderTrackShape(),
                activeTrackColor: cs.primary,
                inactiveTrackColor: cs.primary.withValues(alpha: 0.25),
                disabledActiveTrackColor: cs.primary,
                disabledInactiveTrackColor: cs.primary.withValues(alpha: 0.25),
                thumbColor: cs.primary,
                thumbShape: _PillThumb(height: active ? 18 : 0),
                overlayShape: SliderComponentShape.noOverlay,
                padding: EdgeInsets.zero,
              ),
              child: SizedBox(
                height: 16,
                child: Slider(
                  key: const ValueKey('video-bar-progress'),
                  value: value,
                  max: max < 1 ? 1 : max,
                  onChanged: live || max < 1 ? null : (v) => setState(() => _drag = v),
                  onChangeEnd: (v) {
                    c.seek(Duration(milliseconds: v.round()));
                    setState(() => _drag = null);
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Material 3's slider handle: a narrow pill standing across the track.
class _PillThumb extends SliderComponentShape {
  const _PillThumb({required this.height});

  final double height;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size(4, height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    if (height == 0) return;
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: 4, height: height), const Radius.circular(2)),
      Paint()..color = sliderTheme.thumbColor!,
    );
  }
}

/// "0:42 / 3:15".
class _Times extends StatelessWidget {
  const _Times();

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final on = Theme.of(context).colorScheme.onSecondaryContainer;
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: on, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]);
    return StreamBuilder<Duration>(
      stream: c.positionUpdates(),
      builder: (context, snap) => isLiveNow(c.currentTrack)
          ? LiveBadge(color: on)
          : Text(
              '${formatDuration(snap.data ?? c.position)} / ${formatDuration(c.duration)}',
              key: const ValueKey('video-bar-times'),
              style: style,
            ),
    );
  }
}

/// The speaker, and its slider sliding out beside it under the pointer, as on YouTube.
class _Volume extends StatefulWidget {
  const _Volume();

  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _open = true),
      onExit: (_) => setState(() => _open = false),
      child: ValueListenableBuilder<double>(
        valueListenable: c.volumeLevel,
        builder: (context, level, _) {
          final can = c.canSetVolume;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: level == 0 ? tr.unmute : tr.mute,
                onPressed: can ? c.toggleMute : null,
                icon: AppIcon(
                  level == 0
                      ? Icons.volume_off_rounded
                      : level < 0.5
                      ? Icons.volume_down_rounded
                      : Icons.volume_up_rounded,
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                // Room past the handle so it never meets the capsule's round end.
                width: _open && can ? 96 : 0,
                child: _open && can
                    ? SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: Theme.of(context).colorScheme.primary,
                          inactiveTrackColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                          thumbColor: Theme.of(context).colorScheme.primary,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6, elevation: 0),
                          overlayShape: SliderComponentShape.noOverlay,
                          padding: const EdgeInsets.only(left: 4, right: 18),
                        ),
                        child: Listener(
                          onPointerSignal: (e) {
                            if (e is PointerScrollEvent) c.nudgeVolume(e.scrollDelta.dy < 0 ? 0.05 : -0.05);
                          },
                          child: Slider(
                            value: level.clamp(0, 1),
                            onChangeStart: (_) => c.volumeDragStarted(),
                            onChanged: c.setVolume,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A phone's player: previous, play and next large in the middle of the picture, as YouTube's app has them.
class VideoCenterControls extends StatelessWidget {
  const VideoCenterControls({super.key});

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final round = IconButton.styleFrom(
      foregroundColor: cs.onSecondaryContainer,
      backgroundColor: cs.secondaryContainer.withValues(alpha: 0.85),
      shape: const CircleBorder(),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          style: round,
          tooltip: tr.previous,
          onPressed: c.previous,
          icon: const AppIcon(Icons.skip_previous_rounded, size: 32),
        ),
        const SizedBox(width: 40),
        PlayerSelect<bool>(
          select: (c) => c.showsPlaying,
          builder: (context, playing, _) => IconButton(
            key: const ValueKey('video-center-play'),
            style: IconButton.styleFrom(
              foregroundColor: cs.onPrimary,
              backgroundColor: cs.primary,
              padding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(playing ? 40 : 24)),
              animationDuration: const Duration(milliseconds: 240),
            ),
            tooltip: playing ? tr.pause : tr.play,
            onPressed: c.togglePlay,
            icon: AppIcon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 48),
          ),
        ),
        const SizedBox(width: 40),
        PlayerSelect<bool>(
          select: (c) => c.hasNext,
          builder: (context, has, _) => IconButton(
            style: round,
            tooltip: tr.next,
            onPressed: has ? c.next : null,
            icon: const AppIcon(Icons.skip_next_rounded, size: 32),
          ),
        ),
      ],
    );
  }
}
