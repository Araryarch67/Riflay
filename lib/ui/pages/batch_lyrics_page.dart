import 'package:flutter/material.dart';

import '../../services/batch_lyrics.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Library › Batch offline lyrics: downloads `.lrc` sidecar files for local tracks.
class BatchLyricsPage extends StatefulWidget {
  const BatchLyricsPage({super.key});

  @override
  State<BatchLyricsPage> createState() => _BatchLyricsPageState();
}

class _BatchLyricsPageState extends State<BatchLyricsPage> {
  final _downloader = BatchLyricsDownloader();
  bool _overwrite = false;

  @override
  void dispose() {
    _downloader.cancel();
    _downloader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final localTracks = [
      for (final t in c.library)
        if (!t.isRemote && t.path != null) t,
    ];

    return PageScaffold(
      title: tr.batchLyricsTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _downloader,
              builder: (context, _) {
                final progress = _downloader.total == 0
                    ? 0.0
                    : (_downloader.processed / _downloader.total).clamp(0.0, 1.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr.batchLyricsSubtitle, style: muted),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr.batchLyricsOverwrite),
                      value: _overwrite,
                      onChanged: _downloader.running ? null : (v) => setState(() => _overwrite = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        FilledButton.icon(
                          onPressed: _downloader.running || localTracks.isEmpty
                              ? null
                              : () => _downloader.run(localTracks, overwriteExisting: _overwrite),
                          icon: const AppIcon(Icons.lyrics_outlined, size: 18),
                          label: Text(tr.batchLyricsStart(localTracks.length)),
                        ),
                        if (_downloader.running) ...[
                          const SizedBox(width: 12),
                          OutlinedButton(onPressed: _downloader.cancel, child: Text(tr.cancel)),
                        ],
                      ],
                    ),
                    if (_downloader.running || _downloader.processed > 0) ...[
                      const SizedBox(height: 20),
                      LinearProgressIndicator(value: _downloader.running ? progress : 1.0),
                      const SizedBox(height: 8),
                      Text(
                        _downloader.running
                            ? '${_downloader.processed} / ${_downloader.total}${_downloader.currentTitle != null ? ' · ${_downloader.currentTitle}' : ''}'
                            : tr.batchLyricsDone(_downloader.downloaded, _downloader.skipped, _downloader.notFound),
                        style: muted,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
