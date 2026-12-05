import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart' show HapticFeedback;

import 'downloads_page.dart' show DownloadsSection;
import 'home_page.dart' show openHomeArtist;
import 'local_file_explorer.dart';
import '../../models/track.dart';
import '../../platform/features.dart';
import '../../services/beta_features.dart';
import '../../services/folder_watch.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/play_history.dart';
import '../../services/player_controller.dart';
import '../../services/playlist_covers.dart';
import '../../services/smart_playlists.dart';
import '../../services/song_tags.dart';
import '../../services/spotify_account.dart';
import '../../services/spotify_library.dart';
import '../../services/youtube_music_account.dart';
import '../ytmusic_edit.dart';
import '../playlist_cover_edit.dart';
import '../playlist_import.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/visual_setting_card.dart';
import '../widgets/controls.dart';
import '../widgets/visual_setting_card.dart' show FourPetalBadge;
import '../widgets/marquee_text.dart';
import '../widgets/track_row.dart' show TrackRow;
import 'blend_playlist_page.dart';
import '../widgets/blend_art.dart';
import '../../services/saved_blends.dart';
import 'listening_stats_page.dart';
import 'settings_index.dart';
import 'settings_page.dart';
import 'song_tags_page.dart';
import 'spotify_page.dart';
import 'youtube_music_page.dart';
import '../widgets/smooth_scroll.dart';
import '../navigation.dart';
import '../widgets/app_icon.dart';

/// [downloaded]: what was downloaded, grouped (the songs, and the albums and artists they're from), still in the
/// rest of the library too. [local]: what is on this device by where it is, each music folder the person added
/// (with the songs under it) and what was downloaded.
enum LibraryFilter { playlists, downloaded, albums, artists, local }

/// "Your Library": Riflay playlists, YouTube Music (liked songs and
/// playlists, marked with a cloud) and the files on this device, in one list.
/// Used both as the phone tab and (with [dense]) inside the desktop sidebar.
class LibraryList extends StatefulWidget {
  const LibraryList({
    super.key,
    this.dense = false,
    this.collapsed = false,
    this.full = false,
    this.initialFilter,
    this.initialQuery = '',
  });

  final bool dense;

  /// Icon-only rail in the medium layout.
  final bool collapsed;
  final bool full;
  final LibraryFilter? initialFilter;
  final String initialQuery;

  @override
  State<LibraryList> createState() => _LibraryListState();
}

class _LibraryListState extends State<LibraryList> with SingleTickerProviderStateMixin {
  bool _editingPlaylists = false;
  bool _mobileGrid = true;
  bool _showMobileSearch = false;
  // The last type picked, remembered (also the default in Library settings).
  late LibraryFilter? _filter =
      (widget.full ? widget.initialFilter : null) ?? LibraryFilter.values.asNameMap()[LayoutPrefs.instance.libraryChip];

  late String _chip = LayoutPrefs.instance.libraryChip;
  final _chipKeys = <LibraryFilter?, GlobalKey>{};
  final _chipScroll = SmoothScrollController();

  /// The list's sideways offset while a swipe drags it, as a share of its width (positive: to the right).
  late final _slide = AnimationController.unbounded(vsync: this);
  double _slideWidth = 1;
  double? _chipStart;
  bool _committing = false;

  /// Where in [filters] a swipe toward [dx]'s side leads; out of range at either end.
  int _next(List<LibraryFilter?> filters, double dx) {
    final forward = (dx < 0) != (Directionality.of(context) == TextDirection.rtl);
    return filters.indexOf(_filter) + (forward ? 1 : -1);
  }

  /// The chip row's offset that centres [filter]'s chip.
  double? _chipOffset(LibraryFilter? filter) {
    final chip = _chipKeys[filter]?.currentContext?.findRenderObject();
    if (chip == null || !_chipScroll.hasClients) return null;
    final p = _chipScroll.position;
    return RenderAbstractViewport.of(
      chip,
    ).getOffsetToReveal(chip, .5).offset.clamp(p.minScrollExtent, p.maxScrollExtent);
  }

  void _dragStart(DragStartDetails _) {
    if (_committing) return;
    _slide.stop();
    _chipStart = _chipScroll.hasClients ? _chipScroll.offset : null;
  }

  // The list follows the finger, and the chip row slides toward the next chip as it goes.
  void _dragUpdate(DragUpdateDetails details, List<LibraryFilter?> filters) {
    if (_committing || LayoutPrefs.effectiveMotion == Motion.off) return;
    var delta = (details.primaryDelta ?? 0) / _slideWidth;
    final next = _next(filters, _slide.value + delta);
    final open = _slide.value + delta != 0 && next >= 0 && next < filters.length;
    if (!open) delta *= .3; // nothing on that side: it gives a little, like an overscroll
    _slide.value = (_slide.value + delta).clamp(-1.0, 1.0);
    final from = _chipStart, to = open ? _chipOffset(filters[next]) : null;
    if (from != null && to != null) _chipScroll.jumpTo(from + (to - from) * _slide.value.abs());
  }

  /// [slide]: the phone layout, where the list moves with the swipe; elsewhere the type just changes.
  void _swipe(DragEndDetails details, List<LibraryFilter?> filters, {required bool slide}) {
    if (_committing) return;
    final speed = details.primaryVelocity ?? 0;
    final pushed = speed.abs() >= 400 ? speed : (_slide.value.abs() > .35 ? _slide.value : 0.0);
    final next = pushed == 0 ? -1 : _next(filters, pushed);
    if (next < 0 || next >= filters.length) {
      _slide.animateTo(0, duration: LayoutPrefs.dur(const Duration(milliseconds: 260)), curve: Curves.easeOutCubic);
      return;
    }
    final filter = filters[next];
    if (!slide || LayoutPrefs.effectiveMotion == Motion.off) return _swipeTo(filter);
    final side = pushed.sign;
    _committing = true;
    final rest = (1 - _slide.value * side).clamp(.25, 1.0);
    // Out the way the finger went, then the next type comes in from the other side and settles.
    _slide
        .animateTo(side, duration: LayoutPrefs.dur(Duration(milliseconds: (160 * rest).round())), curve: Curves.easeOut)
        .whenCompleteOrCancel(() {
          _committing = false;
          if (!mounted) return;
          _swipeTo(filter);
          _slide.value = -side * .35;
          _slide.animateTo(0, duration: LayoutPrefs.dur(const Duration(milliseconds: 300)), curve: Curves.easeOutCubic);
        });
  }

  /// The list, moved sideways by [_slide]; laid out where it is, so its rows and scroll stay put.
  Widget _sliding(double width, Widget list) {
    _slideWidth = math.max(width, 1);
    return AnimatedBuilder(
      animation: _slide,
      child: RepaintBoundary(child: list),
      builder: (context, child) => ClipRect(
        clipBehavior: _slide.value == 0 ? Clip.none : Clip.hardEdge,
        child: FractionalTranslation(translation: Offset(_slide.value, 0), child: child),
      ),
    );
  }

