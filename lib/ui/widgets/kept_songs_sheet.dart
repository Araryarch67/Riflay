import 'package:flutter/material.dart';

import '../../services/cache_policy.dart';
import '../../services/language.dart';
import '../../services/play_history.dart';
import '../../services/youtube_audio_source.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'controls.dart' show formatBytes;
import 'frosted.dart';
import 'smooth_scroll.dart';

/// Days left before a song last played at [used] goes under [maxAge], counted up (a song with hours left shows 1).
int daysLeft(DateTime used, Duration maxAge, DateTime now) {
  final left = used.add(maxAge).difference(now);
  return left.isNegative ? 0 : (left.inMinutes / Duration.minutesPerDay).ceil().clamp(1, 1 << 20);
}

/// Kept songs: each with its size and when it goes, to delete one or all.
Future<void> showKeptSongs(BuildContext context) => showAppSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: true,
  backgroundColor: AppColors.elevated,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (context) => const _KeptSongs(),
);

class _KeptSongs extends StatefulWidget {
  const _KeptSongs();
  @override
  State<_KeptSongs> createState() => _KeptSongsState();
}

class _KeptSongsState extends State<_KeptSongs> {
  /// Titles by video id, from the history (a kept song's own file holds none).
  late final _titles = {for (final (song, _, _) in PlayHistory.instance.songs) ?song.videoId: song};

  @override
  Widget build(BuildContext context) {
    final kept = YoutubeAudioSource.kept;
    final policy = CachePolicy.instance;
    final songs = kept.entries..sort((a, b) => b.used.compareTo(a.used));
    final now = DateTime.now();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(tr.keptSongs, style: Theme.of(context).textTheme.titleLarge),
              subtitle: Text(tr.keptSongsLine(songs.length, formatBytes(kept.bytes))),
              trailing: TextButton(
                key: const ValueKey('kept-delete-all'),
                onPressed: songs.isEmpty
                    ? null
                    : () async {
                        await kept.clear();
                        if (mounted) setState(() {});
                      },
                child: Text(tr.keptDeleteAll),
              ),
            ),
            Expanded(
              child: songs.isEmpty
                  ? Center(child: Text(tr.keptSongsEmpty))
                  : SmoothWheel(
                      builder: (_, wheel) => ListView(
                        controller: wheel,
                        children: [
                          for (final s in songs)
                            ListTile(
                              key: ValueKey('kept-${s.key}'),
                              title: Text(
                                _titles[s.key.split(':').last]?.title ?? s.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  ?_titles[s.key.split(':').last]?.artist,
                                  formatBytes(s.size),
                                  switch (policy.maxAge) {
                                    final age? => tr.keptExpiresIn(tr.cacheDays(daysLeft(s.used, age, now))),
                                    null => tr.keptNoExpiry,
                                  },
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: IconButton(
                                tooltip: tr.delete,
                                icon: const AppIcon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  await kept.remove(s.key);
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
