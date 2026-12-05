import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../models/track.dart';
import '../../services/folder_watch.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/player_controller.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../ytmusic_edit.dart' show addToPlaylist;
import '../widgets/marquee_text.dart';
import '../widgets/track_row.dart';
import '../widgets/app_icon.dart';

/// A node in the virtual file-explorer tree built from local library tracks and watched folders.
class ExplorerFolderNode {
  ExplorerFolderNode({
    required this.path,
    required this.name,
    this.parentPath,
    required this.subfolders,
    required this.files,
    required this.totalTrackCount,
  });

  final String path;
  final String name;
  final String? parentPath;
  final List<ExplorerFolderNode> subfolders;
  final List<Track> files;
  final int totalTrackCount;

  List<Track> collectAllTracks() {
    final result = <Track>[...files];
    for (final sub in subfolders) {
      result.addAll(sub.collectAllTracks());
    }
    return result;
  }
}

/// Builds a hierarchical directory tree from local tracks and watched folders so users can
/// browse their device music like a file explorer without tedious empty system prefixes.
class LocalExplorerTree {
  LocalExplorerTree._(this.roots, this.byPath, this.allLocalTracks);

  final List<ExplorerFolderNode> roots;
  final Map<String, ExplorerFolderNode> byPath;
  final List<Track> allLocalTracks;

  static LocalExplorerTree build(Iterable<Track> library, List<String> watchedFolders) {
    final localTracks = <Track>[
      for (final t in library)
        if (t.path != null && !t.isRemote) t,
    ];
    if (localTracks.isEmpty && watchedFolders.isEmpty) {
      return LocalExplorerTree._(const [], const {}, const []);
    }

    // Group tracks by their immediate directory.
    final filesByDir = <String, List<Track>>{};
    for (final t in localTracks) {
      final dir = p.normalize(p.dirname(t.path!));
      (filesByDir[dir] ??= []).add(t);
    }

    // Roots by a key as equal as p.equals sees them, found by walking up from a folder: comparing every folder
    // with every root was quadratic (a library outside the user's folder has a root per album).
    String key(String path) => p.style == p.Style.windows ? path.toLowerCase() : path;
    String? rootOf(Map<String, String> roots, String dir) {
      for (var d = dir;;) {
        if (roots[key(d)] case final root?) return root;
        final up = p.dirname(d);
        if (up == d) return null;
        d = up;
      }
    }

    // Determine clean top-level roots.
    final rawRoots = <String, String>{for (final w in watchedFolders) key(p.normalize(w)): p.normalize(w)};
    for (final dir in filesByDir.keys) {
      if (rootOf(rawRoots, dir) == null) {
        final root = _smartRootFor(dir);
        rawRoots.putIfAbsent(key(root), () => root);
      }
    }

    // Deduplicate nested roots: if root B is inside root A, A owns the subtree.
    final sortedRoots = rawRoots.values.toList()..sort((a, b) => a.length.compareTo(b.length));
    final topRoots = <String>[];
    final topByKey = <String, String>{};
    for (final r in sortedRoots) {
      if (rootOf(topByKey, r) != null) continue;
      topRoots.add(r);
      topByKey[key(r)] = r;
    }

    // Build parent -> child adjacency across all directories that hold tracks.
    final childrenByDir = <String, Set<String>>{for (final r in topRoots) r: <String>{}};
    final parentByDir = <String, String?>{for (final r in topRoots) r: null};

    for (final dir in filesByDir.keys) {
      final owner = rootOf(topByKey, dir);
      if (owner == null) {
        topRoots.add(dir);
        topByKey[key(dir)] = dir;
        childrenByDir[dir] = <String>{};
        parentByDir[dir] = null;
        continue;
      }
      var cur = dir;
      while (!p.equals(cur, owner)) {
        final parent = p.normalize(p.dirname(cur));
        if (p.equals(parent, cur)) break;
        childrenByDir.putIfAbsent(parent, () => <String>{}).add(cur);
        childrenByDir.putIfAbsent(cur, () => <String>{});
        parentByDir[cur] = parent;
        cur = parent;
      }
    }

    final byPath = <String, ExplorerFolderNode>{};

    ExplorerFolderNode buildNode(String path) {
      final childPaths = (childrenByDir[path] ?? const <String>{}).toList()
        ..sort((a, b) => _displayName(a).toLowerCase().compareTo(_displayName(b).toLowerCase()));
      final subNodes = [for (final c in childPaths) buildNode(c)];
      final files = List<Track>.of(filesByDir[path] ?? const <Track>[])..sort(_compareTracks);
      var total = files.length;
      for (final sub in subNodes) {
        total += sub.totalTrackCount;
      }
      final node = ExplorerFolderNode(
        path: path,
        name: _displayName(path),
        parentPath: parentByDir[path],
        subfolders: subNodes,
        files: files,
        totalTrackCount: total,
      );
      byPath[path] = node;
      return node;
    }

    final rootNodes = [for (final r in topRoots) buildNode(r)]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final sortedAll = List<Track>.of(localTracks)..sort(_compareTracks);
    return LocalExplorerTree._(rootNodes, byPath, sortedAll);
  }