  void _swipeTo(LibraryFilter? filter) {
    _select(filter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chipKeys[filter]?.currentContext case final chip?) {
        Scrollable.ensureVisible(chip, alignment: .5, duration: LayoutPrefs.dur(const Duration(milliseconds: 200)));
      }
    });
  }

  void _select(LibraryFilter? filter) {
    setState(() => _filter = filter);
    _chip = filter?.name ?? '';
    LayoutPrefs.instance.setLibraryChip(_chip);
  }

  late final _search = TextEditingController(text: widget.initialQuery);
  late String _query = widget.initialQuery.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    unawaited(SongTags.instance.load());
    unawaited(SavedBlends.instance.load().then((_) => SavedBlends.instance.syncDue()));
    unawaited(SpotifyAccount.instance.load().then((_) => SpotifyAccount.instance.refreshLibrary()));
  }

  Future<void> _refreshLibrary(PlayerController c) async {
    final jobs = <Future<void>>[
      if (Features.localLibrary) FolderWatch.instance.checkNow().then<void>((_) {}, onError: (Object _) {}),
      if (c.ytMusic.isSignedIn) c.ytMusic.library(refresh: true).then<void>((_) {}, onError: (Object _) {}),
      if (SpotifyAccount.instance.isSignedIn)
        SpotifyAccount.instance.refreshLibrary(force: true).then<void>((_) {}, onError: (Object _) {}),
    ];
    if (jobs.isNotEmpty) {
      await Future.wait(jobs);
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _chipScroll.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The library and the YouTube Music account, not every change of what's
    // playing: this list sits in the sidebar the whole time.
    final c = PlayerScope.identity(context);
    return ListenableBuilder(
      // The music folders too: adding or forgetting one changes Local.
      listenable: Listenable.merge([
        c.libraryRevision,
        c.autoScanning,
        c.ytMusic,
        SpotifyAccount.instance,
        BetaFeatures.instance,
        PlayHistory.instance,
        FolderWatch.instance,
        LayoutPrefs.instance,
        PlaylistCovers.instance,
        SongTags.instance,
        SavedBlends.instance,
      ]),
      builder: (context, _) => _build(context, c, c.ytMusic.libraryNow),
    );
  }

  Widget _build(BuildContext context, PlayerController c, YoutubeMusicLibrary? online) {
    // A type picked elsewhere (Downloads from a notification, the default in Settings): the open Library follows.
    if (LayoutPrefs.instance.libraryChip case final chip when chip != _chip) {
      _chip = chip;
      _filter = LibraryFilter.values.asNameMap()[chip];
    }
    final shell = ShellScope.of(context);
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final account = c.ytMusic;
    bool show(LibraryFilter f) => _filter == null || _filter == f;
    bool matches(String title, [String subtitle = '']) =>
        _query.isEmpty || title.toLowerCase().contains(_query) || subtitle.toLowerCase().contains(_query);

    final hidden = LayoutPrefs.instance.hiddenCollections;
    final downloads = c.youtubeDownloads;
    final localCollections = switch (_filter) {
      null when widget.full => c.artists,
      null => c.albumsAndArtists,
      LibraryFilter.albums => c.albums,
      LibraryFilter.artists => c.artists,
      LibraryFilter.downloaded => [
        for (final a in c.albumsAndArtists)
          if (a.tracks.any((t) => t.sourceUrl != null)) a,
      ],
      LibraryFilter.playlists || LibraryFilter.local => const <Collection>[],
    };
    List<Collection> matching(List<Collection> collections) => _query.isEmpty
        ? collections
        : [
            for (final item in collections)
              if (matches(item.title, item.subtitle)) item,
          ];
    final local = matching(localCollections);
    final albums = widget.full && _filter == null ? matching(c.albums) : const <Collection>[];
    final folderPlaylists = show(LibraryFilter.playlists) ? c.folderPlaylists : const <Collection>[];
    final playlistFolders = {for (final folder in folderPlaylists) folder.id};
    final folders = switch (_filter) {
      LibraryFilter.local => c.folders,
      null when widget.full => [
        for (final folder in c.folders)
          if (!playlistFolders.contains(folder.id)) folder,
      ],
      _ => const <Collection>[],
    };

    final prefs = LayoutPrefs.instance;
    final isMobile = !widget.dense && !widget.full && !widget.collapsed;
    // Each type gets the layout that suits it; playlists and All keep the person's list/grid choice.
    final useGrid =
        (widget.full || isMobile) &&
        switch (_filter) {
          LibraryFilter.artists || LibraryFilter.albums => true,
          LibraryFilter.local || LibraryFilter.downloaded => false,
          LibraryFilter.playlists || null => widget.full || _mobileGrid,
        };
    // All on a phone or the expanded page: a section per type (artists and albums as carousels), not one mixed grid.
    final sectioned = _filter == null && _query.isEmpty && (isMobile || widget.full);
    final playlistRows = <Widget>[];
    final onlinePlaylistRows = <Widget>[];
    var playlistCount = 0;
    final editing = _editingPlaylists && !widget.collapsed;
    if (show(LibraryFilter.playlists)) {
      final entries = <({String key, String title, bool online, Widget Function(Widget? action) row})>[
        for (final collection in [...c.playlists.map(c.playlistCollection), ...folderPlaylists])
          // A folder playlist has no cover of its own: its folder is its key (for the order and pins).
          if (collection.coverKey ?? (collection.kind == CollectionKind.folder ? 'folder:${collection.id}' : null)
              case final key?)
            (
              key: key,
              title: collection.title,
              online: false,
              row: (action) => _LibraryRow(
                collection: collection,
                collapsed: widget.collapsed,
                folderPlaylist: collection.kind == CollectionKind.folder,
                grid: useGrid && !editing,
                action: action,
              ),
            ),
        for (final p in online?.playlists ?? const [])
          (
            key: PlaylistCovers.remoteKey(p.id),
            title: p.title,
            online: true,
            row: (action) => _SimpleRow(
              collapsed: widget.collapsed,
              art: Artwork(
                track: PlaylistCovers.instance.coverOr(PlaylistCovers.remoteKey(p.id), playlistCover(p)),
                size: useGrid && !editing ? null : 48,
              ),
              title: p.title,
              subtitle: p.count == 0
                  ? '${tr.playlist} • YouTube Music'
                  : '${tr.playlist} • YouTube Music • ${tr.songsCount(p.count)}',
              online: true,
              location: Locations.remotePlaylist(p.id),
              onTap: () => openRemotePlaylist(context, p),
              action: action,
              grid: useGrid && !editing,
            ),
          ),
        for (final sp in SpotifyAccount.instance.libraryNow?.playlists ?? const <SpotifyItem>[])
          (
            key: 'spotify:${sp.uri}',
            title: sp.name,
            online: true,
            row: (action) {
              final spCoverKey = PlaylistCovers.remoteKey('spotify:${sp.uri}');
              final customPic = PlaylistCovers.instance.coverOf(spCoverKey);
              final hasArt = customPic != null || (sp.imageUrl != null && sp.imageUrl!.isNotEmpty);
              return _SimpleRow(
                collapsed: widget.collapsed,
                art: hasArt
                    ? Artwork(
                        track:
                            customPic ??
                            Track(
                              id: 'spcover:${sp.uri}',
                              uri: Uri.parse('https://open.spotify.com'),
                              title: sp.name,
                              artist: sp.subtitle ?? 'Spotify',
                              artworkUrl: sp.imageUrl,
                            ),
                        size: useGrid && !editing ? null : 48,
                      )
                    : _IconArt(
                        sp.kind == SpotifyItemKind.liked ? Icons.favorite_rounded : Icons.queue_music_rounded,
                        grid: useGrid && !editing,
                      ),
                title: sp.name,
                subtitle: (sp.count ?? 0) > 0
                    ? '${tr.playlist} • Spotify • ${tr.songsCount(sp.count!)}'
                    : '${tr.playlist} • Spotify',
                online: true,
                location: 'spotify:${sp.uri}',
                onTap: () => openSpotifyCollection(context, SpotifyAccount.instance, sp),
                action: action,
                grid: useGrid && !editing,
              );
            },
          ),
      ];
      playlistCount = entries.length;
      final order = prefs.playlistOrder;
      final rank = {for (final (index, key) in prefs.customPlaylistOrder.indexed) key: index};
      final original = {for (final (index, entry) in entries.indexed) entry.key: index};
      entries.sort((a, b) {
        final pin = (prefs.pinnedPlaylists.contains(b.key) ? 1 : 0) - (prefs.pinnedPlaylists.contains(a.key) ? 1 : 0);
        if (pin != 0) return pin;
        final result = switch (order) {
          PlaylistOrder.library => 0,
          PlaylistOrder.nameAscending => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          PlaylistOrder.nameDescending => b.title.toLowerCase().compareTo(a.title.toLowerCase()),
          PlaylistOrder.custom => (rank[a.key] ?? rank.length).compareTo(rank[b.key] ?? rank.length),
        };
        return result == 0 ? original[a.key]!.compareTo(original[b.key]!) : result;
      });
      final visible = [for (final entry in entries) entry.key];
      if (editing) {
        final pinnedCount = visible.where(prefs.pinnedPlaylists.contains).length;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(child: MarqueeText(tr.editPlaylists, style: text.titleMedium, whilePaused: true)),
                  const SizedBox(width: 8),
                  FilledButton.tonal(onPressed: () => setState(() => _editingPlaylists = false), child: Text(tr.done)),
                ],
              ),
            ),
            Expanded(
              child: SmoothScroll(
                builder: (context, scroll) => CustomScrollView(
                  controller: scroll,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      sliver: SliverReorderableList(
                        itemCount: entries.length,
                        onReorderItem: (from, to) {
                          final target = from < pinnedCount
                              ? to.clamp(0, pinnedCount - 1)
                              : to.clamp(pinnedCount, entries.length - 1);
                          if (target != from) prefs.movePlaylist(visible, visible[from], target - from);
                        },
                        // Flutter moves the drag proxy into the root overlay.
                        proxyDecorator: (child, _, _) => PlayerScope(
                          controller: c,
                          child: shell.wrap(
                            Material(
                              color: Theme.of(context).colorScheme.surfaceContainerHigh,
                              elevation: 6,
                              borderRadius: LayoutPrefs.corner(12),
                              child: child,
                            ),
                          ),
                        ),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final pinned = prefs.pinnedPlaylists.contains(entry.key);
                          return Row(
                            key: ValueKey(entry.key),
                            children: [
                              Expanded(
                                child: ExcludeFocus(child: IgnorePointer(child: entry.row(null))),
                              ),
                              IconButton(
                                tooltip: pinned ? tr.unpinPlaylist : tr.pinPlaylist,
                                isSelected: pinned,
                                onPressed: () => prefs.togglePinnedPlaylist(entry.key),
                                selectedIcon: const AppIcon(Icons.push_pin_rounded),
                                icon: const AppIcon(Icons.push_pin_outlined),
                              ),
                              ReorderableDragStartListener(
                                index: index,
                                child: Tooltip(
                                  message: tr.dragToMove,
                                  child: const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: AppIcon(Icons.drag_handle_rounded),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }
      for (final entry in entries) {
        if (!matches(entry.title)) continue;
        final pinned = prefs.pinnedPlaylists.contains(entry.key);
        final destination = widget.full && entry.online ? onlinePlaylistRows : playlistRows;
        void openOptions() {
          HapticFeedback.mediumImpact();
          showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (sheetCtx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: AppIcon(pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
                    title: Text(pinned ? tr.unpinPlaylist : tr.pinPlaylist),
                    subtitle: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      prefs.togglePinnedPlaylist(entry.key);
                    },
                  ),
                ],
              ),
            ),
          );
        }

        final row = entry.row(
          (widget.collapsed || useGrid)
              ? null
              : PopupMenuButton<VoidCallback>(
                  tooltip: tr.playlistOptions,
                  icon: AppIcon(pinned ? Icons.push_pin_rounded : Icons.more_horiz_rounded, size: 18),
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () => prefs.togglePinnedPlaylist(entry.key),
                      child: Text(pinned ? tr.unpinPlaylist : tr.pinPlaylist),
                    ),
                  ],
                ),
        );
        destination.add(
          widget.collapsed
              ? row
              : GestureDetector(behavior: HitTestBehavior.translucent, onLongPress: openOptions, child: row),
        );
      }
    }

    // All opens on shortcut tiles (every song, downloads, local, stats); those rows then leave the list below.
    final overview =
        _filter == null && _query.isEmpty && (isMobile || widget.full) && c.library.isNotEmpty && !widget.collapsed;
    final folderRows = <Widget>[
      for (final f in folders)
        if (matches(f.title, f.subtitle)) _LibraryRow(collection: f, collapsed: widget.collapsed, grid: useGrid),
    ];
    final downloadRows = <Widget>[
      if (!overview &&
          !hidden.contains('downloaded') &&
          downloads != null &&
          matches(downloads.title, downloads.subtitle) &&
          (show(LibraryFilter.playlists) || _filter == LibraryFilter.downloaded || _filter == LibraryFilter.local))
        _LibraryRow(collection: downloads, collapsed: widget.collapsed, grid: useGrid),
      if (!overview &&
          c.cachedSongs != null &&
          matches(c.cachedSongs!.title, c.cachedSongs!.subtitle) &&
          (show(LibraryFilter.playlists) || _filter == LibraryFilter.downloaded))
        _SimpleRow(
          collapsed: widget.collapsed,
          art: _IconArt(Icons.offline_bolt_rounded, grid: useGrid),
          title: c.cachedSongs!.title,
          subtitle: '${tr.playlist} • ${c.cachedSongs!.subtitle}',
          location: Locations.collection(c.cachedSongs!),
          onTap: () => shell.openCollection(c.cachedSongs!),
          grid: useGrid,
        ),
    ];
    final likedRows = <Widget>[
      if (show(LibraryFilter.playlists) &&
          online != null &&
          !hidden.contains('liked') &&
          online.liked.isNotEmpty &&
          matches(tr.likedMusic))
        _LibraryRow(
          collection: likedCollection(online.liked),
          collapsed: widget.collapsed,
          online: true,
          grid: useGrid,
        ),
    ];
    final allSongsRows = <Widget>[
      if (!overview &&
          show(LibraryFilter.playlists) &&
          c.library.isNotEmpty &&
          matches(c.allSongs.title, c.allSongs.subtitle))
        _LibraryRow(collection: c.allSongs, collapsed: widget.collapsed, grid: useGrid),
    ];
    final smartRows = <Widget>[
      if (show(LibraryFilter.playlists)) ...[
        for (final entry in SmartPlaylists.of(c, PlayHistory.instance).entries)
          if ((entry.key != SmartList.mostPlayed || !hidden.contains('top')) &&
              matches(entry.value.title, entry.value.subtitle))
            _SimpleRow(
              collapsed: widget.collapsed,
              art: _IconArt(_smartIcon(entry.key), grid: useGrid),
              title: entry.value.title,
              subtitle: '${tr.smartPlaylist} • ${entry.value.subtitle}',
              location: Locations.collection(entry.value),
              onTap: () => shell.openCollection(entry.value),
              grid: useGrid,
            ),
        if (!overview && !PlayHistory.instance.isEmpty && matches(tr.yourListeningStats))
          _SimpleRow(
            collapsed: widget.collapsed,
            art: _IconArt(Icons.insights_rounded, grid: useGrid),
            title: tr.yourListeningStats,
            subtitle: tr.yourListeningStatsSubtitle,
            location: Locations.stats,
            onTap: () => shell.open(const ListeningStatsPage(), location: Locations.stats),
            grid: useGrid,
          ),
        if (matches(tr.blendPlaylist, tr.blendLibrarySubtitle))
          _SimpleRow(
            collapsed: widget.collapsed,
            art: _IconArt(Icons.join_inner_rounded, grid: useGrid),
            title: tr.blendPlaylist,
            subtitle: tr.blendLibrarySubtitle,
            location: 'blend',
            onTap: () => shell.open(const BlendPlaylistPage(), location: 'blend'),
            grid: useGrid,
          ),
        if (!overview)
          for (final b in SavedBlends.instance.all)
            if (matches('${b.mine.userName} + ${b.partnerName} Blend', b.partnerName))
              _SimpleRow(
                collapsed: widget.collapsed,
                art: LayoutBuilder(
                  builder: (context, box) => BlendCover(
                    myName: b.mine.userName,
                    partnerName: b.partnerName,
                    myTrack: b.mine.tracks.firstOrNull?.toTrack(),
                    partnerTrack: b.partner.tracks.firstOrNull?.toTrack(),
                    size: useGrid ? box.biggest.shortestSide : 48,
                    radius: useGrid ? 20 : 10,
                  ),
                ),
                title: '${b.mine.userName} + ${b.partnerName} Blend',
                subtitle: tr.blendSavedSubtitle,
                location: 'blend:${b.id}',
                onTap: () => shell.open(BlendPlaylistPage(savedId: b.id), location: 'blend:${b.id}'),
                grid: useGrid,
              ),
      ],
    ];
    final onlineArtistRows = <Widget>[
      if (online != null && show(LibraryFilter.artists))
        for (final a in online.artists)
          if (matches(a.title))
            _SimpleRow(
              collapsed: widget.collapsed,
              art: _ArtistArt(track: playlistCover(a), size: useGrid || sectioned ? null : 48),
              title: a.title,
              subtitle: '${tr.artist} • YouTube Music',
              online: true,
              location: Locations.remotePlaylist(a.id),
              onTap: () => openRemotePlaylist(context, a),
              grid: useGrid || sectioned,
              artist: true,
            ),
    ];
    final musicFolderRows = <Widget>[
      if (Features.localLibrary && (_filter == null || _filter == LibraryFilter.local) && matches(tr.musicFolders))
        _SimpleRow(
          collapsed: false,
          art: _IconArt(Icons.create_new_folder_outlined, grid: useGrid),
          title: tr.musicFolders,
          subtitle: tr.navSettings,
          grid: useGrid,
          onTap: () {
            if (SettingsOptions.byId('keepLibrary') case final option?) {
              openSettingsOption(shell, option);
            } else {
              SettingsPlace.library.open(shell);
            }
          },
        ),
    ];
    final leading = widget.full
        ? onlineArtistRows
        : <Widget>[
            ...folderRows,
            ...downloadRows,
            if (widget.collapsed && show(LibraryFilter.playlists))
              _SimpleRow(
                collapsed: true,
                art: const _IconArt(Icons.add_rounded),
                title: tr.newPlaylist,
                subtitle: tr.newPlaylistSubtitle,
                onTap: () => createPlaylist(context),
              ),
            ...playlistRows,
            ...likedRows,
            ...allSongsRows,
            ...smartRows,
          ];
    final afterLocal = widget.full
        ? <Widget>[
            ...onlinePlaylistRows,
            ...likedRows,
            ...playlistRows,
            ...folderRows,
            ...downloadRows,
            ...allSongsRows,
            ...musicFolderRows,
          ]
        : onlineArtistRows;
    final trailing = widget.full ? smartRows : const <Widget>[];
    // The two invitations are taller than a row, so they sit apart from the rows' fixed height.
    final prompts = <Widget>[
      if (_query.isEmpty &&
          !widget.dense &&
          !widget.collapsed &&
          !account.isSignedIn &&
          Features.youtubeSignIn &&
          show(LibraryFilter.playlists))
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          child: _Prompt(
            title: tr.yourYouTubeMusic,
            body: tr.yourYouTubeMusicBody,
            button: tr.signInWithGoogle,
            onPressed: account.connecting ? null : () => signInToYoutubeMusic(context),
          ),
        ),
      if (_query.isEmpty && !widget.dense && !widget.collapsed && c.library.isEmpty && Features.localLibrary)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
          child: _Prompt(
            title: tr.musicOnDevice,
            body: tr.musicOnDeviceBody,
            button: tr.addSongs,
            onPressed: shell.addFiles,
          ),
        ),
    ];

    final desktop = widget.dense || widget.full;
    // The narrowest sidebar leaves the title about the badge's width: then the badge alone.
    final headerTitle = LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          if (widget.dense)
            DecoratedBox(
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(10)),
              child: SizedBox.square(
                dimension: 32,
                child: AppIcon(Icons.library_music_rounded, size: 18, color: cs.onPrimaryContainer),
              ),
            )
          else
            AppIcon(Icons.library_music_rounded, size: desktop ? 20 : null, color: cs.onSurfaceVariant),
          if (box.maxWidth >= 64) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr.yourLibrary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (widget.dense ? text.titleMedium : text.headlineSmall)?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    void openFullLibrary() => shell.open(
      LibraryPage(initialFilter: _filter, initialQuery: _search.text),
      location: Locations.library,
    );

    MenuItemButton item(IconData icon, String label, VoidCallback onPressed) =>
        MenuItemButton(leadingIcon: AppIcon(icon), onPressed: onPressed, child: Text(label));

    final menu = MenuAnchor(
      useRootOverlay: true,
      menuChildren: [
        if (playlistCount != 0)
          item(Icons.edit_outlined, tr.editPlaylists, () => setState(() => _editingPlaylists = true)),
        if (playlistCount > 1)
          SubmenuButton(
            leadingIcon: const AppIcon(Icons.sort_rounded),
            menuChildren: [
              for (final (value, label) in [
                (PlaylistOrder.library, tr.playlistLibraryOrder),
                (PlaylistOrder.nameAscending, '${tr.name} A–Z'),
                (PlaylistOrder.nameDescending, '${tr.name} Z–A'),
                (PlaylistOrder.custom, tr.playlistCustomOrder),
              ])
                MenuItemButton(
                  leadingIcon: SizedBox(
                    width: 24,
                    child: prefs.playlistOrder == value ? const AppIcon(Icons.check) : null,
                  ),
                  onPressed: () => prefs.setPlaylistOrder(value),
                  child: Text(label),
                ),
            ],
            child: Text(tr.sortPlaylists),
          ),
        if (c.library.isNotEmpty)
          item(Icons.playlist_add_rounded, tr.addAllToPlaylist, () => addToPlaylist(context, c.allSongs.tracks)),
        const Divider(height: 16),
        item(
          Icons.join_inner_rounded,
          tr.blendPlaylist,
          () => shell.open(const BlendPlaylistPage(), location: 'blend'),
        ),
        item(Icons.label_outline_rounded, 'Song Tags', () => shell.open(const SongTagsPage(), location: 'tags')),
        item(Icons.add_rounded, tr.newPlaylist, () => createPlaylist(context)),
        if (Features.playlistImport)
          item(Icons.link_rounded, tr.importPlaylistFromUrl, () => askToImportPlaylist(context, fromFile: false)),
        if (Features.playlistFileImport)
          item(Icons.file_open_outlined, tr.importPlaylistFile, () => askToImportPlaylist(context, fromFile: true)),
        if (SettingsPlace.library.available)
          item(Icons.settings_outlined, tr.manageLibrary, () => SettingsPlace.library.open(shell))
        else ...[
          item(Icons.audio_file_outlined, tr.addSongs, shell.addFiles),
          item(Icons.add_link_rounded, tr.importFromYouTube, shell.importFromYoutube),
          if (widget.full) item(Icons.settings_outlined, tr.navSettings, () => shell.open(const SettingsPage())),
        ],
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: tr.moreOptions,
        iconSize: desktop ? 20 : null,
        icon: const AppIcon(Icons.more_horiz_rounded),
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
    Widget search() => SearchBar(
      constraints: BoxConstraints(minHeight: 40, maxHeight: 40, maxWidth: widget.dense ? double.infinity : 248),
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHigh),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      textStyle: WidgetStatePropertyAll(text.bodyMedium?.copyWith(color: cs.onSurface)),
      hintStyle: WidgetStatePropertyAll(text.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      controller: _search,
      hintText: tr.searchYourLibrary,
      leading: AppIcon(Icons.search_rounded, size: 18, color: cs.onSurfaceVariant),
      trailing: [
        if (_query.isNotEmpty)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: tr.clear,
            onPressed: () {
              _search.clear();
              setState(() => _query = '');
            },
            icon: const AppIcon(Icons.close_rounded, size: 16),
          ),
      ],
      onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
    );
    final header = Padding(
      padding: EdgeInsets.fromLTRB(widget.collapsed ? 0 : 16, 12, widget.collapsed ? 0 : 8, 4),
      child: widget.collapsed
          ? Center(
              child: IconButton(
                tooltip: tr.expandLibrary,
                iconSize: 16,
                onPressed: openFullLibrary,
                icon: const AppIcon(Icons.open_in_full_rounded),
              ),
            )
          : Row(
              children: [
                Expanded(child: headerTitle),
                if (widget.full)
                  Flexible(
                    child: Align(alignment: AlignmentDirectional.centerEnd, child: search()),
                  ),
                if (widget.dense && shell.history != null)
                  IconButton(
                    tooltip: tr.expandLibrary,
                    iconSize: 16,
                    onPressed: openFullLibrary,
                    icon: const AppIcon(Icons.open_in_full_rounded),
                  ),
                if (widget.full && shell.history?.canGoBack == true)
                  IconButton(
                    tooltip: tr.restoreLibrarySidebar,
                    iconSize: 16,
                    onPressed: shell.history!.back,
                    icon: const AppIcon(Icons.close_fullscreen_rounded),
                  ),
                if (isMobile)
                  IconButton(
                    tooltip: tr.searchYourLibrary,
                    isSelected: _showMobileSearch,
                    onPressed: () => setState(() {
                      _showMobileSearch = !_showMobileSearch;
                      if (!_showMobileSearch && _query.isNotEmpty) {
                        _search.clear();
                        _query = '';
                      }
                    }),
                    icon: const AppIcon(Icons.search_rounded),
                    selectedIcon: const AppIcon(Icons.close_rounded),
                  ),
                if (Features.playlistImport)
                  IconButton(
                    tooltip: tr.importPlaylist,
                    iconSize: desktop ? 20 : null,
                    onPressed: () => askToImportPlaylist(context),
                    icon: const AppIcon(Icons.playlist_add_check_rounded),
                  ),
                menu,
              ],
            ),
    );
    final sortOptions = [
      (PlaylistOrder.library, tr.playlistLibraryOrder),
      (PlaylistOrder.nameAscending, '${tr.name} A–Z'),
      (PlaylistOrder.nameDescending, '${tr.name} Z–A'),
      (PlaylistOrder.custom, tr.playlistCustomOrder),
    ];
    final sortLabel = sortOptions.firstWhere((option) => option.$1 == prefs.playlistOrder).$2;
    final filters = [
      null,
      LibraryFilter.playlists,
      LibraryFilter.artists,
      LibraryFilter.albums,
      LibraryFilter.local,
      if (Features.downloads || _filter == LibraryFilter.downloaded) LibraryFilter.downloaded,
    ];
    Widget chip(LibraryFilter? f, {bool compact = false}) {
      final selected = _filter == f;
      final fg = selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;
      return FilterChip(
        showCheckmark: false,
        visualDensity: compact ? VisualDensity.compact : null,
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: cs.surfaceContainerHigh,
        selectedColor: cs.primaryContainer,
        padding: widget.dense
            ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
            : const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        labelStyle: text.labelLarge?.copyWith(color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
        avatar: AppIcon(_filterIcon(f), size: widget.dense ? 16 : 18, color: fg),
        label: Text(_filterLabel(f)),
        selected: selected,
        onSelected: (_) => _select(f),
      );
    }

    final count = leading.length + local.length + afterLocal.length + albums.length + trailing.length;
    final playlistSection = widget.full
        ? [...onlinePlaylistRows, ...likedRows, ...playlistRows, ...downloadRows, ...allSongsRows, ...smartRows]
        : leading;
    final localArtists = sectioned ? matching(c.artists) : const <Collection>[];
    final sectionAlbums = sectioned ? matching(c.albums) : const <Collection>[];
    final Widget? top = widget.dense || widget.collapsed || _query.isNotEmpty
        ? null
        : switch (_filter) {
            null when overview => _Overview(
              songs: c.library.length,
              onSongs: () => shell.openCollection(c.allSongs),
              tiles: [
                if (downloads != null && !hidden.contains('downloaded'))
                  (
                    icon: Icons.download_done_rounded,
                    title: tr.downloaded,
                    subtitle: tr.songsCount(downloads.tracks.length),
                    onTap: () => _select(LibraryFilter.downloaded),
                  ),
                if (c.cachedSongs case final cached?)
                  (
                    icon: Icons.offline_bolt_rounded,
                    title: cached.title,
                    subtitle: cached.subtitle,
                    onTap: () => shell.openCollection(cached),
                  ),
                if (Features.localLibrary)
                  (
                    icon: Icons.folder_rounded,
                    title: tr.local,
                    subtitle: tr.musicOnDevice,
                    onTap: () => _select(LibraryFilter.local),
                  ),
                if (localArtists.isNotEmpty)
                  (
                    icon: Icons.person_rounded,
                    title: tr.artists,
                    subtitle: tr.artistsCount(localArtists.length + onlineArtistRows.length),
                    onTap: () => _select(LibraryFilter.artists),
                  ),
                if (sectionAlbums.isNotEmpty)
                  (
                    icon: Icons.album_rounded,
                    title: tr.albums,
                    subtitle: tr.albumsCount(sectionAlbums.length),
                    onTap: () => _select(LibraryFilter.albums),
                  ),
                if (SongTags.instance.taggedSongCount > 0)
                  (
                    icon: Icons.label_outline_rounded,
                    title: 'Song Tags',
                    subtitle: '${SongTags.instance.allTags.length} tags',
                    onTap: () => shell.open(const SongTagsPage(), location: 'tags'),
                  ),
                if (!PlayHistory.instance.isEmpty)
                  (
                    icon: Icons.insights_rounded,
                    title: tr.yourListeningStats,
                    subtitle: tr.yourListeningStatsSubtitle,
                    onTap: () => shell.open(const ListeningStatsPage(), location: Locations.stats),
                  ),
              ],
            ),
            null => null,
            LibraryFilter.playlists => _TypeHeader(
              icon: _filterIcon(_filter),
              title: tr.yourPlaylists,
              count: playlistCount,
              noun: tr.playlists,
              action: (icon: Icons.add_rounded, label: tr.newPlaylist, onPressed: () => createPlaylist(context)),
              shortcuts: [
                if (Features.playlistImport) ...[
                  (
                    icon: Icons.link_rounded,
                    label: tr.importPlaylistFromUrl,
                    short: tr.importShortLink,
                    onPressed: () => askToImportPlaylist(context, fromFile: false),
                  ),
                  (
                    icon: Icons.library_music_outlined,
                    label: tr.spotifyLibrary,
                    short: 'Spotify',
                    onPressed: () => shell.open(const SpotifyPage(), location: Locations.spotify),
                  ),
                ],
                if (Features.playlistFileImport)
                  (
                    icon: Icons.file_open_outlined,
                    label: tr.importPlaylistFile,
                    short: 'M3U/CSV',
                    onPressed: () => askToImportPlaylist(context, fromFile: true),
                  ),
              ],
            ),
            LibraryFilter.artists => _TypeHeader(
              icon: _filterIcon(_filter),
              title: tr.yourArtists,
              count: count,
              noun: tr.artists,
            ),
            LibraryFilter.albums => _TypeHeader(
              icon: _filterIcon(_filter),
              title: tr.yourAlbums,
              count: count,
              noun: tr.albums,
            ),
            LibraryFilter.local => _TypeHeader(
              icon: _filterIcon(_filter),
              title: tr.onThisDevice,
              count: c.library.where((t) => t.path != null && !t.isRemote).length,
              noun: tr.songs,
              action: (
                icon: c.autoScanning.value ? Icons.sync_rounded : Icons.radar_rounded,
                label: c.autoScanning.value ? 'Scanning...' : 'Auto scan',
                onPressed: () {
                  if (!c.autoScanning.value) runLocalAutoScan(context, c);
                },
              ),
              shortcuts: [
                if (shell.addFolder != null)
                  (
                    icon: Icons.create_new_folder_outlined,
                    label: tr.addFolder,
                    short: tr.addFolder,
                    onPressed: shell.addFolder!,
                  ),
                (icon: Icons.audio_file_outlined, label: tr.addSongs, short: tr.addSongs, onPressed: shell.addFiles),
                (
                  icon: Icons.tune_rounded,
                  label: tr.musicFolders,
                  short: tr.musicFolders,
                  onPressed: () {
                    if (SettingsOptions.byId('keepLibrary') case final option?) {
                      openSettingsOption(shell, option);
                    } else {
                      SettingsPlace.library.open(shell);
                    }
                  },
                ),
              ],
            ),
            LibraryFilter.downloaded => _TypeHeader(
              icon: _filterIcon(_filter),
              title: tr.yourDownloads,
              count: downloads?.tracks.length ?? 0,
              noun: tr.songs,
              action: (icon: Icons.add_link_rounded, label: tr.importFromYouTube, onPressed: shell.importFromYoutube),
            ),
          };

    final swipes = !widget.dense && !widget.collapsed && Features.localLibrary;
    // Very short windows: drop the filter chips so the list keeps some room.
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              // Albums and artists are the device's own music (and the signed-in account's); the web build has playlists.
              if (!widget.collapsed && constraints.maxHeight >= 300 && Features.localLibrary)
                SizedBox(
                  height: widget.dense ? 44 : 48,
                  // Built whole (a handful of chips), so a type picked by a swipe can be scrolled into view.
                  child: SidewaysWheel(
                    controller: _chipScroll,
                    child: SingleChildScrollView(
                      controller: _chipScroll,
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: widget.dense ? 2 : 4),
                      child: Row(
                        children: [
                          for (final f in filters)
                            Padding(
                              key: _chipKeys[f] ??= GlobalKey(),
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: chip(f, compact: widget.dense),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (isMobile && constraints.maxHeight >= 300) ...[
                if (_filter == null || _filter == LibraryFilter.playlists)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: MenuAnchor(
                              menuChildren: [
                                for (final (value, label) in sortOptions)
                                  MenuItemButton(
                                    leadingIcon: SizedBox(
                                      width: 24,
                                      child: prefs.playlistOrder == value ? const AppIcon(Icons.check_rounded) : null,
                                    ),
                                    onPressed: () => prefs.setPlaylistOrder(value),
                                    child: Text(label),
                                  ),
                              ],
                              builder: (context, controller, _) => ActionChip(
                                avatar: const AppIcon(Icons.sort_rounded),
                                label: Text(sortLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onPressed: () => controller.isOpen ? controller.close() : controller.open(),
                              ),
                            ),
                          ),
                        ),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          segments: [
                            ButtonSegment(
                              value: false,
                              icon: const AppIcon(Icons.view_list_rounded),
                              tooltip: tr.listView,
                            ),
                            ButtonSegment(value: true, icon: const AppIcon(Icons.grid_view_rounded), tooltip: tr.gridView),
                          ],
                          selected: {_mobileGrid},
                          onSelectionChanged: (value) => setState(() => _mobileGrid = value.first),
                        ),
                      ],
                    ),
                  ),
                if (_showMobileSearch) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: search()),
              ],
              if (widget.dense && !widget.collapsed && constraints.maxHeight >= 300)
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: search()),
              Expanded(
                child: GestureDetector(
                  // A swipe sideways moves to the next or previous type, in the chips' order.
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: swipes ? _dragStart : null,
                  onHorizontalDragUpdate: swipes && isMobile ? (details) => _dragUpdate(details, filters) : null,
                  onHorizontalDragEnd: swipes ? (details) => _swipe(details, filters, slide: isMobile) : null,
                  child: _sliding(constraints.maxWidth, SmoothScroll(
                    builder: (context, scroll) {
                      final searchSongs = _query.isNotEmpty && show(LibraryFilter.playlists);
                      // Albums and artists are built only as they scroll into view.
                      Widget rowAt(BuildContext context, int i) {
                        if (i < leading.length) return leading[i];
                        i -= leading.length;
                        if (i < local.length) {
                          return _LibraryRow(collection: local[i], collapsed: widget.collapsed, grid: useGrid);
                        }
                        i -= local.length;
                        if (i < afterLocal.length) return afterLocal[i];
                        i -= afterLocal.length;
                        if (i < albums.length) return _LibraryRow(collection: albums[i], collapsed: false, grid: true);
                        return trailing[i - albums.length];
                      }

                      final bottomPad =
                          (prompts.isEmpty ? (widget.dense ? 8.0 : 16.0) : 0.0) +
                          (prompts.isEmpty ? MediaQuery.paddingOf(context).bottom : 0.0);

                      // Every row is 48 px of art in padding, so the list is laid out from one measured row.
                      Widget rowsSliver(int n, NullableIndexedWidgetBuilder builder, {required double bottom}) =>
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              widget.dense ? 8 : 16,
                              isMobile ? 4 : 0,
                              widget.dense ? 8 : 16,
                              bottom,
                            ),
                            sliver: useGrid
                                ? SliverGrid.builder(
                                    gridDelegate: isMobile
                                        ? const SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: 3,
                                            mainAxisSpacing: 14,
                                            crossAxisSpacing: 12,
                                            childAspectRatio: 0.72,
                                          )
                                        : SliverGridDelegateWithMaxCrossAxisExtent(
                                            maxCrossAxisExtent: 208 * prefs.coverSize.scale,
                                            mainAxisSpacing: 12,
                                            crossAxisSpacing: 12,
                                            childAspectRatio: .79,
                                          ),
                                    itemCount: n,
                                    itemBuilder: builder,
                                  )
                                : SliverPrototypeExtentList.builder(
                                    itemCount: n,
                                    prototypeItem: _SimpleRow(
                                      collapsed: widget.collapsed,
                                      art: const _IconArt(Icons.add_rounded),
                                      title: tr.newPlaylist,
                                      subtitle: tr.newPlaylistSubtitle,
                                      onTap: () {},
                                    ),
                                    itemBuilder: builder,
                                  ),
                          );

                      // Artists and albums in All: one row each that scrolls sideways, built as it comes into view.
                      Widget carousel(int n, IndexedWidgetBuilder builder, {required bool artist}) {
                        final width = (artist ? 120.0 : 140.0) * (widget.full ? 1.2 : 1);
                        return SliverToBoxAdapter(
                          child: SizedBox(
                            height: width + (artist ? 44 : 72),
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: n,
                              separatorBuilder: (_, _) => const SizedBox(width: 12),
                              itemBuilder: (context, i) => SizedBox(width: width, child: builder(context, i)),
                            ),
                          ),
                        );
                      }

                      final scrollView = CustomScrollView(
                        controller: scroll,
                        physics: !widget.dense ? const AlwaysScrollableScrollPhysics() : null,
                        slivers: [
                          if (top != null)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                              sliver: SliverToBoxAdapter(child: top),
                            ),
                          // Local tab: full File Explorer view (folders, breadcrumbs, files).
                          if (_filter == LibraryFilter.local && !widget.collapsed)
                            LocalFileExplorerSliver(
                              player: c,
                              query: _query,
                              dense: widget.dense,
                              bottomPadding: bottomPad,
                            ),
                          // What the Downloads page held: the queue while it runs, the files, the missing ones.
                          if (_filter == LibraryFilter.downloaded && !widget.dense && _query.isEmpty)
                            const DownloadsSection(),
                          if (searchSongs)
                            _LibrarySongSearch(
                              player: c,
                              remote: online,
                              query: _query,
                              grid: useGrid,
                              hasCollections: count > 0,
                            ),
                          if (!searchSongs &&
                              count == 0 &&
                              _filter != LibraryFilter.downloaded &&
                              _filter != LibraryFilter.local &&
                              (_query.isNotEmpty || ((widget.dense || widget.full) && prompts.isEmpty)))
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _query.isNotEmpty ? tr.noLibraryMatches : tr.libraryEmpty,
                                  style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                                ),
                              ),
                            ),
                          if (_filter == LibraryFilter.local && !widget.collapsed)
                            ...const []
                          else if (_filter == LibraryFilter.downloaded && !widget.collapsed && _query.isEmpty) ...[
                            if (downloadRows.isNotEmpty) ...[
                              SliverToBoxAdapter(child: _SectionHeader(title: tr.playlists)),
                              rowsSliver(downloadRows.length, (context, i) => downloadRows[i], bottom: 0),
                            ],
                            if (local.where((col) => col.kind == CollectionKind.artist).toList() case final dlArtists
                                when dlArtists.isNotEmpty) ...[
                              SliverToBoxAdapter(child: _SectionHeader(title: tr.artists)),
                              if (!widget.dense)
                                carousel(
                                  dlArtists.length,
                                  (context, i) => _LibraryRow(collection: dlArtists[i], collapsed: false, grid: true),
                                  artist: true,
                                )
                              else
                                rowsSliver(
                                  dlArtists.length,
                                  (context, i) => _LibraryRow(collection: dlArtists[i], collapsed: false, grid: false),
                                  bottom: 0,
                                ),
                            ],
                            if (local.where((col) => col.kind == CollectionKind.album).toList() case final dlAlbums
                                when dlAlbums.isNotEmpty) ...[
                              SliverToBoxAdapter(child: _SectionHeader(title: tr.albums)),
                              if (!widget.dense)
                                carousel(
                                  dlAlbums.length,
                                  (context, i) => _LibraryRow(collection: dlAlbums[i], collapsed: false, grid: true),
                                  artist: false,
                                )
                              else
                                rowsSliver(
                                  dlAlbums.length,
                                  (context, i) => _LibraryRow(collection: dlAlbums[i], collapsed: false, grid: false),
                                  bottom: 0,
                                ),
                            ],
                            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
                          ] else if (sectioned) ...[
                            if (playlistSection.isNotEmpty) ...[
                              SliverToBoxAdapter(
                                child: _SectionHeader(
                                  title: tr.playlists,
                                  onShowAll: () => _select(LibraryFilter.playlists),
                                ),
                              ),
                              rowsSliver(playlistSection.length, (context, i) => playlistSection[i], bottom: 0),
                            ],
                            if (localArtists.length + onlineArtistRows.length > 0) ...[
                              SliverToBoxAdapter(
                                child: _SectionHeader(
                                  title: tr.artists,
                                  onShowAll: () => _select(LibraryFilter.artists),
                                ),
                              ),
                              carousel(
                                localArtists.length + onlineArtistRows.length,
                                (context, i) => i < onlineArtistRows.length
                                    ? onlineArtistRows[i]
                                    : _LibraryRow(
                                        collection: localArtists[i - onlineArtistRows.length],
                                        collapsed: false,
                                        grid: true,
                                      ),
                                artist: true,
                              ),
                            ],
                            if (sectionAlbums.isNotEmpty) ...[
                              SliverToBoxAdapter(
                                child: _SectionHeader(title: tr.albums, onShowAll: () => _select(LibraryFilter.albums)),
                              ),
                              carousel(
                                sectionAlbums.length,
                                (context, i) => _LibraryRow(collection: sectionAlbums[i], collapsed: false, grid: true),
                                artist: false,
                              ),
                            ],
                            if (widget.full && folderRows.length + musicFolderRows.length > 0) ...[
                              SliverToBoxAdapter(
                                child: _SectionHeader(title: tr.local, onShowAll: () => _select(LibraryFilter.local)),
                              ),
                              rowsSliver(
                                folderRows.length + musicFolderRows.length,
                                (context, i) =>
                                    i < folderRows.length ? folderRows[i] : musicFolderRows[i - folderRows.length],
                                bottom: 0,
                              ),
                            ],
                            SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
                          ] else if (count != 0)
                            rowsSliver(count, rowAt, bottom: bottomPad),
                          if (prompts.isNotEmpty && _filter != LibraryFilter.local)
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                8,
                                0,
                                8,
                                (widget.dense ? 8 : 16) + MediaQuery.paddingOf(context).bottom,
                              ),
                              sliver: SliverList.list(children: prompts),
                            ),
                        ],
                      );
                      if (widget.dense) return scrollView;
                      return RefreshIndicator(
                        onRefresh: () => _refreshLibrary(c),
                        displacement: 28,
                        strokeWidth: 2.8,
                        color: cs.primary,
                        backgroundColor: cs.surfaceContainerHigh,
                        elevation: 3,
                        child: scrollView,
                      );
                    },
                  )),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Searches playlist contents lazily and fills remote results in small batches.
