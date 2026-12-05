import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';

import '../../platform/host.dart';

import '../../models/track.dart';
import '../../services/download_files.dart';
import '../../services/layout_prefs.dart';
import '../../services/playlist_covers.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/youtube_importer.dart';
import '../../services/monochrome.dart';
import '../../services/spotiflac.dart';
import 'spotiflac_verification_page.dart';
import '../../services/monochrome_download.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/controls.dart';
import '../widgets/track_row.dart';
import '../ytmusic_edit.dart';
import '../widgets/app_icon.dart';

/// A phone (or a browser) has no file manager to hand a folder to.
bool get _hasFileManager => !(Host.isAndroid || Host.isIOS || Host.isWeb);

/// Opens the file manager at [file] with it selected: Explorer on Windows, Finder on macOS. Linux's file managers
/// don't agree on selecting a file, so its folder opens.
Future<void> _revealInFolder(String file) async {
  try {
    if (Host.isWindows) {
      await Process.start('explorer.exe', ['/select,', file]);
    } else if (Host.isMacOS) {
      await Process.start('open', ['-R', file]);
    } else {
      await launchUrl(Uri.directory(path.dirname(file)));
    }
  } catch (e) {
    debugPrint('Show in folder: $e');
  }
}

enum _DownloadFilter { all, active, completed, failed }

/// What the Downloads page held, now inside Library › Downloaded: the downloads running or done (while there are
/// any), then the downloaded files and the songs whose file went missing. Slivers, for the Library's scroll view.
class DownloadsSection extends StatefulWidget {
  const DownloadsSection({super.key, this.pad = 16});

  final double pad;

  @override
  State<DownloadsSection> createState() => _DownloadsSectionState();
}

class _DownloadsSectionState extends State<DownloadsSection> {
  _DownloadFilter _filter = _DownloadFilter.all;

  @override
  Widget build(BuildContext context) {
    final pad = widget.pad;
    // Only the downloads matter here, not every change of what's playing.
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: c.youtube,
      builder: (context, _) {
        final jobs = c.youtube.jobs;
        final activeJobs = [
          for (final j in jobs)
            if (j.isActive) j,
        ];
        final doneJobs = [
          for (final j in jobs)
            if (j.status == DownloadStatus.done) j,
        ];
        final failedJobs = [
          for (final j in jobs)
            if (!j.isActive && j.status != DownloadStatus.done) j,
        ];
        final visibleJobs = switch (_filter) {
          _DownloadFilter.all => jobs,
          _DownloadFilter.active => activeJobs,
          _DownloadFilter.completed => doneJobs,
          _DownloadFilter.failed => failedJobs,
        };
        final hasFinished = jobs.any((j) => !j.isActive);
        final cs = Theme.of(context).colorScheme;

        Widget filterChip(_DownloadFilter value, String label, IconData icon, {int count = 0}) {
          final selected = _filter == value;
          final fg = selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;
          return FilterChip(
            showCheckmark: false,
            shape: const StadiumBorder(),
            side: BorderSide.none,
            backgroundColor: cs.surfaceContainerHigh,
            selectedColor: cs.primaryContainer,
            avatar: AppIcon(icon, size: 16, color: fg),
            label: Text(
              count > 0 ? '$label ($count)' : label,
              style: text.labelMedium?.copyWith(color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
            selected: selected,
            onSelected: (_) => setState(() => _filter = value),
          );
        }

        return SliverMainAxisGroup(
          slivers: [
            // Status filter chips: All, In progress, Completed, Failed
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      filterChip(_DownloadFilter.all, 'All', Icons.all_inclusive_rounded),
                      const SizedBox(width: 8),
                      filterChip(
                        _DownloadFilter.active,
                        'In progress',
                        Icons.downloading_rounded,
                        count: activeJobs.length,
                      ),
                      const SizedBox(width: 8),
                      filterChip(_DownloadFilter.completed, 'Completed', Icons.check_circle_outline_rounded),
                      const SizedBox(width: 8),
                      filterChip(
                        _DownloadFilter.failed,
                        'Failed',
                        Icons.error_outline_rounded,
                        count: failedJobs.length,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_hasFileManager)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      onPressed: () async => launchUrl(Uri.directory((await YoutubeImporter.downloadsDir()).path)),
                      icon: const AppIcon(Icons.folder_open_rounded),
                      label: Text(tr.openFolder),
                    ),
                  ),
                ),
              ),
            if (visibleJobs.isEmpty && (_filter == _DownloadFilter.all || _filter == _DownloadFilter.active))
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                  child: Card.filled(
                    margin: EdgeInsets.zero,
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(20)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: cs.secondaryContainer,
                            foregroundColor: cs.onSecondaryContainer,
                            child: const AppIcon(Icons.download_done_rounded),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              tr.nothingDownloading,
                              style: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else if (visibleJobs.isNotEmpty) ...[
              if (hasFinished && _filter != _DownloadFilter.active)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: c.youtube.clearFinished,
                        icon: const AppIcon(Icons.clear_all_rounded),
                        label: Text(tr.clearFinished),
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                sliver: SliverList.separated(
                  itemCount: visibleJobs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _JobRow(job: visibleJobs[i]),
                ),
              ),
            ],
            if (_filter != _DownloadFilter.active)
              _DownloadedFiles(
                showCompleted: _filter == _DownloadFilter.all || _filter == _DownloadFilter.completed,
                showMissing: _filter == _DownloadFilter.all || _filter == _DownloadFilter.failed,
              ),
          ],
        );
      },
    );
  }
}

