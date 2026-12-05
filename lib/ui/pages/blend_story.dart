import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/blend_session.dart';
import '../../services/language.dart';
import '../widgets/app_icon.dart';
import '../widgets/blend_art.dart';
import '../widgets/controls.dart';

/// The song shown as the one that brings you together: a shared one, else one by an artist you both play.
Track? blendBridgeSong(BlendResult res) {
  if (res.sharedTracks.isNotEmpty) return res.sharedTracks.first;
  for (final e in res.entries) {
    if (e.isMutualArtist) return e.track;
  }
  return res.entries.isEmpty ? null : res.entries.first.track;
}

/// Opens the Blend's story: a few cards to tap through, as when a Spotify Blend is made.
Future<void> showBlendStory(BuildContext context, BlendResult res, {required VoidCallback onPlay}) =>
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black54,
        pageBuilder: (_, _, _) => BlendStory(result: res, onPlay: onPlay),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );

class BlendStory extends StatefulWidget {
  const BlendStory({super.key, required this.result, required this.onPlay});

  final BlendResult result;
  final VoidCallback onPlay;

  @override
  State<BlendStory> createState() => _BlendStoryState();
}

class _BlendStoryState extends State<BlendStory> {
  final _pages = PageController();
  int _page = 0;

  static const _count = 4;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= _count - 1) {
      Navigator.of(context).pop();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final res = widget.result;
    final bridge = blendBridgeSong(res);
    final onCard = cs.onPrimaryContainer;

    Widget card(List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(28, 64, 28, 40),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 720),
        child: Material(
          color: cs.primaryContainer,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _next,
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    card([
                      BlendCover(
                        myName: res.myName,
                        partnerName: res.partnerName,
                        myTrack: res.myTracks.firstOrNull,
                        partnerTrack: res.partnerTracks.firstOrNull,
                        size: 200,
                        radius: 24,
                      ),
                      const SizedBox(height: 28),
                      Text(
                        '${res.myName} × ${res.partnerName}',
                        textAlign: TextAlign.center,
                        style: text.titleLarge?.copyWith(color: onCard, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr.blendStoryReady,
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(color: onCard),
                      ),
                    ]),
                    card([
                      Text(tr.blendStoryMatch, style: text.titleMedium?.copyWith(color: onCard)),
                      const SizedBox(height: 12),
                      Text(
                        '${res.matchPercent}%',
                        style: text.displayLarge?.copyWith(color: onCard, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        res.matchLabel,
                        style: text.titleLarge?.copyWith(color: onCard, fontWeight: FontWeight.w700),
                      ),
                    ]),
                    card([
                      Text(
                        tr.blendStorySong,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(color: onCard),
                      ),
                      const SizedBox(height: 20),
                      if (bridge != null) ...[
                        Artwork(track: bridge, size: 200, radius: 20),
                        const SizedBox(height: 20),
                        Text(
                          bridge.title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleLarge?.copyWith(color: onCard, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          bridge.artist,
                          textAlign: TextAlign.center,
                          style: text.bodyLarge?.copyWith(color: onCard.withValues(alpha: 0.8)),
                        ),
                      ],
                    ]),
                    card([
                      Text(
                        tr.blendStoryArtists,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(color: onCard),
                      ),
                      const SizedBox(height: 20),
                      if (res.sharedArtists.isEmpty)
                        Text(
                          tr.blendStoryNoArtists,
                          textAlign: TextAlign.center,
                          style: text.titleLarge?.copyWith(color: onCard, fontWeight: FontWeight.w700),
                        )
                      else
                        for (final (i, a) in res.sharedArtists.take(5).indexed)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              '${i + 1}  $a',
                              textAlign: TextAlign.center,
                              style: text.headlineSmall?.copyWith(color: onCard, fontWeight: FontWeight.w700),
                            ),
                          ),
                      const SizedBox(height: 32),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: onCard, foregroundColor: cs.primaryContainer),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onPlay();
                        },
                        icon: const AppIcon(Icons.play_arrow_rounded),
                        label: Text(tr.blendPlay),
                      ),
                    ]),
                  ],
                ),
              ),
              Positioned(
                left: 20,
                right: 64,
                top: 26,
                child: Row(
                  children: [
                    for (var i = 0; i < _count; i++)
                      Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: onCard.withValues(alpha: i <= _page ? 0.9 : 0.25),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: IconButton(
                  tooltip: tr.close,
                  color: onCard,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const AppIcon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