class _LibrarySongSearch extends StatefulWidget {
  const _LibrarySongSearch({
    required this.player,
    required this.remote,
    required this.query,
    required this.grid,
    required this.hasCollections,
  });

  final PlayerController player;
  final YoutubeMusicLibrary? remote;
  final String query;
  final bool grid;
  final bool hasCollections;

  @override
  State<_LibrarySongSearch> createState() => _LibrarySongSearchState();
}

class _LibrarySongSearchState extends State<_LibrarySongSearch> {
  Timer? _timer;
  int _generation = 0;
  bool _loading = false;
  bool _failed = false;

  List<String> _ids(YoutubeMusicLibrary? library) => [
    for (final playlist in library?.playlists ?? const <RemotePlaylist>[]) playlist.id,
  ];

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant _LibrarySongSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.player != oldWidget.player || !listEquals(_ids(widget.remote), _ids(oldWidget.remote))) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final generation = ++_generation;
    final account = widget.player.ytMusic;
    final pending = _ids(widget.remote).where((id) => account.cachedPlaylist(id) == null).toList();
    _loading = pending.isNotEmpty;
    _failed = false;
    if (_loading) _timer = Timer(const Duration(milliseconds: 250), () => _load(pending, account, generation));
  }

  Future<void> _load(List<String> pending, YoutubeMusicAccount account, int generation) async {
    var failed = false;
    const batchSize = 4;
    for (var start = 0; start < pending.length; start += batchSize) {
      final batch = pending.skip(start).take(batchSize);
      await Future.wait(
        batch.map((id) async {
          if (account.cachedPlaylist(id) != null) return;
          try {
            await account.playlistDetails(id);
          } catch (_) {
            failed = true;
          }
        }),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = start + batchSize < pending.length;
        _failed = failed;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.player;
    final seen = <String>{};
    final candidates = c.library
        .followedBy(c.playlists.expand((playlist) => playlist.tracks))
        .followedBy(widget.remote?.liked ?? const [])
        .followedBy(_ids(widget.remote).expand((id) => c.ytMusic.cachedPlaylist(id)?.tracks ?? const []));
    final songs = [
      for (final track in candidates)
        if ('${track.title} ${track.artist}'.toLowerCase().contains(widget.query) && seen.add(track.id)) track,
    ];
    if (songs.isEmpty && !_loading && !_failed && widget.hasCollections) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final shell = ShellScope.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      sliver: SliverMainAxisGroup(
        slivers: [
          if (songs.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Text(tr.songs, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
          SliverList.builder(
            itemCount: songs.length,
            itemBuilder: (context, i) {
              final track = songs[i];
              void play() => shell.playAndOpen(() => c.playList(songs, i, from: tr.searchYourLibrary));
              return widget.grid
                  ? TrackRow(track: track, onTap: play, showAlbum: false)
                  : ListTile(
                      dense: true,
                      leading: Artwork(track: track, size: 36),
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: play,
                    );
            },
          ),
          if (_loading || _failed || songs.isEmpty)
            SliverToBoxAdapter(
              child: ListTile(
                dense: true,
                title: Text(
                  _loading
                      ? tr.searching
                      : _failed
                      ? tr.ytLoadFailed
                      : tr.noLibraryMatches,
                ),
                trailing: _failed && !_loading
                    ? TextButton(onPressed: () => setState(_schedule), child: Text(tr.tryAgain))
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

IconData _smartIcon(SmartList l) => switch (l) {
  SmartList.mostPlayed => Icons.trending_up_rounded,
  SmartList.notPlayedForAWhile => Icons.history_toggle_off_rounded,
  SmartList.recentlyAdded => Icons.library_add_outlined,
  SmartList.recentlyPlayed => Icons.history_rounded,
  SmartList.lossless => Icons.graphic_eq_rounded,
};

IconData _filterIcon(LibraryFilter? f) => switch (f) {
  null => Icons.library_music_rounded,
  LibraryFilter.playlists => Icons.queue_music_rounded,
  LibraryFilter.artists => Icons.person_rounded,
  LibraryFilter.albums => Icons.album_rounded,
  LibraryFilter.local => Icons.folder_rounded,
  LibraryFilter.downloaded => Icons.download_done_rounded,
};

String _filterLabel(LibraryFilter? f) => switch (f) {
  null => tr.all,
  LibraryFilter.playlists => tr.playlists,
  LibraryFilter.downloaded => tr.downloaded,
  LibraryFilter.albums => tr.albums,
  LibraryFilter.artists => tr.artists,
  LibraryFilter.local => tr.local,
};

/// Every button in the Library's cards: one height, one shape.
final _libraryButton = FilledButton.styleFrom(
  minimumSize: const Size(0, 48),
  padding: const EdgeInsets.symmetric(horizontal: 20),
  shape: const StadiumBorder(),
);

/// Material 3's connected button group (as the player's Song / Video switch): one capsule in pieces 2 dp apart,
/// fully round only at its two ends. [fill] shares the width out evenly; a label too long for its piece slides.
class _ConnectedButtons extends StatelessWidget {
  const _ConnectedButtons(this.buttons, {required this.fill});

  final List<({IconData icon, String label, String short, VoidCallback onPressed})> buttons;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(24);
    final inner = Radius.circular(math.min(24, LayoutPrefs.radius(8)));
    final last = buttons.length - 1;
    Widget piece(int i) {
      final b = buttons[i];
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: i == 0 ? outer : inner, right: i == last ? outer : inner),
      );
      return Tooltip(
        message: b.label,
        child: FilledButton.tonal(
          style: _libraryButton.copyWith(
            shape: WidgetStatePropertyAll(shape),
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: fill ? 10 : 20)),
          ),
          onPressed: b.onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(b.icon, size: 18),
              SizedBox(width: fill ? 6 : 8),
              if (fill) Flexible(child: MarqueeText(b.short, whilePaused: true)) else Text(b.label),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (var i = 0; i <= last; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          fill ? Expanded(child: piece(i)) : piece(i),
        ],
      ],
    );
  }
}

/// Material 3's flower: eight soft petals.
const _flower = StarBorder(points: 8, innerRadiusRatio: .78, pointRounding: .6, valleyRounding: .4);

/// An artist's picture in the flower instead of a plain circle.
class _ArtistArt extends StatelessWidget {
  const _ArtistArt({required this.track, this.size});

  final Track? track;
  final double? size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipPath(
      clipper: const ShapeBorderClipper(shape: _flower),
      // Cut to a flower: the grain's rectangular hole would show around it.
      child: Artwork(track: track, size: size, radius: 0, icon: Icons.person_outline_rounded, keepsGrain: true),
    ),
  );
}

/// The icon of a library type in Material 3's flower.
class _ShapeBadge extends StatelessWidget {
  const _ShapeBadge(this.icon, {this.size = 64});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: cs.primaryContainer, shape: _flower),
        child: AppIcon(icon, size: size * .42, color: cs.onPrimaryContainer),
      ),
    );
  }
}

