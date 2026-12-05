import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/replaygain_scanner.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Library › ReplayGain scanner: batch-measures local audio files (EBU R128 LUFS) and writes
/// standard REPLAYGAIN_TRACK_GAIN / REPLAYGAIN_ALBUM_GAIN tags without re-encoding.
class ReplayGainScannerPage extends StatefulWidget {
  const ReplayGainScannerPage({super.key});

  @override
  State<ReplayGainScannerPage> createState() => _ReplayGainScannerPageState();
}

class _ReplayGainScannerPageState extends State<ReplayGainScannerPage> {
  final _scanner = ReplayGainScanner();
  bool _writeTags = true;
  bool _includeAlbum = true;

  @override
  void dispose() {
    _scanner.cancel();
    _scanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final localTracks = [
      for (final t in c.library)
        if (!t.isRemote && ReplayGainScanner.canProcessPath(t.path)) t,
    ];

    return PageScaffold(
      title: tr.replayGainScannerTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _scanner,
              builder: (context, _) {
                final progress = _scanner.total == 0 ? 0.0 : (_scanner.processed / _scanner.total).clamp(0.0, 1.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr.replayGainScannerSummary, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr.replayGainWriteTags),
                      subtitle: Text(tr.replayGainWriteTagsSubtitle, style: muted),
                      value: _writeTags,
                      onChanged: _scanner.running ? null : (v) => setState(() => _writeTags = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr.replayGainAlbumGain),
                      subtitle: Text(tr.replayGainAlbumGainSubtitle, style: muted),
                      value: _includeAlbum,
                      onChanged: _scanner.running ? null : (v) => setState(() => _includeAlbum = v),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        FilledButton.icon(
                          onPressed: _scanner.running || localTracks.isEmpty
                              ? null
                              : () => _scanner.run(localTracks, writeTags: _writeTags, includeAlbumGain: _includeAlbum),
                          icon: const AppIcon(Icons.graphic_eq_rounded, size: 18),
                          label: Text(tr.replayGainScanLibrary(localTracks.length)),
                        ),
                        if (_scanner.running) ...[
                          const SizedBox(width: 12),
                          OutlinedButton(onPressed: _scanner.cancel, child: Text(tr.cancel)),
                        ],
                      ],
                    ),
                    if (_scanner.running || _scanner.processed > 0) ...[
                      const SizedBox(height: 20),
                      LinearProgressIndicator(value: _scanner.running ? progress : 1.0),
                      const SizedBox(height: 8),
                      Text(
                        _scanner.running
                            ? '${_scanner.processed} / ${_scanner.total}${_scanner.currentTitle != null ? ' · ${_scanner.currentTitle}' : ''}'
                            : tr.replayGainDone(_scanner.succeededCount, _scanner.failedCount),
                        style: muted,
                      ),
                    ],
                    if (_scanner.fatalError != null) ...[
                      const SizedBox(height: 12),
                      Text(_scanner.fatalError!, style: text.bodySmall?.copyWith(color: cs.error)),
                    ],
                    if (_scanner.results.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      for (final item in _scanner.results)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: AppIcon(
                            item.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                            color: item.ok ? cs.primary : cs.error,
                            size: 20,
                          ),
                          title: Text(item.track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            item.ok
                                ? '${item.measurement!.integratedLufs.toStringAsFixed(1)} LUFS · ${item.measurement!.trackGainTag}'
                                      '${item.measurement!.albumGainTag != null ? ' (Album ${item.measurement!.albumGainTag})' : ''}'
                                : item.error ?? '',
                            style: muted,
                          ),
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