/// How much room the downloads take, and the songs whose file has gone missing.
class _DownloadedFiles extends StatefulWidget {
  const _DownloadedFiles({this.showCompleted = true, this.showMissing = true});

  final bool showCompleted;
  final bool showMissing;

  @override
  State<_DownloadedFiles> createState() => _DownloadedFilesState();
}

class _DownloadedFilesState extends State<_DownloadedFiles> {
  PlayerController? _c;
  DownloadScan? _scan;
  int _scans = 0;
  int _active = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = PlayerScope.read(context);
    if (identical(c, _c)) return;
    _c?.libraryRevision.removeListener(_refresh);
    _c?.youtube.removeListener(_onJobs);
    _c = c
      ..libraryRevision.addListener(_refresh)
      ..youtube.addListener(_onJobs);
    _active = c.youtube.activeCount;
    _refresh();
  }

  @override
  void dispose() {
    _c?.libraryRevision.removeListener(_refresh);
    _c?.youtube.removeListener(_onJobs);
    super.dispose();
  }

  /// A finished download can put back a file the library already lists, which
  /// doesn't change the library: look again whenever a job starts or ends, not
  /// on every progress tick.
  void _onJobs() {
    final active = _c!.youtube.activeCount;
    if (active == _active) return;
    _active = active;
    _refresh();
  }

  Future<void> _refresh() async {
    final c = _c;
    if (c == null) return;
    final mine = ++_scans;
    final scan = await scanDownloads(downloadedFrom(c.library));
    // A newer look is under way, or the page is gone.
    if (!mounted || mine != _scans) return;
    setState(() => _scan = scan);
  }

  void _downloadAgain(List<Track> songs) {
    final c = _c!;
    for (final t in songs) {
      if (MonochromeLink.parse(t.sourceUrl ?? '') case final link? when link.kind == 'track') {
        final source = Monochrome.track({'id': link.id, 'title': t.title, 'artist': t.artist, 'albumTitle': t.album});
        if (source == null) continue;
        if (c.youtube.jobFor(MonochromeDownload.jobId(source))?.status == DownloadStatus.done) {
          c.youtube.clearFinished();
        }
        c.youtube.enqueueTracks([source]);
        continue;
      }
      final id = youtubeVideoIdOf(t.sourceUrl);
      if (id == null) continue;
      // A finished job of this song would make the importer skip it.
      if (c.youtube.jobFor(id)?.status == DownloadStatus.done) c.youtube.clearFinished();
      c.youtube.enqueueTracks([Track.youtube(videoId: id, title: t.title, artist: t.artist)]);
    }
  }

  void _remove(List<Track> songs) {
    for (final t in songs) {
      unawaited(_c!.removeTrack(t));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: LayoutPrefs.instance, builder: (context, _) => _files(context));
  }

  Widget _files(BuildContext context) {
    final scan = _scan;
    if (scan == null) return const SliverToBoxAdapter(child: SizedBox.shrink());
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    const pad = 16.0; // the Library's own margin
    final missing = scan.missing;
    final found = downloadedFrom(_c!.library).where((t) => !missing.contains(t));
    final preferences = LayoutPrefs.instance;
    const pinKey = PlaylistCovers.downloadsKey;
    final pins = preferences.pinnedTracks[pinKey] ?? const <String>{};
    final files = [...found.where((t) => pins.contains(t.id)), ...found.where((t) => !pins.contains(t.id))];
    final cs = Theme.of(context).colorScheme;
    return SliverMainAxisGroup(
      slivers: [
        if (widget.showCompleted && scan.bytes > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: ShapeDecoration(
                    color: cs.secondaryContainer.withValues(alpha: 0.7),
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(Icons.storage_rounded, size: 16, color: cs.onSecondaryContainer),
                      const SizedBox(width: 8),
                      Text(
                        tr.downloadsUse(formatFileSize(scan.bytes)),
                        style: text.labelLarge?.copyWith(color: cs.onSecondaryContainer),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (widget.showCompleted && files.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 12),
              child: Card.filled(
                margin: EdgeInsets.zero,
                color: cs.surfaceContainerLow,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    title: Text(
                      '${tr.downloaded} (${files.length})',
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    children: [
                      ListTile(
                        leading: const AppIcon(Icons.playlist_add_rounded),
                        title: Text(tr.addAllToPlaylist),
                        onTap: () => addToPlaylist(context, files),
                      ),
                      ListTile(
                        leading: const AppIcon(Icons.delete_sweep_outlined),
                        title: Text(tr.deleteAllDownloads),
                        onTap: () async {
                          final c = _c!;
                          if (!await confirmDialog(
                            context,
                            title: tr.deleteAllDownloads,
                            body: tr.songsPlural(files.length),
                            confirmLabel: tr.delete,
                            destructive: true,
                          )) {
                            return;
                          }
                          final failed = await c.deleteDownloads(files);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(failed > 0 ? tr.removedFileNotDeleted : tr.downloadDeleted)),
                            );
                          }
                        },
                      ),
                      for (final t in files)
                        ListTile(
                          title: Text(t.title),
                          subtitle: Text(
                            t.path == null ? t.artist : path.basename(t.path!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _c!.playList(files, files.indexOf(t)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: pins.contains(t.id) ? tr.unpinTrack : tr.pinTrack,
                                isSelected: pins.contains(t.id),
                                selectedIcon: const AppIcon(Icons.push_pin_rounded),
                                icon: const AppIcon(Icons.push_pin_outlined),
                                onPressed: () => preferences.toggleTrackPin(pinKey, t.id),
                              ),
                              if (_hasFileManager && t.path != null)
                                IconButton(
                                  tooltip: tr.showInFolder,
                                  icon: const AppIcon(Icons.folder_open_outlined),
                                  onPressed: () => _revealInFolder(t.path!),
                                ),
                              IconButton(
                                tooltip: tr.delete,
                                icon: const AppIcon(Icons.delete_outline),
                                onPressed: () => confirmDeleteDownload(context, _c!, t),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        if (widget.showMissing && missing.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(tr.missingFiles, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  TextButton(onPressed: () => _downloadAgain(missing), child: Text(tr.downloadAllAgain)),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                    onPressed: () => _remove(missing),
                    child: Text(tr.removeAllFromLibrary),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
              child: Text(tr.missingFilesBody, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(shell.compact ? 8 : 16, 0, shell.compact ? 8 : 16, 16),
            sliver: SliverList.builder(
              itemCount: missing.length,
              itemBuilder: (context, i) => _MissingRow(
                track: missing[i],
                onDownload: () => _downloadAgain([missing[i]]),
                onRemove: () => _remove([missing[i]]),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MissingRow extends StatelessWidget {
  const _MissingRow({required this.track, required this.onDownload, required this.onRemove});

  final Track track;
  final VoidCallback onDownload;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(tooltip: tr.downloadAgain, onPressed: onDownload, icon: const AppIcon(Icons.refresh_rounded)),
          IconButton(
            tooltip: tr.removeFromLibrary,
            onPressed: onRemove,
            icon: const AppIcon(Icons.remove_circle_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.job});

  final DownloadJob job;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final status = switch (job.status) {
      DownloadStatus.queued => tr.waiting,
      DownloadStatus.downloading =>
        job.quality == null
            ? tr.preparing
            : job.phase != DownloadPhase.downloading
            ? [job.phase.label, job.quality].join(' • ')
            : [
                job.quality,
                if (job.totalBytes != null) tr.bytesOf(formatBytes(job.receivedBytes), formatBytes(job.totalBytes!)),
                if (job.bytesPerSecond != null) '${formatBytes(job.bytesPerSecond!)}/s',
                if (job.eta case final eta?) formatEta(eta),
              ].join(' • '),
      DownloadStatus.done => [
        tr.addedToLibrary,
        ?job.quality,
        if (job.totalBytes != null) formatBytes(job.totalBytes!),
      ].join(' • '),
      DownloadStatus.failed => job.error ?? tr.downloadFailedTryAgain,
      DownloadStatus.cancelled => tr.cancelled,
    };
    final statusColor = switch (job.status) {
      DownloadStatus.failed => Theme.of(context).colorScheme.error,
      DownloadStatus.done =>
        Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8CDB9E) : const Color(0xFF21683A),
      _ => AppColors.textSecondary,
    };
    final cs = Theme.of(context).colorScheme;
    final track = job.track;

    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        hoverColor: job.status == DownloadStatus.done ? statusColor.withValues(alpha: .10) : null,
        onTap: track == null ? null : () => c.playList([track], 0, from: tr.downloaded),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 88,
                  height: 50,
                  child: Image.network(
                    job.thumbnailUrl,
                    // Decoded at the size shown, not YouTube's 480 or 1280 px.
                    cacheWidth: (96 * MediaQuery.devicePixelRatioOf(context)).round(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ColoredBox(color: cs.surfaceContainerHighest),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (job.status == DownloadStatus.done) ...[
                          AppIcon(Icons.check_circle_outline_rounded, color: statusColor, size: 15),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Text(
                            status,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(color: statusColor),
                          ),
                        ),
                      ],
                    ),
                    if (job.status == DownloadStatus.downloading) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: job.quality == null || job.phase != DownloadPhase.downloading ? null : job.progress,
                        minHeight: 4,
                        color: cs.primary,
                        backgroundColor: cs.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (job.status == DownloadStatus.failed && job.extensionTrack != null)
                IconButton.filledTonal(
                  tooltip: tr.spotiflacVerify,
                  icon: const AppIcon(Icons.open_in_browser_rounded),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final provider =
                          job.extensionDownloader ?? Spotiflac.instance.downloadProviderOf(job.extensionTrack!);
                      if (!context.mounted) return;
                      final verified = await showSpotiflacVerification(
                        context,
                        job.extensionTrack!,
                        provider: provider,
                      );
                      if (verified) c.youtube.retry(job);
                    } catch (_) {
                      messenger.showSnackBar(SnackBar(content: Text(tr.spotiflacFailed)));
                    }
                  },
                ),
              switch (job.status) {
                DownloadStatus.queued || DownloadStatus.downloading => IconButton.filledTonal(
                  tooltip: tr.cancel,
                  onPressed: () => c.youtube.cancel(job),
                  icon: const AppIcon(Icons.close_rounded),
                ),
                DownloadStatus.failed || DownloadStatus.cancelled => IconButton.filledTonal(
                  tooltip: tr.retry,
                  onPressed: () => c.youtube.retry(job),
                  icon: const AppIcon(Icons.refresh_rounded),
                ),
                DownloadStatus.done => IconButton.filledTonal(
                  tooltip: tr.play,
                  onPressed: () => c.playList([track!], 0, from: tr.downloaded),
                  icon: const AppIcon(Icons.play_arrow_rounded),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

/// Toolbar button that shows a progress ring while imports are running.
class DownloadsButton extends StatelessWidget {
  const DownloadsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final shell = ShellScope.of(context);
    return ListenableBuilder(
      listenable: c.youtube,
      builder: (context, _) {
        final progress = c.youtube.activeProgress;
        return IconButton(
          tooltip: progress == null ? tr.navDownloads : tr.downloadingCount(c.youtube.activeCount),
          onPressed: shell.openDownloads,
          icon: progress == null
              ? const AppIcon(Icons.download_rounded)
              : SizedBox.square(
                  dimension: 22,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: progress == 0 ? null : progress,
                        strokeWidth: 2.2,
                        color: AppColors.accent,
                        backgroundColor: AppColors.hover,
                      ),
                      AppIcon(Icons.arrow_downward_rounded, size: 13, color: AppColors.textPrimary),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