/// The top of one library type: its shape and name, how many there are, and its main action.
class _TypeHeader extends StatelessWidget {
  const _TypeHeader({
    required this.icon,
    required this.title,
    required this.count,
    required this.noun,
    this.action,
    this.shortcuts = const [],
  });

  final IconData icon;
  final String title;
  final int count;
  final String noun;
  final ({IconData icon, String label, VoidCallback onPressed})? action;

  /// Quick ways in under the header (Playlists: importing from Spotify, a link or a file).
  final List<({IconData icon, String label, String short, VoidCallback onPressed})> shortcuts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget? quick({required bool fill}) => shortcuts.isEmpty ? null : _ConnectedButtons(shortcuts, fill: fill);
    final button = switch (action) {
      final a? => FilledButton.icon(
        style: _libraryButton,
        onPressed: a.onPressed,
        icon: AppIcon(a.icon),
        label: Text(a.label),
      ),
      null => null,
    };
    return Card.filled(
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(32)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 560;
            // How many, as the line over the name: no box of its own beside the buttons.
            final name = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count $noun', style: text.labelLarge?.copyWith(color: cs.primary)),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            );
            if (constraints.maxWidth >= 800) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _ShapeBadge(icon, size: 88),
                      const SizedBox(width: 20),
                      Expanded(child: name),
                      if (button != null) SizedBox(width: 220, child: button),
                    ],
                  ),
                  if (quick(fill: false) case final quick?) ...[const SizedBox(height: 16), quick],
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _ShapeBadge(icon, size: wide ? 104 : 92),
                    const SizedBox(width: 20),
                    Expanded(child: name),
                    if (wide && button != null) ...[const SizedBox(width: 16), SizedBox(width: 220, child: button)],
                  ],
                ),
                if (!wide && button != null) ...[const SizedBox(height: 20), button],
                if (quick(fill: true) case final quick?) ...[const SizedBox(height: 12), quick],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A section of All: its name and the way to the type's own view.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onShowAll});

  final String title;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: MarqueeText(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            whilePaused: true,
          ),
        ),
        if (onShowAll != null)
          TextButton.icon(
            onPressed: onShowAll,
            iconAlignment: IconAlignment.end,
            icon: const AppIcon(Icons.chevron_right_rounded),
            label: Text(tr.showAll),
          ),
      ],
    ),
  );
}

