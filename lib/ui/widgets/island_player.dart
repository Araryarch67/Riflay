import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/player_controller.dart';
import 'app_icon.dart';
import 'controls.dart';

/// The phone island's player, opened by a long press on the island (or around the camera): the song's cover,
/// title and artist, previous / play / next and its progress, white on the island's black whatever the theme.
class IslandPlayer extends StatelessWidget {
  const IslandPlayer({super.key, this.onUsed});

  /// A button was pressed: the island stays open a while longer.
  final VoidCallback? onUsed;

  /// Whether there is a song to show (otherwise a long press opens nothing).
  static bool available(BuildContext context) => PlayerScope.read(context).currentTrack != null;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    return PlayerSelect<({Object? track, bool playing, bool hasNext})>(
      select: (c) => (track: c.currentTrack, playing: c.showsPlaying, hasNext: c.hasNext),
      builder: (context, s, _) {
        final track = c.currentTrack;
        if (track == null) return const SizedBox.shrink();
        final text = Theme.of(context).textTheme;
        void use(Future<void> Function() action) {
          onUsed?.call();
          action().ignore();
        }

        Widget button(IconData icon, String tip, VoidCallback? onPressed, {double size = 26}) => IconButton(
          tooltip: tip,
          onPressed: onPressed,
          color: Colors.white,
          disabledColor: Colors.white38,
          icon: AppIcon(icon, size: size),
        );

        return Padding(
          key: const ValueKey('island-player'),
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Artwork(track: track, size: 44, radius: 0),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  button(Icons.skip_previous_rounded, tr.previous, () => use(c.previous)),
                  button(
                    s.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    s.playing ? tr.pause : tr.play,
                    () => use(c.togglePlay),
                    size: 32,
                  ),
                  button(Icons.skip_next_rounded, tr.next, s.hasNext ? () => use(c.next) : null),
                ],
              ),
              Padding(padding: const EdgeInsets.fromLTRB(4, 6, 10, 4), child: _Progress(c)),
            ],
          ),
        );
      },
    );
  }
}

/// The song's progress, read twice a second while the island is open (nothing runs once it closes).
class _Progress extends StatefulWidget {
  const _Progress(this.c);

  final PlayerController c;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.c.duration?.inMilliseconds ?? 0;
    final at = widget.c.position.inMilliseconds;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: total > 0 ? (at / total).clamp(0.0, 1.0) : 0,
        minHeight: 3,
        color: Colors.white,
        backgroundColor: Colors.white24,
      ),
    );
  }
}