  /// Collapses verbose OS home/storage prefixes into clean top-level folder names (e.g. `Music`, `Download`).
  static String _smartRootFor(String dir) {
    final norm = p.normalize(dir);
    final parts = p.split(norm);
    // Android: /storage/emulated/0/<Folder>/... -> /storage/emulated/0/<Folder>
    if (parts.length >= 5 && parts[0] == '/' && parts[1] == 'storage' && parts[2] == 'emulated' && parts[3] == '0') {
      return p.joinAll(parts.take(5));
    }
    // Android SD card: /storage/<UUID>/<Folder>/... -> /storage/<UUID>/<Folder>
    if (parts.length >= 4 && parts[0] == '/' && parts[1] == 'storage' && parts[2] != 'emulated') {
      return p.joinAll(parts.take(4));
    }
    // Windows: C:\Users\<Name>\<Folder>\... -> C:\Users\<Name>\<Folder>
    if (parts.length >= 4 && parts[1].toLowerCase() == 'users') {
      return p.joinAll(parts.take(4));
    }
    // macOS / Linux: /Users/<Name>/<Folder> or /home/<Name>/<Folder>
    if (parts.length >= 4 && parts[0] == '/' && (parts[1] == 'Users' || parts[1] == 'home')) {
      return p.joinAll(parts.take(4));
    }
    return norm;
  }

  static String _displayName(String path) {
    final base = p.basename(path);
    return base.isEmpty ? path : base;
  }

  static int _compareTracks(Track a, Track b) {
    final disc = (a.discNumber ?? 0).compareTo(b.discNumber ?? 0);
    if (disc != 0) return disc;
    final num = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
    if (num != 0) return num;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  /// Breadcrumb trail from the top-level root down to [currentPath].
  List<ExplorerFolderNode> breadcrumbs(String? currentPath) {
    if (currentPath == null) return const [];
    final trail = <ExplorerFolderNode>[];
    var cur = byPath[currentPath];
    while (cur != null) {
      trail.add(cur);
      cur = cur.parentPath == null ? null : byPath[cur.parentPath!];
    }
    return trail.reversed.toList();
  }
}

/// Runs [PlayerController.autoScanDeviceMusic] with clean SnackBar feedback.
Future<void> runLocalAutoScan(BuildContext context, PlayerController c) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await c.autoScanDeviceMusic();
    if (!context.mounted) return;
    final message = result.added > 0
        ? '${tr.addedSongsCount(result.added)} (${result.foldersWithMusic} ${tr.musicFolders.toLowerCase()})'
        : '${tr.local}: ${tr.songsCount(c.library.where((t) => t.path != null && !t.isRemote).length)} (${result.foldersWithMusic} ${tr.musicFolders.toLowerCase()})';
    messenger.showSnackBar(SnackBar(content: Text(message)));
  } on MusicPermissionDenied {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(tr.allowReadMusic)));
  } catch (e) {
    debugPrint('Auto scan failed: $e');
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(tr.couldntAddMusic)));
  }
}

/// File Explorer sliver section rendered inside Library when [LibraryFilter.local] is active.
class LocalFileExplorerSliver extends StatefulWidget {
  const LocalFileExplorerSliver({
    super.key,
    required this.player,
    required this.query,
    required this.dense,
    required this.bottomPadding,
  });

  final PlayerController player;
  final String query;
  final bool dense;
  final double bottomPadding;

  @override
  State<LocalFileExplorerSliver> createState() => _LocalFileExplorerSliverState();
}

class _LocalFileExplorerSliverState extends State<LocalFileExplorerSliver> {
  String? _currentPath;
  bool _flatAllFiles = false;
  // Shared: the sidebar's Library and the Library page both show this tab.
  static LocalExplorerTree? _tree;
  static Object? _treeKey;