typedef _Tile = ({IconData icon, String title, String? subtitle, VoidCallback onTap});

/// All's shortcuts: every song as the large tile, the rest as tonal tiles beside and under it.
class _Overview extends StatelessWidget {
  const _Overview({required this.songs, required this.onSongs, required this.tiles});

  final int songs;
  final VoidCallback onSongs;
  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    const gap = 8.0, row = 72.0;
    // Playful Material 3 Expressive asymmetric corner rhythm across the bento grid. Every card keeps at least one
    // nearly square corner, so none reads as a plain rounded box.
    BorderRadius corners(double tl, double tr, double bl, double br) => BorderRadius.only(
      topLeft: Radius.circular(LayoutPrefs.radius(tl)),
      topRight: Radius.circular(LayoutPrefs.radius(tr)),
      bottomLeft: Radius.circular(LayoutPrefs.radius(bl)),
      bottomRight: Radius.circular(LayoutPrefs.radius(br)),
    );
    const sharp = 4.0;
    BorderRadius expressiveRadius(int slot, {bool fullRow = false}) {
      if (fullRow) return corners(36, sharp, 14, 36);
      return switch (slot % 5) {
        0 => corners(14, 30, sharp, 14),
        1 => corners(sharp, 14, 14, 30),
        2 => corners(28, sharp, 14, 28),
        3 => corners(30, sharp, sharp, 30),
        _ => corners(sharp, 28, 28, sharp),
      };
    }

    final big = Material(
      color: cs.primaryContainer,
      borderRadius: corners(34, 16, sharp, 34),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSongs,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(Icons.library_music_rounded, size: 40, color: cs.onPrimaryContainer),
              const Spacer(),
              Text(
                '$songs',
                style: text.displaySmall?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
              ),
              MarqueeText(
                tr.allSongs,
                style: text.titleMedium?.copyWith(color: cs.onPrimaryContainer),
                whilePaused: true,
              ),
            ],
          ),
        ),
      ),
    );
    Widget tile(_Tile t, int slot, {bool fullRow = false}) => Material(
      color: cs.surfaceContainerHigh,
      borderRadius: expressiveRadius(slot, fullRow: fullRow),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: t.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              FourPetalBadge(
                icon: t.icon,
                size: 42,
                backgroundColor: cs.secondaryContainer,
                borderColor: cs.onSecondaryContainer.withValues(alpha: 0.10),
                iconColor: cs.onSecondaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarqueeText(t.title, style: text.titleSmall, whilePaused: true),
                    if (t.subtitle case final subtitle?)
                      MarqueeText(
                        subtitle,
                        style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        whilePaused: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Two tiles stand beside the large one; the rest go under it, two to a row (a last odd one spans the row).
    final side = tiles.take(2).toList();
    final rest = tiles.skip(2).toList();
    // Wide layout: a balanced Material 3 bento grid — hero All Songs card on the left,
    // and the remaining tiles split evenly across two spacious horizontal rows on the right.
    Widget wide() {
      if (tiles.isEmpty) return SizedBox(height: row * 2 + gap, child: big);
      final topCount = (tiles.length / 2).ceil();
      final topRow = tiles.take(topCount).toList();
      final bottomRow = tiles.skip(topCount).toList();
      Widget tileRow(List<_Tile> list, int offset) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in list.indexed) ...[
            if (i > 0) const SizedBox(width: gap),
            Expanded(child: tile(t, offset + i, fullRow: list.length == 1)),
          ],
        ],
      );
      return SizedBox(
        height: row * 2 + gap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 2, child: big),
            const SizedBox(width: gap),
            Expanded(
              flex: bottomRow.isEmpty ? 2 : 5,
              child: bottomRow.isEmpty
                  ? tileRow(topRow, 0)
                  : Column(
                      children: [
                        Expanded(child: tileRow(topRow, 0)),
                        const SizedBox(height: gap),
                        Expanded(child: tileRow(bottomRow, topCount)),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    Widget narrow() => Column(
      children: [
        SizedBox(
          height: row * 2 + gap,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: big),
              if (side.isNotEmpty) ...[
                const SizedBox(width: gap),
                Expanded(
                  child: Column(
                    children: [
                      for (final (i, t) in side.indexed) ...[
                        if (i > 0) const SizedBox(height: gap),
                        SizedBox(height: row, child: tile(t, i)),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        for (var i = 0; i < rest.length; i += 2) ...[
          const SizedBox(height: gap),
          SizedBox(
            height: row,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tile(rest[i], 2 + i, fullRow: i + 1 >= rest.length)),
                if (i + 1 < rest.length) ...[const SizedBox(width: gap), Expanded(child: tile(rest[i + 1], 3 + i))],
              ],
            ),
          ),
        ],
      ],
    );
    return LayoutBuilder(builder: (context, constraints) => constraints.maxWidth >= 900 ? wide() : narrow());
  }
}

class _IconArt extends StatelessWidget {
  const _IconArt(this.icon, {this.flat = false, this.grid = false});

  final IconData icon;

  /// Just the icon, no tile behind it: in the narrow rail a column of grey tiles reads as clutter.
  final bool flat;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final glass = LayoutPrefs.instance.coverGlass;
    if (grid) {
      final fill = glass ? cs.onSurface.withValues(alpha: 0.14) : cs.secondaryContainer.withValues(alpha: 0.85);
      final stroke = glass ? cs.onSurface.withValues(alpha: 0.12) : cs.onSecondaryContainer.withValues(alpha: 0.08);
      return CustomPaint(
        painter: _FlowerSquarePainter(fill: fill, stroke: stroke),
        child: Center(child: AppIcon(icon, size: 36, color: glass ? cs.onSurface : cs.onSecondaryContainer)),
      );
    }
    return SizedBox.square(
      dimension: 48,
      child: flat
          ? AppIcon(icon, color: cs.onSurfaceVariant)
          // The same 4-petal flower as the Settings rows, not a plain square.
          : FourPetalBadge(
              icon: icon,
              size: 48,
              backgroundColor: glass ? cs.onSurface.withValues(alpha: 0.14) : cs.secondaryContainer,
              borderColor: glass
                  ? cs.onSurface.withValues(alpha: 0.12)
                  : cs.onSecondaryContainer.withValues(alpha: 0.08),
              iconColor: glass ? cs.onSurface : cs.onSecondaryContainer,
            ),
    );
  }
}

/// A library entry that isn't a [Collection] (YouTube Music playlists, "New playlist").
class _FlowerSquarePainter extends CustomPainter {
  const _FlowerSquarePainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    // Material 3 Expressive soft-scalloped square: stays unmistakably square (superellipse n=4.2)
    // with a gentle 4-petal organic curve along each side.
    final half = size.shortestSide / 2 - 1.0;
    const steps = 128;
    const n = 4.2;
    const petalAmp = 0.045;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final cosT = math.cos(theta);
      final sinT = math.sin(theta);
      final superR = 1.0 / math.pow(math.pow(cosT.abs(), n) + math.pow(sinT.abs(), n), 1.0 / n);
      final scallop = 1.0 + petalAmp * math.cos(4 * (theta - math.pi / 4));
      final r = half * (superR / (1.0 + petalAmp)) * scallop;
      final x = cx + r * cosT;
      final y = cy + r * sinT;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85,
    );
  }

  @override
  bool shouldRepaint(covariant _FlowerSquarePainter oldDelegate) =>
      fill != oldDelegate.fill || stroke != oldDelegate.stroke;
}

class _SimpleRow extends StatelessWidget {
  const _SimpleRow({
    required this.collapsed,
    required this.art,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.location,
    this.online = false,
    this.action,
    this.grid = false,
    this.artist = false,
    this.playingHere = false,
    this.playing = false,
  });

  final bool collapsed;
  final Widget art;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? location;
  final bool online;
  final Widget? action;
  final bool grid;
  final bool artist;
  final bool playingHere;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shell = ShellScope.of(context);
    // A name too long for its card or row slides to be read whole (a few times, then rests).
    final name = MarqueeText(
      title,
      style: text.bodyLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: playingHere ? AppColors.accent : AppColors.textPrimary,
      ),
      whilePaused: true,
    );
    if (grid && artist) {
      return _LibraryGridCard(
        art: art,
        labels: Center(child: name),
        action: null,
        onTap: onTap,
        artist: true,
      );
    }
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        name,
        const SizedBox(height: 2),
        Row(
          children: [
            if (online) ...[const SourceMark(online: true, size: 13), const SizedBox(width: 4)],
            Expanded(
              child: MarqueeText(
                subtitle,
                style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                whilePaused: true,
              ),
            ),
            if (grid && playingHere)
              AppIcon(playing ? Icons.volume_up_rounded : Icons.volume_mute_rounded, color: AppColors.accent, size: 18),
          ],
        ),
      ],
    );
    if (grid) {
      return _LibraryGridCard(art: art, labels: labels, action: action, onTap: onTap);
    }
    final cs = Theme.of(context).colorScheme;
    final tile = InkWell(
      borderRadius: BorderRadius.circular(16),
      hoverColor: cs.surfaceContainerHigh.withValues(alpha: 0.7),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: collapsed
            ? Center(child: art is _IconArt ? _IconArt((art as _IconArt).icon, flat: true) : art)
            : Row(
                children: [
                  art,
                  const SizedBox(width: 12),
                  Expanded(child: labels),
                  if (playingHere)
                    AppIcon(playing ? Icons.volume_up_rounded : Icons.volume_mute_rounded, color: cs.primary, size: 18),
                  ?action,
                ],
              ),
      ),
    );
    final highlighted = location == null
        ? tile
        : SelectedHighlight(history: shell.history, location: location!, child: tile);
    return collapsed ? Tooltip(message: title, child: highlighted) : highlighted;
  }
}