  @override
  Widget build(BuildContext context) {
    final c = widget.player;
    final shell = ShellScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // Built once per library and folder list: a big library took 100 ms, and this builds again on every change.
    // The library list is a new one whenever it changes.
    final key = (c.library, FolderWatch.instance.folders.join('\u0000'));
    if (key != _treeKey) {
      _treeKey = key;
      _tree = LocalExplorerTree.build(c.library, FolderWatch.instance.folders);
    }
    final tree = _tree!;

    // If the open folder disappeared after a rescan, fall back to root.
    if (_currentPath != null && !tree.byPath.containsKey(_currentPath)) {
      _currentPath = null;
    }

    final hPad = widget.dense ? 8.0 : 16.0;

    // Empty state when there are no local files or folders yet.
    if (tree.roots.isEmpty && tree.allLocalTracks.isEmpty) {
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(hPad, 8, hPad, widget.bottomPadding + 16),
        sliver: SliverToBoxAdapter(
          child: Card.filled(
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(24)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(20)),
                    child: AppIcon(Icons.folder_open_rounded, size: 32, color: cs.onPrimaryContainer),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    tr.musicOnDevice,
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr.localEmpty,
                    style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ValueListenableBuilder<bool>(
                    valueListenable: c.autoScanning,
                    builder: (context, scanning, _) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: scanning ? null : () => runLocalAutoScan(context, c),
                          icon: scanning
                              ? SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary),
                                )
                              : const AppIcon(Icons.radar_rounded, size: 18),
                          label: Text(scanning ? 'Scanning...' : 'Auto scan'),
                        ),
                        if (shell.addFolder != null)
                          FilledButton.tonalIcon(
                            onPressed: shell.addFolder,
                            icon: const AppIcon(Icons.create_new_folder_outlined, size: 18),
                            label: Text(tr.addFolder),
                          ),
                        OutlinedButton.icon(
                          onPressed: shell.addFiles,
                          icon: const AppIcon(Icons.audio_file_outlined, size: 18),
                          label: Text(tr.addSongs),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Search mode: filter both folders and local tracks.
    final query = widget.query;
    if (query.isNotEmpty) {
      final matchingFolders = [
        for (final node in tree.byPath.values)
          if (node.name.toLowerCase().contains(query)) node,
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      final matchingFiles = [
        for (final t in tree.allLocalTracks)
          if (t.title.toLowerCase().contains(query) ||
              t.artist.toLowerCase().contains(query) ||
              (t.album?.toLowerCase().contains(query) ?? false) ||
              (t.path != null && p.basename(t.path!).toLowerCase().contains(query)))
            t,
      ];
      return SliverMainAxisGroup(
        slivers: [
          if (matchingFolders.isEmpty && matchingFiles.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad + 8, 24, hPad + 8, widget.bottomPadding + 16),
              sliver: SliverToBoxAdapter(
                child: Text(tr.noLibraryMatches, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
              ),
            ),
          if (matchingFolders.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 8),
              sliver: SliverList.builder(
                itemCount: matchingFolders.length,
                itemBuilder: (context, i) => _ExplorerFolderTile(
                  node: matchingFolders[i],
                  showPath: true,
                  onOpen: () => setState(() {
                    _flatAllFiles = false;
                    _currentPath = matchingFolders[i].path;
                  }),
                  onPlay: () => _playFolder(shell, c, matchingFolders[i], shuffled: false),
                  onShuffle: () => _playFolder(shell, c, matchingFolders[i], shuffled: true),
                ),
              ),
            ),
          if (matchingFiles.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, widget.bottomPadding + 16),
              sliver: SliverList.builder(
                itemCount: matchingFiles.length,
                itemBuilder: (context, i) => TrackRow(
                  track: matchingFiles[i],
                  onTap: () => shell.playAndOpen(() => c.playList(matchingFiles, i, from: tr.local)),
                ),
              ),
            ),
        ],
      );
    }

    final currentNode = _currentPath == null ? null : tree.byPath[_currentPath!];
    final subfolders = _flatAllFiles ? const <ExplorerFolderNode>[] : (currentNode?.subfolders ?? tree.roots);
    final files = _flatAllFiles ? tree.allLocalTracks : (currentNode?.files ?? const <Track>[]);
    final playableTracks = _flatAllFiles
        ? tree.allLocalTracks
        : (currentNode != null ? currentNode.collectAllTracks() : tree.allLocalTracks);
    final crumbs = tree.breadcrumbs(_currentPath);

    return SliverMainAxisGroup(
      slivers: [
        // Explorer navigation & toolbar card
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 10),
          sliver: SliverToBoxAdapter(
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: cs.surfaceContainerLow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Full-width Material 3 breadcrumb path bar with soft edge fade
                    Row(
                      children: [
                        if (!_flatAllFiles && _currentPath != null) ...[
                          IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(32, 32),
                              fixedSize: const Size(32, 32),
                              padding: EdgeInsets.zero,
                            ),
                            tooltip: tr.folderUp,
                            onPressed: () => setState(() => _currentPath = currentNode?.parentPath),
                            icon: const AppIcon(Icons.arrow_upward_rounded, size: 17),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: ShaderMask(
                            shaderCallback: (bounds) => LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: crumbs.isNotEmpty
                                  ? const [Colors.transparent, Colors.white, Colors.white]
                                  : const [Colors.white, Colors.white, Colors.white],
                              stops: const [0.0, 0.08, 1.0],
                            ).createShader(bounds),
                            blendMode: BlendMode.dstIn,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              reverse: crumbs.isNotEmpty,
                              padding: EdgeInsets.only(left: crumbs.isNotEmpty ? 10 : 0),
                              child: Row(
                                children: [
                                  _BreadcrumbChip(
                                    icon: Icons.sd_storage_rounded,
                                    label: tr.local,
                                    active: !_flatAllFiles && _currentPath == null,
                                    onTap: () => setState(() {
                                      _flatAllFiles = false;
                                      _currentPath = null;
                                    }),
                                  ),
                                  if (!_flatAllFiles)
                                    for (final (idx, node) in crumbs.indexed) ...[
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 2),
                                        child: AppIcon(
                                          Icons.chevron_right_rounded,
                                          size: 16,
                                          color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                                        ),
                                      ),
                                      _BreadcrumbChip(
                                        label: node.name,
                                        active: idx == crumbs.length - 1,
                                        onTap: () => setState(() => _currentPath = node.path),
                                      ),
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.35)),
                    const SizedBox(height: 6),
                    // Row 2: Summary + Play / Shuffle + Explorer/All toggle
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _flatAllFiles
                                ? tr.songsCount(files.length)
                                : [
                                    if (subfolders.isNotEmpty) tr.foldersCount(subfolders.length),
                                    tr.songsCount(playableTracks.length),
                                  ].join(' • '),
                            style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.dense) ...[
                          ValueListenableBuilder<bool>(
                            valueListenable: c.autoScanning,
                            builder: (context, scanning, _) => IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: tr.autoScan,
                              onPressed: scanning ? null : () => runLocalAutoScan(context, c),
                              icon: scanning
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const AppIcon(Icons.radar_rounded, size: 18),
                            ),
                          ),
                          if (shell.addFolder != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: tr.addFolder,
                              onPressed: shell.addFolder,
                              icon: const AppIcon(Icons.create_new_folder_outlined, size: 18),
                            ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: tr.addSongs,
                            onPressed: shell.addFiles,
                            icon: const AppIcon(Icons.audio_file_outlined, size: 18),
                          ),
                        ],
                        if (playableTracks.isNotEmpty) ...[
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                              minimumSize: const Size(0, 32),
                            ),
                            onPressed: () => shell.playAndOpen(
                              () => c.playList(playableTracks, 0, from: currentNode?.name ?? tr.local),
                            ),
                            icon: const AppIcon(Icons.play_arrow_rounded, size: 18),
                            label: Text(tr.play),
                          ),
                          const SizedBox(width: 2),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: tr.shufflePlay,
                            onPressed: () {
                              final start = math.Random().nextInt(playableTracks.length);
                              shell.playAndOpen(
                                () => c.playList(
                                  playableTracks,
                                  start,
                                  from: currentNode?.name ?? tr.local,
                                  shuffled: true,
                                ),
                              );
                            },
                            icon: const AppIcon(Icons.shuffle_rounded, size: 18),
                          ),
                        ],
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: _flatAllFiles ? 'Folder explorer' : tr.allSongs,
                          isSelected: _flatAllFiles,
                          onPressed: () => setState(() => _flatAllFiles = !_flatAllFiles),
                          icon: const AppIcon(Icons.folder_outlined, size: 18),
                          selectedIcon: const AppIcon(Icons.music_note_rounded, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Subfolders section
        if (subfolders.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, files.isEmpty ? widget.bottomPadding + 16 : 6),
            sliver: SliverList.builder(
              itemCount: subfolders.length,
              itemBuilder: (context, i) => _ExplorerFolderTile(
                node: subfolders[i],
                showPath: _currentPath == null,
                onOpen: () => setState(() => _currentPath = subfolders[i].path),
                onPlay: () => _playFolder(shell, c, subfolders[i], shuffled: false),
                onShuffle: () => _playFolder(shell, c, subfolders[i], shuffled: true),
              ),
            ),
          ),

        // Divider label between folders and files when both exist
        if (subfolders.isNotEmpty && files.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPad + 8, 6, hPad + 8, 4),
            sliver: SliverToBoxAdapter(
              child: Text(
                tr.songs,
                style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
              ),
            ),
          ),

        // Audio files section
        if (files.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, widget.bottomPadding + 16),
            sliver: SliverList.builder(
              itemCount: files.length,
              itemBuilder: (context, i) => TrackRow(
                track: files[i],
                onTap: () => shell.playAndOpen(() => c.playList(files, i, from: currentNode?.name ?? tr.local)),
              ),
            ),
          ),
      ],
    );
  }

  void _playFolder(ShellScope shell, PlayerController c, ExplorerFolderNode node, {required bool shuffled}) {
    final tracks = node.collectAllTracks();
    if (tracks.isEmpty) return;
    final start = shuffled ? math.Random().nextInt(tracks.length) : 0;
    shell.playAndOpen(() => c.playList(tracks, start, from: node.name, shuffled: shuffled));
  }
}