class _LibraryGridCard extends StatefulWidget {
  const _LibraryGridCard({
    required this.art,
    required this.labels,
    required this.action,
    required this.onTap,
    this.artist = false,
  });

  final Widget art;
  final Widget labels;
  final Widget? action;
  final VoidCallback onTap;
  final bool artist;

  @override
  State<_LibraryGridCard> createState() => _LibraryGridCardState();
}

class _LibraryGridCardState extends State<_LibraryGridCard> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = ShellScope.of(context).compact;
    final moves = LayoutPrefs.moves && !MediaQuery.disableAnimationsOf(context);
    final artwork = IconTheme.merge(data: const IconThemeData(size: 36), child: widget.art);
    final tile = InkWell(
      statesController: _states,
      borderRadius: BorderRadius.circular(compact ? 18 : 12),
      onTap: widget.onTap,
      child: Padding(
        padding: EdgeInsets.all(compact ? 2 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: widget.artist
                  ? Center(child: AspectRatio(aspectRatio: 1, child: artwork))
                  : ClipRRect(
                      borderRadius: compact ? BorderRadius.circular(18) : LayoutPrefs.corner(12),
                      child: moves
                          ? ValueListenableBuilder<Set<WidgetState>>(
                              valueListenable: _states,
                              builder: (context, states, child) {
                                final pressed = states.contains(WidgetState.pressed);
                                return AnimatedScale(
                                  scale: pressed ? .96 : (states.contains(WidgetState.hovered) ? 1.04 : 1),
                                  duration: Duration(milliseconds: pressed ? 100 : 180),
                                  curve: Curves.easeOutCubic,
                                  child: child,
                                );
                              },
                              child: artwork,
                            )
                          : artwork,
                    ),
            ),
            SizedBox(height: compact ? 8 : 10),
            widget.labels,
          ],
        ),
      ),
    );
    return (widget.artist || compact)
        ? Material(type: MaterialType.transparency, child: tile)
        : Card.filled(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: tile);
  }
}

class _LibraryRow extends StatelessWidget {
  const _LibraryRow({
    required this.collection,
    required this.collapsed,
    this.online = false,
    this.action,
    this.folderPlaylist = false,
    this.grid = false,
  });

  final Collection collection;
  final bool collapsed;

  /// A music folder shown among the playlists (`FolderWatch.playlistFolders`).
  final bool folderPlaylist;
  final bool grid;

  /// A YouTube Music collection (Liked music): marked with a cloud.
  final bool online;
  final Widget? action;

  @override
  Widget build(BuildContext context) => PlayerSelect<(bool, bool)>(
    // Only what this row shows: whether its collection is what's playing.
    select: (c) {
      final here = c.isPlayingFrom(collection);
      return (here, here && c.showsPlaying);
    },
    builder: (context, s, _) => _row(context, playingHere: s.$1, playing: s.$2),
  );

  Widget _row(BuildContext context, {required bool playingHere, required bool playing}) {
    final shell = ShellScope.of(context);
    final isArtist = collection.kind == CollectionKind.artist;
    final artworkSize = grid ? null : 48.0;
    final art = collection.kind == CollectionKind.folder
        ? _IconArt(Icons.folder_rounded, flat: collapsed)
        : collection.kind == CollectionKind.allSongs
        ? PlaylistArtwork(
            coverKey: collection.coverKey,
            fallback: CoverMosaic(tracks: collection.tracks, size: artworkSize),
            size: artworkSize,
          )
        : isArtist
        ? _ArtistArt(track: PlaylistCovers.instance.coverOr(collection.coverKey, collection.cover), size: artworkSize)
        : Artwork(track: PlaylistCovers.instance.coverOr(collection.coverKey, collection.cover), size: artworkSize);
    final subtitle = switch (collection.kind) {
      CollectionKind.allSongs ||
      CollectionKind.youtube ||
      CollectionKind.remote => '${tr.playlist} • ${collection.subtitle}',
      CollectionKind.smart => '${tr.smartPlaylist} • ${collection.subtitle}',
      CollectionKind.radio => collection.kind.label,
      CollectionKind.folder => '${folderPlaylist ? tr.folderPlaylist : tr.folder} • ${collection.subtitle}',
      CollectionKind.playlist => '${tr.playlist} • Riflay • ${collection.subtitle}',
      CollectionKind.album => '${tr.album} • ${collection.subtitle}',
      CollectionKind.artist || CollectionKind.remoteArtist => tr.artist,
    };
    return _SimpleRow(
      collapsed: collapsed,
      art: art,
      title: collection.title,
      subtitle: subtitle,
      location: Locations.collection(collection),
      online: online,
      playingHere: playingHere,
      playing: playing,
      action: action,
      grid: grid,
      artist: isArtist,
      onTap: isArtist
          ? openHomeArtist(context, PlayerScope.read(context), collection, shell: shell)
          : () => shell.openCollection(collection),
    );
  }
}

class _Prompt extends StatelessWidget {
  const _Prompt({required this.title, required this.body, required this.button, required this.onPressed});

  final String title;
  final String body;
  final String button;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(24)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: 6),
            Text(body, style: text.bodyMedium),
            const SizedBox(height: 16),
            FilledButton(style: _libraryButton, onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}

/// The library tab on a phone and the expanded library on desktop.
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, this.initialFilter, this.initialQuery = ''});

  final LibraryFilter? initialFilter;
  final String initialQuery;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: LibraryList(
          full: !ShellScope.of(context).compact,
          initialFilter: initialFilter,
          initialQuery: initialQuery,
        ),
      ),
    );
  }
}