class _BreadcrumbChip extends StatelessWidget {
  const _BreadcrumbChip({this.icon, required this.label, required this.active, required this.onTap});

  final IconData? icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = active ? cs.onPrimaryContainer : cs.onSurfaceVariant;
    return Material(
      color: active ? cs.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        hoverColor: cs.surfaceContainerHigh,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: active ? 12 : 6, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[AppIcon(icon, size: 15, color: fg), const SizedBox(width: 5)],
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: fg, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplorerFolderTile extends StatelessWidget {
  const _ExplorerFolderTile({
    required this.node,
    required this.showPath,
    required this.onOpen,
    required this.onPlay,
    required this.onShuffle,
  });

  final ExplorerFolderNode node;
  final bool showPath;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final subtitleParts = <String>[
      if (node.subfolders.isNotEmpty) tr.foldersCount(node.subfolders.length),
      tr.songsCount(node.totalTrackCount),
    ];
    final subtitle = subtitleParts.join(' • ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        borderRadius: LayoutPrefs.corner(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withValues(alpha: 0.75),
                    borderRadius: LayoutPrefs.corner(12),
                  ),
                  child: AppIcon(
                    node.subfolders.isNotEmpty ? Icons.folder_copy_rounded : Icons.folder_rounded,
                    color: cs.onPrimaryContainer,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarqueeText(
                        node.name,
                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        whilePaused: true,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        showPath ? '$subtitle • ${p.dirname(node.path)}' : subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (node.totalTrackCount > 0)
                  PopupMenuButton<VoidCallback>(
                    tooltip: tr.moreOptions,
                    icon: AppIcon(Icons.more_vert_rounded, size: 18, color: cs.onSurfaceVariant),
                    onSelected: (fn) => fn(),
                    itemBuilder: (context) {
                      final c = PlayerScope.read(context);
                      return [
                        PopupMenuItem(
                          value: onPlay,
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const AppIcon(Icons.play_arrow_rounded),
                            title: Text(tr.play),
                          ),
                        ),
                        PopupMenuItem(
                          value: onShuffle,
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const AppIcon(Icons.shuffle_rounded),
                            title: Text(tr.shufflePlay),
                          ),
                        ),
                        PopupMenuItem(
                          value: () => c.playNext(node.collectAllTracks()),
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const AppIcon(Icons.queue_play_next_rounded),
                            title: Text(tr.playNext),
                          ),
                        ),
                        PopupMenuItem(
                          value: () => addToPlaylist(context, node.collectAllTracks()),
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const AppIcon(Icons.playlist_add_rounded),
                            title: Text(tr.addToPlaylist),
                          ),
                        ),
                      ];
                    },
                  ),
                AppIcon(Icons.chevron_right_rounded, size: 20, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
